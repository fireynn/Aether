import path from 'node:path';
import { app, BrowserWindow, dialog, ipcMain } from 'electron';
import {
  fetchProviderModels,
  getFallbackModels,
  maskApiKey,
  normalizeBaseUrl,
  PROVIDER_ORDER,
  PROVIDERS,
  splitKeyPool,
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
  mainWindow = new BrowserWindow({
    width: 1280,
    height: 820,
    minWidth: 920,
    minHeight: 600,
    backgroundColor: '#080b10',
    title: 'Aether',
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
      title: 'Выберите рабочую папку (Workspace) для Agent Mode',
    });
    return res.canceled ? null : res.filePaths[0] || null;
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
