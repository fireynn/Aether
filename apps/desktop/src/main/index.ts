import fs from 'node:fs';
import path from 'node:path';
import { exec } from 'node:child_process';
import { app, BrowserWindow, dialog, ipcMain } from 'electron';
import {
  DEFAULT_APP_PREFERENCES,
  fetchProviderModels,
  getFallbackModels,
  maskApiKey,
  normalizeBaseUrl,
  PROVIDER_ORDER,
  PROVIDERS,
  splitKeyPool,
  type AppPreferences,
  type ChatMessageRecord,
  type ConversationRecord,
  type GatewayConfigPayload,
  type ImageAttachment,
  type ProviderId,
  type ProviderRuntimeStatus,
  type SelectableProvider,
  type WebAccountProfile,
} from '@aether/ai-core';
import { AetherDatabase } from './db';
import { SecretVault } from './secrets';
import { PhoneBridge } from './phoneBridge';
import { AccountSessionManager } from './accountRunner';
import { buildDomCaptureScript, buildDomInjectScript } from './domBridge';
import { McpManager } from './agent/mcpClient';
import { AgentRunner } from './agent/loop';

let mainWindow: BrowserWindow | null = null;
let db: AetherDatabase;
let vault: SecretVault;
let phoneBridge: PhoneBridge;
let accountManager: AccountSessionManager;
let mcpManager: McpManager;
let agentRunner: AgentRunner;

function buildLocalConfig(): GatewayConfigPayload {
  const providers = {} as Record<ProviderId, ProviderRuntimeStatus>;
  let readyCount = 0;
  let firstReady: ProviderId | null = null;

  for (const pid of PROVIDER_ORDER) {
    const def = PROVIDERS[pid];
    const keys = splitKeyPool(vault.getRawKeys(pid));
    const configured = pid === 'custom' ? Boolean(normalizeBaseUrl(vault.getCustomBaseURL())) : keys.length > 0;
    if (configured) {
      readyCount += 1;
      if (!firstReady) firstReady = pid;
    }
    providers[pid] = {
      id: pid,
      name: def.name,
      configured,
      keyCount: keys.length,
      maskedKey: keys[0] ? maskApiKey(keys[0]) : null,
      keyHint: def.keyHint,
      signupURL: def.signupURL,
      defaultModel: pid === 'custom' ? vault.getCustomDefaultModel() || def.defaultModel : def.defaultModel,
      models: getFallbackModels(pid, vault.getCustomDefaultModel()),
    };
  }

  return {
    defaultProvider: readyCount >= 2 ? 'auto' : (firstReady || 'openrouter'),
    providerOrder: PROVIDER_ORDER,
    providers,
    customBaseURL: vault.getCustomBaseURL(),
    customDefaultModel: vault.getCustomDefaultModel(),
    proxyPort: phoneBridge.getStatus().proxyPort,
  };
}

function createWindow(): void {
  const iconPath = path.join(__dirname, '..', 'icon.png');
  mainWindow = new BrowserWindow({
    width: 1360,
    height: 860,
    minWidth: 960,
    minHeight: 620,
    backgroundColor: '#09090b',
    title: 'Aether',
    icon: fs.existsSync(iconPath) ? iconPath : undefined,
    titleBarStyle: 'hidden',
    titleBarOverlay: {
      color: '#09090b',
      symbolColor: '#a1a1aa',
      height: 38,
    },
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, '..', 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      webviewTag: true,
    },
  });

  const rendererPath = path.join(__dirname, '..', '..', 'renderer', 'index.html');
  void mainWindow.loadFile(rendererPath);
}

interface WorkspaceNode {
  name: string;
  relativePath: string;
  kind: 'file' | 'dir';
  children?: WorkspaceNode[];
}

function scanWorkspaceTree(rootDir: string, currentDir: string, depth: number): WorkspaceNode[] {
  if (depth > 4) return [];
  const skip = new Set(['node_modules', '.git', 'dist', 'dist-electron', 'build', 'release', '.next', '__pycache__']);
  let entries: fs.Dirent[] = [];
  try {
    entries = fs.readdirSync(currentDir, { withFileTypes: true });
  } catch {
    return [];
  }
  entries.sort((a, b) => Number(b.isDirectory()) - Number(a.isDirectory()) || a.name.localeCompare(b.name));
  const out: WorkspaceNode[] = [];
  for (const entry of entries.slice(0, 120)) {
    if (skip.has(entry.name)) continue;
    const full = path.join(currentDir, entry.name);
    const rel = path.relative(rootDir, full).replace(/\\/g, '/');
    if (entry.isDirectory()) {
      out.push({
        name: entry.name,
        relativePath: rel,
        kind: 'dir',
        children: scanWorkspaceTree(rootDir, full, depth + 1),
      });
    } else {
      out.push({ name: entry.name, relativePath: rel, kind: 'file' });
    }
  }
  return out;
}

function resolveInsideWorkspace(rootPath: string, relativePath: string): string {
  const root = path.resolve(rootPath);
  const full = path.resolve(root, relativePath);
  if (full !== root && !full.startsWith(root + path.sep)) {
    throw new Error('Путь выходит за пределы рабочей папки');
  }
  return full;
}

function registerIpc(): void {
  ipcMain.handle('aether:getConfig', async () => {
    const phone = phoneBridge.getStatus();
    if (phone.enabled && phone.connected) {
      try {
        const res = await fetch(`${phoneBridge.getApiBaseUrl()}/config`, { headers: phoneBridge.authHeaders() });
        if (res.ok) return await res.json();
      } catch {
        // fall back to local config
      }
    }
    return buildLocalConfig();
  });

  ipcMain.handle(
    'aether:saveSettings',
    async (_, payload: { keys?: Record<string, string>; customBaseURL?: string; customDefaultModel?: string }) => {
      if (payload.keys) {
        for (const [pid, raw] of Object.entries(payload.keys)) {
          if (PROVIDER_ORDER.includes(pid as ProviderId)) {
            vault.setRawKeys(pid as ProviderId, raw);
          }
        }
      }
      if (payload.customBaseURL !== undefined || payload.customDefaultModel !== undefined) {
        vault.setCustomEndpoint(
          payload.customBaseURL ?? vault.getCustomBaseURL(),
          payload.customDefaultModel ?? vault.getCustomDefaultModel()
        );
      }
      return buildLocalConfig();
    }
  );

  ipcMain.handle('aether:fetchModels', async (_, provider: ProviderId) => {
    const phone = phoneBridge.getStatus();
    if (phone.enabled && phone.connected) {
      try {
        const res = await fetch(`${phoneBridge.getApiBaseUrl()}/models?provider=${encodeURIComponent(provider)}`, {
          headers: phoneBridge.authHeaders(),
        });
        if (res.ok) return await res.json();
      } catch {
        // fallback to direct fetch
      }
    }
    return fetchProviderModels(provider, vault);
  });

  ipcMain.handle('aether:listConversations', (_, search?: string) => db.listConversations(search));
  ipcMain.handle('aether:createConversation', (_, input: Partial<ConversationRecord>) => db.createConversation(input));
  ipcMain.handle('aether:updateConversation', (_, id: string, patch: Partial<ConversationRecord>) =>
    db.updateConversation(id, patch)
  );
  ipcMain.handle('aether:deleteConversation', (_, id: string) => db.deleteConversation(id));
  ipcMain.handle('aether:listMessages', (_, conversationId: string) => db.listMessages(conversationId));
  ipcMain.handle('aether:deleteMessage', (_, id: string) => db.deleteMessage(id));
  ipcMain.handle('aether:addManualMessage', (_, msg: Omit<ChatMessageRecord, 'id' | 'createdAt'>) =>
    db.insertMessage(msg)
  );

  ipcMain.handle(
    'aether:sendMessage',
    (
      _,
      params: {
        conversationId: string;
        content: string;
        images: ImageAttachment[];
        provider: SelectableProvider;
        model: string;
        agentMode: boolean;
        approvalPolicy: 'ask' | 'safe' | 'auto';
      }
    ) => agentRunner.startTurn(params)
  );

  ipcMain.handle('aether:abortGeneration', (_, conversationId: string) => {
    agentRunner.abort(conversationId);
  });

  ipcMain.handle('aether:resolveToolApproval', (_, requestId: string, approved: boolean) => {
    agentRunner.resolveApproval(requestId, approved);
  });

  ipcMain.handle('aether:pickWorkspaceFolder', async () => {
    if (!mainWindow) return null;
    const res = await dialog.showOpenDialog(mainWindow, {
      properties: ['openDirectory'],
      title: 'Выберите рабочую папку (Workspace)',
    });
    return res.canceled ? null : res.filePaths[0] || null;
  });

  ipcMain.handle('aether:readWorkspaceTree', (_, rootPath: string) => {
    if (!rootPath || !fs.existsSync(rootPath)) return [];
    return scanWorkspaceTree(rootPath, rootPath, 0);
  });

  ipcMain.handle('aether:readWorkspaceFile', (_, rootPath: string, relativePath: string) => {
    const full = resolveInsideWorkspace(rootPath, relativePath);
    const stat = fs.statSync(full);
    if (stat.size > 300_000) {
      return fs.readFileSync(full, 'utf8').slice(0, 300_000) + '\n/* ... truncated (file > 300 KB) */';
    }
    return fs.readFileSync(full, 'utf8');
  });

  ipcMain.handle('aether:writeWorkspaceFile', (_, rootPath: string, relativePath: string, content: string) => {
    const full = resolveInsideWorkspace(rootPath, relativePath);
    fs.writeFileSync(full, content, 'utf8');
    return { ok: true };
  });

  ipcMain.handle('aether:runTerminalCommand', (_, cwd: string, command: string) => {
    const targetCwd = cwd && fs.existsSync(cwd) ? cwd : app.getPath('home');
    const started = Date.now();
    return new Promise<{ exitCode: number; stdout: string; stderr: string; durationMs: number }>((resolve) => {
      exec(command, { cwd: targetCwd, timeout: 45_000, maxBuffer: 2 * 1024 * 1024 }, (err, stdout, stderr) => {
        resolve({
          exitCode: typeof err?.code === 'number' ? err.code : err ? 1 : 0,
          stdout: stdout || '',
          stderr: stderr || (err && !stderr ? err.message : ''),
          durationMs: Date.now() - started,
        });
      });
    });
  });

  ipcMain.handle('aether:getPhoneStatus', () => phoneBridge.getStatus());
  ipcMain.handle(
    'aether:setPhoneGateway',
    (_, config: { enabled: boolean; host?: string; apiPort?: number; proxyPort?: number; pin?: string }) =>
      phoneBridge.configure(config)
  );
  ipcMain.handle('aether:scanPhoneDevices', async () => {
    phoneBridge.startDiscovery();
    await phoneBridge.checkHealth();
    return phoneBridge.getStatus();
  });
  ipcMain.handle('aether:syncWithPhone', (_, direction: 'push' | 'pull' | 'both') =>
    phoneBridge.syncWithPhone(direction)
  );

  ipcMain.handle('aether:listWebAccounts', async () => {
    const accounts = db.listWebAccounts();
    return await Promise.all(
      accounts.map(async (acc) => ({
        ...acc,
        signedIn: await accountManager.checkAccountSignedIn(acc),
        availableModels: accountManager.getAccountModels(acc),
      }))
    );
  });
  ipcMain.handle('aether:saveWebAccount', async (_, profile: WebAccountProfile) => {
    const list = db.saveWebAccount(profile);
    await phoneBridge.applyPartitionProxy(profile.partition, profile.usePhoneProxy);
    return await Promise.all(
      list.map(async (acc) => ({
        ...acc,
        signedIn: await accountManager.checkAccountSignedIn(acc),
        availableModels: accountManager.getAccountModels(acc),
      }))
    );
  });
  ipcMain.handle('aether:deleteWebAccount', async (_, id: string) => {
    const existing = db.listWebAccounts().find((a) => a.id === id);
    if (existing) {
      await accountManager.clearAccountSession(existing);
    }
    const list = db.deleteWebAccount(id);
    return await Promise.all(
      list.map(async (acc) => ({
        ...acc,
        signedIn: await accountManager.checkAccountSignedIn(acc),
        availableModels: accountManager.getAccountModels(acc),
      }))
    );
  });
  ipcMain.handle('aether:openAccountWindow', async (_, id: string) => {
    const profile = db.listWebAccounts().find((a) => a.id === id);
    if (profile) {
      await accountManager.openAccountWindow(profile);
    }
  });
  ipcMain.handle('aether:clearAccountSession', async (_, id: string) => {
    const profile = db.listWebAccounts().find((a) => a.id === id);
    if (profile) {
      await accountManager.clearAccountSession(profile);
    }
    const list = db.listWebAccounts();
    return await Promise.all(
      list.map(async (acc) => ({
        ...acc,
        signedIn: await accountManager.checkAccountSignedIn(acc),
        availableModels: accountManager.getAccountModels(acc),
      }))
    );
  });
  ipcMain.handle('aether:configureAccountProxy', (_, partition: string, usePhoneProxy: boolean) =>
    phoneBridge.applyPartitionProxy(partition, usePhoneProxy)
  );
  ipcMain.handle('aether:getDomBridgeScript', (_, service: WebAccountProfile['service'], text: string) =>
    buildDomInjectScript(service, text)
  );
  ipcMain.handle('aether:getDomCaptureScript', (_, service: WebAccountProfile['service']) =>
    buildDomCaptureScript(service)
  );

  ipcMain.handle('aether:getMcpConfig', () => ({
    rawJson: db.getSetting('mcp.config') || '{\n  "mcpServers": {}\n}',
    servers: mcpManager.getStatuses(),
  }));

  ipcMain.handle('aether:saveMcpConfig', async (_, rawJson: string) => {
    db.setSetting('mcp.config', rawJson);
    return mcpManager.reload(rawJson);
  });

  ipcMain.handle('aether:getPreferences', (): AppPreferences => agentRunner.getPreferences());

  ipcMain.handle('aether:savePreferences', (_, prefs: AppPreferences): AppPreferences => {
    const merged: AppPreferences = {
      ...DEFAULT_APP_PREFERENCES,
      ...prefs,
      enabledTools: {
        ...DEFAULT_APP_PREFERENCES.enabledTools,
        ...(prefs.enabledTools || {}),
      },
    };
    db.setSetting('app.preferences', JSON.stringify(merged));
    return merged;
  });

  ipcMain.handle('aether:testProviderConnection', async (_, provider: ProviderId) => {
    const t0 = Date.now();
    try {
      const res = await fetchProviderModels(provider, vault);
      const latencyMs = Date.now() - t0;
      if (res.warning) {
        return { ok: false, latencyMs, message: res.warning };
      }
      return {
        ok: true,
        latencyMs,
        message: `Подключено (${res.models.length} моделей, ${latencyMs}ms)`,
      };
    } catch (err) {
      return {
        ok: false,
        latencyMs: Date.now() - t0,
        message: err instanceof Error ? err.message : String(err),
      };
    }
  });

  ipcMain.handle('aether:exportAllData', () =>
    JSON.stringify(
      {
        exportedAt: new Date().toISOString(),
        conversations: db.listConversations(),
        messages: db.listAllMessages(),
      },
      null,
      2
    )
  );

  ipcMain.handle('aether:clearAllConversations', () => {
    for (const conv of db.listConversations()) {
      db.deleteConversation(conv.id);
    }
  });
}

app.whenReady().then(async () => {
  db = new AetherDatabase();
  await db.init();

  vault = new SecretVault(db);
  phoneBridge = new PhoneBridge(db, vault);
  accountManager = new AccountSessionManager(phoneBridge);
  mcpManager = new McpManager();

  const savedMcp = db.getSetting('mcp.config');
  if (savedMcp) {
    void mcpManager.reload(savedMcp);
  }

  agentRunner = new AgentRunner(
    db,
    vault,
    phoneBridge,
    accountManager,
    mcpManager,
    (ev) => mainWindow?.webContents.send('aether:stream', ev),
    (req) => mainWindow?.webContents.send('aether:toolApproval', req)
  );

  phoneBridge.onChange((st) => {
    mainWindow?.webContents.send('aether:phoneStatus', st);
  });
  if (phoneBridge.getStatus().enabled) {
    phoneBridge.startDiscovery();
  }

  for (const acc of db.listWebAccounts()) {
    await phoneBridge.applyPartitionProxy(acc.partition, acc.usePhoneProxy);
  }

  registerIpc();
  createWindow();

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on('will-quit', () => {
  accountManager?.destroyAll();
  phoneBridge?.stop();
  mcpManager?.shutdownAll();
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
