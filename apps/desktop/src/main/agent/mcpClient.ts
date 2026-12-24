import { spawn, type ChildProcessWithoutNullStreams } from 'node:child_process';
import type { ToolDefinition } from '@aether/ai-core';

export interface McpServerConfigEntry {
  command?: string;
  args?: string[];
  env?: Record<string, string>;
  url?: string;
  headers?: Record<string, string>;
}

export interface McpConfigFile {
  mcpServers?: Record<string, McpServerConfigEntry>;
}

export interface McpServerState {
  name: string;
  transport: 'stdio' | 'http';
  connected: boolean;
  toolCount: number;
  error?: string;
}

interface ActiveMcpServer {
  name: string;
  transport: 'stdio' | 'http';
  config: McpServerConfigEntry;
  proc?: ChildProcessWithoutNullStreams;
  tools: Array<{ originalName: string; prefixedName: string; description: string; inputSchema: Record<string, unknown> }>;
  pending: Map<number, { resolve: (v: unknown) => void; reject: (e: Error) => void }>;
  nextId: number;
  lineBuf: string;
  connected: boolean;
  error?: string;
}

export class McpManager {
  private servers = new Map<string, ActiveMcpServer>();

  async reload(rawJson: string): Promise<{ ok: boolean; servers: McpServerState[]; error?: string }> {
    this.shutdownAll();

    let parsed: McpConfigFile;
    try {
      parsed = JSON.parse(rawJson) as McpConfigFile;
    } catch (err) {
      return {
        ok: false,
        servers: [],
        error: `Некорректный JSON MCP: ${err instanceof Error ? err.message : String(err)}`,
      };
    }

    const entries = Object.entries(parsed.mcpServers || {});
    for (const [name, cfg] of entries) {
      if (cfg.url) {
        await this.connectHttpServer(name, cfg);
      } else if (cfg.command) {
        await this.connectStdioServer(name, cfg);
      }
    }

    return { ok: true, servers: this.getStatuses() };
  }

  getStatuses(): McpServerState[] {
    return Array.from(this.servers.values()).map((s) => ({
      name: s.name,
      transport: s.transport,
      connected: s.connected,
      toolCount: s.tools.length,
      error: s.error,
    }));
  }

  getToolDefinitions(): ToolDefinition[] {
    const out: ToolDefinition[] = [];
    for (const srv of this.servers.values()) {
      for (const t of srv.tools) {
        out.push({
          type: 'function',
          function: {
            name: t.prefixedName,
            description: `[MCP:${srv.name}] ${t.description}`,
            parameters: t.inputSchema,
          },
        });
      }
    }
    return out;
  }

  isMcpTool(prefixedName: string): boolean {
    return prefixedName.startsWith('mcp__');
  }

  async callTool(prefixedName: string, args: Record<string, unknown>): Promise<string> {
    for (const srv of this.servers.values()) {
      const found = srv.tools.find((t) => t.prefixedName === prefixedName);
      if (!found) continue;

      const result = (await this.sendJsonRpc(srv, 'tools/call', {
        name: found.originalName,
        arguments: args,
      })) as { content?: Array<{ type?: string; text?: string }> } | undefined;

      if (Array.isArray(result?.content)) {
        return result.content.map((c) => c.text || JSON.stringify(c)).join('\n');
      }
      return JSON.stringify(result ?? {});
    }
    throw new Error(`MCP инструмент не найден: ${prefixedName}`);
  }

  shutdownAll(): void {
    for (const srv of this.servers.values()) {
      for (const p of srv.pending.values()) {
        p.reject(new Error('MCP server shut down'));
      }
      srv.pending.clear();
      if (srv.proc) {
        try {
          srv.proc.kill();
        } catch {
          // ignore
        }
      }
    }
    this.servers.clear();
  }

  private async connectStdioServer(name: string, cfg: McpServerConfigEntry): Promise<void> {
    const srv: ActiveMcpServer = {
      name,
      transport: 'stdio',
      config: cfg,
      tools: [],
      pending: new Map(),
      nextId: 1,
      lineBuf: '',
      connected: false,
    };
    this.servers.set(name, srv);

    try {
      const proc = spawn(cfg.command!, cfg.args || [], {
        env: { ...process.env, ...(cfg.env || {}) },
        stdio: ['pipe', 'pipe', 'pipe'],
        shell: process.platform === 'win32',
        windowsHide: true,
      });
      srv.proc = proc;

      proc.stdout.setEncoding('utf8');
      proc.stdout.on('data', (chunk: string) => {
        srv.lineBuf += chunk;
        const lines = srv.lineBuf.split(/\r?\n/);
        srv.lineBuf = lines.pop() ?? '';
        for (const line of lines) {
          const trimmed = line.trim();
          if (!trimmed) continue;
          try {
            const msg = JSON.parse(trimmed) as { id?: number; result?: unknown; error?: { message?: string } };
            if (typeof msg.id === 'number') {
              const p = srv.pending.get(msg.id);
              if (p) {
                srv.pending.delete(msg.id);
                if (msg.error) p.reject(new Error(msg.error.message || 'MCP error'));
                else p.resolve(msg.result);
              }
            }
          } catch {
            // ignore non-JSON log lines
          }
        }
      });

      proc.on('error', (err) => {
        srv.connected = false;
        srv.error = err.message;
      });

      await this.sendJsonRpc(srv, 'initialize', {
        protocolVersion: '2024-11-05',
        capabilities: {},
        clientInfo: { name: 'Aether', version: '1.0.0' },
      });
      proc.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');

      const listed = (await this.sendJsonRpc(srv, 'tools/list', {})) as {
        tools?: Array<{ name: string; description?: string; inputSchema?: Record<string, unknown> }>;
      };
      const safePrefix = name.replace(/[^a-zA-Z0-9_]/g, '_');
      srv.tools = (listed?.tools || []).map((t) => ({
        originalName: t.name,
        prefixedName: `mcp__${safePrefix}__${t.name.replace(/[^a-zA-Z0-9_]/g, '_')}`,
        description: t.description || t.name,
        inputSchema: t.inputSchema || { type: 'object', properties: {} },
      }));
      srv.connected = true;
    } catch (err) {
      srv.connected = false;
      srv.error = err instanceof Error ? err.message : String(err);
    }
  }

  private async connectHttpServer(name: string, cfg: McpServerConfigEntry): Promise<void> {
    const srv: ActiveMcpServer = {
      name,
      transport: 'http',
      config: cfg,
      tools: [],
      pending: new Map(),
      nextId: 1,
      lineBuf: '',
      connected: false,
    };
    this.servers.set(name, srv);

    try {
      await this.sendJsonRpc(srv, 'initialize', {
        protocolVersion: '2024-11-05',
        capabilities: {},
        clientInfo: { name: 'Aether', version: '1.0.0' },
      });
      const listed = (await this.sendJsonRpc(srv, 'tools/list', {})) as {
        tools?: Array<{ name: string; description?: string; inputSchema?: Record<string, unknown> }>;
      };
      const safePrefix = name.replace(/[^a-zA-Z0-9_]/g, '_');
      srv.tools = (listed?.tools || []).map((t) => ({
        originalName: t.name,
        prefixedName: `mcp__${safePrefix}__${t.name.replace(/[^a-zA-Z0-9_]/g, '_')}`,
        description: t.description || t.name,
        inputSchema: t.inputSchema || { type: 'object', properties: {} },
      }));
      srv.connected = true;
    } catch (err) {
      srv.connected = false;
      srv.error = err instanceof Error ? err.message : String(err);
    }
  }

  private async sendJsonRpc(srv: ActiveMcpServer, method: string, params: Record<string, unknown>): Promise<unknown> {
    const id = srv.nextId++;
    const payload = { jsonrpc: '2.0', id, method, params };

    if (srv.transport === 'http') {
      const res = await fetch(srv.config.url!, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Accept: 'application/json, text/event-stream',
          ...(srv.config.headers || {}),
        },
        body: JSON.stringify(payload),
      });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const txt = await res.text();
      const jsonLine = txt.startsWith('data:')
        ? txt
            .split(/\r?\n/)
            .filter((l) => l.startsWith('data:'))
            .map((l) => l.slice(5).trim())
            .pop() || '{}'
        : txt;
      const parsed = JSON.parse(jsonLine) as { result?: unknown; error?: { message?: string } };
      if (parsed.error) throw new Error(parsed.error.message || 'MCP HTTP error');
      return parsed.result;
    }

    if (!srv.proc) throw new Error('MCP process is not running');

    return await new Promise<unknown>((resolve, reject) => {
      const timer = setTimeout(() => {
        srv.pending.delete(id);
        reject(new Error(`MCP timeout (${method})`));
      }, 20_000);

      srv.pending.set(id, {
        resolve: (v) => {
          clearTimeout(timer);
          resolve(v);
        },
        reject: (e) => {
          clearTimeout(timer);
          reject(e);
        },
      });
      srv.proc!.stdin.write(JSON.stringify(payload) + '\n');
    });
  }
}
