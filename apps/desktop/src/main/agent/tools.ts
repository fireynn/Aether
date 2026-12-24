import fs from 'node:fs';
import path from 'node:path';
import { exec } from 'node:child_process';
import type { ToolDefinition } from '@aether/ai-core';

export const BUILTIN_AGENT_TOOLS: ToolDefinition[] = [
  {
    type: 'function',
    function: {
      name: 'list_files',
      description: 'List files and directories inside the workspace folder.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string', description: 'Subfolder relative to workspace root (default ".")' },
        },
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'read_file',
      description: 'Read a UTF-8 text file inside the workspace.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string', description: 'File path relative to workspace root' },
        },
        required: ['relativePath'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'search_files',
      description: 'Search text substring across files in the workspace.',
      parameters: {
        type: 'object',
        properties: {
          query: { type: 'string', description: 'Text to search for (case-insensitive)' },
        },
        required: ['query'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'write_file',
      description: 'Create or overwrite a file in the workspace.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string', description: 'Target file path relative to workspace root' },
          content: { type: 'string', description: 'Full new contents of the file' },
        },
        required: ['relativePath', 'content'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'edit_file',
      description: 'Replace an exact text target in a workspace file.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string' },
          target: { type: 'string', description: 'Exact existing text to replace' },
          replacement: { type: 'string', description: 'New replacement text' },
        },
        required: ['relativePath', 'target', 'replacement'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'run_command',
      description: 'Execute a shell command inside the workspace directory.',
      parameters: {
        type: 'object',
        properties: {
          command: { type: 'string', description: 'Command string to run' },
        },
        required: ['command'],
      },
    },
  },
];

export const READ_ONLY_TOOLS = new Set(['list_files', 'read_file', 'search_files']);

function resolveSafePath(workspaceRoot: string, rel: string): string {
  const root = path.resolve(workspaceRoot);
  const full = path.resolve(root, rel || '.');
  if (full !== root && !full.startsWith(root + path.sep)) {
    throw new Error(`Доступ за пределы workspace запрещён: ${rel}`);
  }
  return full;
}

export function buildDiffPreview(toolName: string, args: Record<string, unknown>, workspaceRoot: string): string | undefined {
  try {
    if (toolName === 'edit_file') {
      const target = String(args.target || '');
      const replacement = String(args.replacement || '');
      const rel = String(args.relativePath || '');
      const minus = target.split('\n').map((l) => `- ${l}`).join('\n');
      const plus = replacement.split('\n').map((l) => `+ ${l}`).join('\n');
      return `--- ${rel}\n+++ ${rel}\n${minus}\n${plus}`;
    }
    if (toolName === 'write_file') {
      const rel = String(args.relativePath || '');
      const nextContent = String(args.content || '');
      const full = resolveSafePath(workspaceRoot, rel);
      const existed = fs.existsSync(full);
      const lines = nextContent.split('\n').slice(0, 40).map((l) => `+ ${l}`).join('\n');
      return `${existed ? 'Overwrite' : 'Create'} ${rel}\n${lines}${nextContent.split('\n').length > 40 ? '\n... (обрезано в превью)' : ''}`;
    }
    if (toolName === 'run_command') {
      return `$ ${String(args.command || '')}\n(cwd: ${workspaceRoot})`;
    }
  } catch {
    return undefined;
  }
  return undefined;
}

export async function executeBuiltinTool(
  toolName: string,
  args: Record<string, unknown>,
  workspaceRoot: string
): Promise<string> {
  if (!workspaceRoot) {
    throw new Error('Не выбрана рабочая папка (Workspace). Нажмите кнопку «Папка...» в нижней панели.');
  }

  switch (toolName) {
    case 'list_files': {
      const target = resolveSafePath(workspaceRoot, String(args.relativePath || '.'));
      const entries = fs.readdirSync(target, { withFileTypes: true }).slice(0, 200);
      return entries.map((e) => `${e.isDirectory() ? '[DIR] ' : '      '}${e.name}`).join('\n') || '(пусто)';
    }

    case 'read_file': {
      const target = resolveSafePath(workspaceRoot, String(args.relativePath || ''));
      const raw = fs.readFileSync(target, 'utf8');
      return raw.length > 40_000 ? `${raw.slice(0, 40_000)}\n... [truncated]` : raw;
    }

    case 'search_files': {
      const query = String(args.query || '').toLowerCase();
      if (!query) return 'Пустой поисковый запрос.';
      const hits: string[] = [];
      const walk = (dir: string, depth: number) => {
        if (depth > 5 || hits.length >= 60) return;
        for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
          if (['node_modules', '.git', 'dist', 'build', 'release'].includes(entry.name)) continue;
          const full = path.join(dir, entry.name);
          if (entry.isDirectory()) {
            walk(full, depth + 1);
          } else {
            const stat = fs.statSync(full);
            if (stat.size > 300_000) continue;
            const text = fs.readFileSync(full, 'utf8');
            const lines = text.split(/\r?\n/);
            lines.forEach((line, idx) => {
              if (hits.length < 60 && line.toLowerCase().includes(query)) {
                hits.push(`${path.relative(workspaceRoot, full)}:${idx + 1}: ${line.trim().slice(0, 140)}`);
              }
            });
          }
        }
      };
      walk(path.resolve(workspaceRoot), 0);
      return hits.length > 0 ? hits.join('\n') : 'Совпадений не найдено.';
    }

    case 'write_file': {
      const target = resolveSafePath(workspaceRoot, String(args.relativePath || ''));
      const content = String(args.content ?? '');
      fs.mkdirSync(path.dirname(target), { recursive: true });
      fs.writeFileSync(target, content, 'utf8');
      return `Файл записан: ${args.relativePath} (${content.length} симв.)`;
    }

    case 'edit_file': {
      const targetPath = resolveSafePath(workspaceRoot, String(args.relativePath || ''));
      const targetText = String(args.target ?? '');
      const replacement = String(args.replacement ?? '');
      const existing = fs.readFileSync(targetPath, 'utf8');
      if (!existing.includes(targetText)) {
        throw new Error(`Фрагмент target не найден в файле ${args.relativePath}`);
      }
      const next = existing.split(targetText).join(replacement);
      fs.writeFileSync(targetPath, next, 'utf8');
      return `Файл обновлён: ${args.relativePath}`;
    }

    case 'run_command': {
      const cmd = String(args.command || '').trim();
      if (!cmd) throw new Error('Пустая команда.');
      return await new Promise<string>((resolve) => {
        exec(cmd, { cwd: workspaceRoot, timeout: 30_000, maxBuffer: 1024 * 1024 }, (err, stdout, stderr) => {
          const combined = [stdout, stderr].filter(Boolean).join('\n').trim();
          if (err) {
            resolve(`Exit code ${err.code ?? 1}:\n${combined || err.message}`);
          } else {
            resolve(combined || '(команда завершилась успешно, вывод пуст)');
          }
        });
      });
    }

    default:
      throw new Error(`Неизвестный встроенный инструмент: ${toolName}`);
  }
}
