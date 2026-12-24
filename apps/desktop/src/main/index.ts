import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { exec, spawn, type ChildProcess } from 'node:child_process';
import { app, BrowserWindow, dialog, ipcMain, net, session, shell } from 'electron';
import {
  DEFAULT_APP_PREFERENCES,
  fetchProviderModels,
  getFallbackModels,
  maskApiKey,
  normalizeBaseUrl,
  PROVIDER_ORDER,
  PROVIDERS,
  runChatCompletion,
  splitKeyPool,
  type AIModelInfo,
  type AppPreferences,
  type ChatMessageRecord,
  type ConversationRecord,
  type FileRollbackSnapshot,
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
import { applyRollbackSnapshot, getArtifactOutputDir, renderHtmlToPdfFile } from './agent/tools';
import { SkydiveEngine, type SkydiveStartParams } from './skydive/skydiveEngine';
import { SkydiveWidgetWindow } from './skydive/skydiveWidget';
import { transcribeSkydiveAudio } from './skydive/voiceTranscriber';

let mainWindow: BrowserWindow | null = null;
let db: AetherDatabase;
let vault: SecretVault;
let phoneBridge: PhoneBridge;
let accountManager: AccountSessionManager;
let mcpManager: McpManager;
let agentRunner: AgentRunner;
let skydive: SkydiveEngine | null = null;
let skydiveWidget: SkydiveWidgetWindow | null = null;
let interactiveShell: ChildProcess | null = null;
const runningTerminalProcs = new Map<string, ChildProcess>();

// Clean Chromium fingerprint so Google Accounts "Next" button works natively without BotGuard mismatch
app.commandLine.appendSwitch('disable-blink-features', 'AutomationControlled');
app.userAgentFallback = app.userAgentFallback
  .replace(/Electron\/[^\s]+\s?/g, '')
  .replace(/Aether\/[^\s]+\s?/g, '')
  .replace(/\s{2,}/g, ' ')
  .trim();

function startInteractiveShell(cwd?: string): void {
  if (interactiveShell && !interactiveShell.killed) return;
  const startDir = cwd && fs.existsSync(cwd) ? cwd : os.homedir();
  const isWin = process.platform === 'win32';
  const proc = isWin
    ? spawn('cmd.exe', ['/K', 'chcp 65001 >nul'], {
        cwd: startDir,
        windowsHide: true,
        stdio: ['pipe', 'pipe', 'pipe'],
      })
    : spawn('/bin/bash', ['-i'], {
        cwd: startDir,
        stdio: ['pipe', 'pipe', 'pipe'],
      });

  interactiveShell = proc;
  proc.stdout?.on('data', (buf: Buffer) => {
    mainWindow?.webContents.send('aether:shellOutput', buf.toString('utf8'));
  });
  proc.stderr?.on('data', (buf: Buffer) => {
    mainWindow?.webContents.send('aether:shellOutput', buf.toString('utf8'));
  });
  proc.on('exit', (code) => {
    if (interactiveShell === proc) interactiveShell = null;
    mainWindow?.webContents.send('aether:shellOutput', `\r\n[Процесс завершён (код ${code ?? 0})]\r\n`);
  });
}

function loadCachedProviderModels(pid: ProviderId): AIModelInfo[] | null {
  try {
    const raw = db.getSetting(`cached.models.${pid}`);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as AIModelInfo[];
    return Array.isArray(parsed) && parsed.length > 0 ? parsed : null;
  } catch {
    return null;
  }
}

function saveCachedProviderModels(pid: ProviderId, models: AIModelInfo[]): void {
  if (!Array.isArray(models) || models.length === 0) return;
  try {
    db.setSetting(`cached.models.${pid}`, JSON.stringify(models));
  } catch {
    // ignore storage errors
  }
}

function loadCachedAccountModels(accountId: string): string[] {
  try {
    const raw = db.getSetting(`cached.account_models.${accountId}`);
    if (!raw) return [];
    const parsed = JSON.parse(raw) as string[];
    return Array.isArray(parsed) ? parsed.filter((s) => typeof s === 'string' && s.trim().length > 0) : [];
  } catch {
    return [];
  }
}

async function buildEnrichedAccounts(): Promise<WebAccountProfile[]> {
  const accounts = db.listWebAccounts();
  return await Promise.all(
    accounts.map(async (acc) => {
      const liveDiscovered = accountManager.getDiscoveredModels(acc.id);
      const cached = loadCachedAccountModels(acc.id);
      const models =
        liveDiscovered.length > 0
          ? liveDiscovered
          : cached.length > 0
            ? cached
            : accountManager.getAccountModels(acc);
      return {
        ...acc,
        signedIn: await accountManager.checkAccountSignedIn(acc),
        availableModels: models,
      };
    })
  );
}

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
      models: (configured ? loadCachedProviderModels(pid) : null) || getFallbackModels(pid, vault.getCustomDefaultModel()),
    };
  }

  return {
    defaultProvider: readyCount >= 2 ? 'auto' : (firstReady || 'auto'),
    providerOrder: PROVIDER_ORDER,
    providers,
    customBaseURL: vault.getCustomBaseURL(),
    customDefaultModel: vault.getCustomDefaultModel(),
    proxyPort: phoneBridge.getStatus().proxyPort,
  };
}

function createWindow(): void {
  const iconPath = path.join(__dirname, '..', 'icon.png');
  let savedBounds: { width?: number; height?: number; x?: number; y?: number; maximized?: boolean } = {};
  try {
    const raw = db.getSetting('window.bounds');
    if (raw) savedBounds = JSON.parse(raw) as typeof savedBounds;
  } catch {
    savedBounds = {};
  }

  const validPos =
    typeof savedBounds.x === 'number' &&
    typeof savedBounds.y === 'number' &&
    savedBounds.x > -10000 &&
    savedBounds.y > -10000;

  mainWindow = new BrowserWindow({
    width: savedBounds.width && savedBounds.width >= 960 ? savedBounds.width : 1380,
    height: savedBounds.height && savedBounds.height >= 620 ? savedBounds.height : 860,
    x: validPos ? savedBounds.x : undefined,
    y: validPos ? savedBounds.y : undefined,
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

  if (savedBounds.maximized) {
    mainWindow.maximize();
  }

  const persistBounds = () => {
    if (!mainWindow || mainWindow.isDestroyed()) return;
    if (mainWindow.isMinimized()) return;
    const isMax = mainWindow.isMaximized();
    const b = isMax ? mainWindow.getNormalBounds() : mainWindow.getBounds();
    if (b.x < -10000 || b.y < -10000 || b.width < 600 || b.height < 400) return;
    db.setSetting(
      'window.bounds',
      JSON.stringify({ width: b.width, height: b.height, x: b.x, y: b.y, maximized: isMax })
    );
  };

  let saveTimer: NodeJS.Timeout | null = null;
  const scheduleSave = () => {
    if (saveTimer) clearTimeout(saveTimer);
    saveTimer = setTimeout(persistBounds, 400);
  };
  mainWindow.on('resize', scheduleSave);
  mainWindow.on('move', scheduleSave);
  mainWindow.on('close', persistBounds);
  mainWindow.on('closed', () => {
    mainWindow = null;
    accountManager?.destroyAll();
    skydiveWidget?.close();
    skydive?.dispose();
    app.quit();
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
        // fallback to local config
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
        if (res.ok) {
          const payload = (await res.json()) as { source?: string; models?: AIModelInfo[] };
          if (payload.models && payload.models.length > 0 && payload.source === 'live') {
            saveCachedProviderModels(provider, payload.models);
          }
          return payload;
        }
      } catch {
        // fallback
      }
    }
    const result = await fetchProviderModels(provider, vault, net.fetch as unknown as typeof fetch);
    if (result.source === 'live' && result.models.length > 0) {
      saveCachedProviderModels(provider, result.models);
    }
    return result;
  });

  ipcMain.handle('aether:listConversations', (_, search?: string) => db.listConversations(search));
  ipcMain.handle('aether:createConversation', (_, input: Partial<ConversationRecord>) => db.createConversation(input));
  ipcMain.handle('aether:updateConversation', (_, id: string, patch: Partial<ConversationRecord>) =>
    db.updateConversation(id, patch)
  );
  ipcMain.handle('aether:deleteConversation', (_, id: string) => db.deleteConversation(id));
  ipcMain.handle('aether:listMessages', (_, conversationId: string) => db.listMessages(conversationId));
  ipcMain.handle('aether:deleteMessage', (_, id: string) => db.deleteMessage(id));
  ipcMain.handle('aether:deleteMessagesFrom', (_, conversationId: string, createdAt: number) =>
    db.deleteMessagesFrom(conversationId, createdAt)
  );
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

  ipcMain.handle('aether:rollbackFile', (_, workspaceRoot: string, snapshot: FileRollbackSnapshot) => {
    try {
      const message = applyRollbackSnapshot(workspaceRoot, snapshot);
      return { ok: true, message };
    } catch (err) {
      return { ok: false, message: err instanceof Error ? err.message : String(err) };
    }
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

  ipcMain.handle('aether:spawnTerminalCommand', (_, runId: string, cwd: string, command: string) => {
    const targetCwd = cwd && fs.existsSync(cwd) ? cwd : app.getPath('home');
    const started = Date.now();
    const proc = spawn(command, {
      cwd: targetCwd,
      shell: true,
      windowsHide: true,
    });
    runningTerminalProcs.set(runId, proc);

    proc.stdout?.on('data', (buf: Buffer) => {
      mainWindow?.webContents.send('aether:terminalChunk', {
        runId,
        stream: 'stdout',
        data: buf.toString('utf8'),
      });
    });
    proc.stderr?.on('data', (buf: Buffer) => {
      mainWindow?.webContents.send('aether:terminalChunk', {
        runId,
        stream: 'stderr',
        data: buf.toString('utf8'),
      });
    });
    proc.on('close', (code) => {
      runningTerminalProcs.delete(runId);
      mainWindow?.webContents.send('aether:terminalChunk', {
        runId,
        stream: 'done',
        exitCode: typeof code === 'number' ? code : 0,
        durationMs: Date.now() - started,
      });
    });
    proc.on('error', (err) => {
      runningTerminalProcs.delete(runId);
      mainWindow?.webContents.send('aether:terminalChunk', {
        runId,
        stream: 'stderr',
        data: `${err.message}\n`,
      });
      mainWindow?.webContents.send('aether:terminalChunk', {
        runId,
        stream: 'done',
        exitCode: 1,
        durationMs: Date.now() - started,
      });
    });
    return { started: true };
  });

  ipcMain.handle('aether:killTerminalCommand', (_, runId: string) => {
    const proc = runningTerminalProcs.get(runId);
    if (proc) {
      try {
        proc.kill();
      } catch {
        // ignore
      }
      runningTerminalProcs.delete(runId);
    }
  });

  // Real persistent interactive CMD shell
  ipcMain.handle('aether:shellStart', (_, cwd?: string) => {
    startInteractiveShell(cwd);
    return { ok: true };
  });
  ipcMain.handle('aether:shellWrite', (_, input: string) => {
    if (!interactiveShell || interactiveShell.killed) {
      startInteractiveShell();
    }
    try {
      interactiveShell?.stdin?.write(input);
      return { ok: true };
    } catch {
      return { ok: false };
    }
  });
  ipcMain.handle('aether:shellRestart', (_, cwd?: string) => {
    if (interactiveShell && !interactiveShell.killed) {
      try {
        interactiveShell.kill();
      } catch {
        // ignore
      }
    }
    interactiveShell = null;
    startInteractiveShell(cwd);
    return { ok: true };
  });

  ipcMain.handle(
    'aether:runArenaCompare',
    async (
      _,
      prompt: string,
      targets: Array<{ provider: SelectableProvider; model: string; label: string }>
    ) => {
      const prefs = agentRunner.getPreferences();
      return await Promise.all(
        targets.map(async (target) => {
          const t0 = Date.now();
          try {
            if (target.provider.startsWith('account:')) {
              const accId = target.provider.slice('account:'.length);
              const profile = db.listWebAccounts().find((a) => a.id === accId);
              if (!profile) throw new Error('Аккаунт не найден');
              const ctrl = new AbortController();
              const out = await accountManager.runAccountTurn({
                profile,
                selectedModel: target.model,
                conversationId: `arena_${Date.now()}_${accId}`,
                history: [],
                prompt,
                images: [],
                skipContextHandoff: true,
                signal: ctrl.signal,
                callbacks: { onMeta: () => {}, onToken: () => {} },
              });
              return {
                label: target.label,
                provider: target.provider,
                model: target.model || out.model,
                content: out.content,
                durationMs: Date.now() - t0,
              };
            }

            const out = await runChatCompletion(
              {
                provider: target.provider,
                model: target.model,
                messages: [{ role: 'user', content: prompt }],
                temperature: prefs.temperature,
                maxTokens: prefs.maxTokens,
                stream: false,
              },
              vault
            );
            return {
              label: target.label,
              provider: target.provider,
              model: out.model,
              content: out.content,
              durationMs: Date.now() - t0,
            };
          } catch (err) {
            return {
              label: target.label,
              provider: target.provider,
              model: target.model,
              content: '',
              durationMs: Date.now() - t0,
              error: err instanceof Error ? err.message : String(err),
            };
          }
        })
      );
    }
  );

  ipcMain.handle('aether:skydiveOpenWidget', async () => {
    if (!skydiveWidget) {
      skydiveWidget = new SkydiveWidgetWindow(SkydiveWidgetWindow.resolvePreload(__dirname));
    }
    await skydive?.showCursorOverlay();
    await skydiveWidget.open();
    return { ok: true };
  });
  ipcMain.handle('aether:skydiveCloseWidget', () => {
    skydive?.stop('Виджет закрыт');
    skydive?.hideCursorOverlay();
    skydiveWidget?.close();
    return { ok: true };
  });
  ipcMain.handle('aether:skydiveTranscribe', async (_, audioBase64: string, mimeType: string) => {
    return await transcribeSkydiveAudio(audioBase64, mimeType, vault);
  });
  ipcMain.handle('aether:openLocalFile', async (_, filePath: string) => {
    if (!filePath || !fs.existsSync(filePath)) return { ok: false, error: 'Файл не найден' };
    const err = await shell.openPath(filePath);
    return { ok: !err, error: err || undefined };
  });
  ipcMain.handle('aether:revealLocalFile', (_, filePath: string) => {
    if (filePath && fs.existsSync(filePath)) {
      shell.showItemInFolder(filePath);
    }
    return { ok: true };
  });
  ipcMain.handle('aether:saveLocalFileAs', async (_, sourcePath: string, defaultName: string) => {
    if (!sourcePath || !fs.existsSync(sourcePath)) return { ok: false };
    const res = await dialog.showSaveDialog({
      defaultPath: defaultName || path.basename(sourcePath),
    });
    if (res.canceled || !res.filePath) return { ok: false };
    fs.copyFileSync(sourcePath, res.filePath);
    return { ok: true, path: res.filePath };
  });
  ipcMain.handle('aether:exportHtmlToPdf', async (_, html: string, suggestedName?: string) => {
    const cleanName = (suggestedName || `aether_doc_${Date.now()}.pdf`).replace(/[<>:"/\\|?*]/g, '_');
    const finalName = cleanName.toLowerCase().endsWith('.pdf') ? cleanName : `${cleanName}.pdf`;
    const outDir = getArtifactOutputDir();
    const targetPath = path.join(outDir, finalName);
    const sizeBytes = await renderHtmlToPdfFile(html, targetPath);
    await shell.openPath(targetPath);
    return { ok: true, name: finalName, path: targetPath, sizeBytes };
  });
  ipcMain.handle('aether:skydiveStart', async (_, params: SkydiveStartParams) => {
    if (!skydive) return { ok: false, message: 'Skydive не инициализирован' };
    void skydive.start(params);
    return { ok: true, message: 'Skydive запущен' };
  });
  ipcMain.handle('aether:skydiveStop', () => {
    skydive?.stop('Остановлено пользователем');
    return { ok: true };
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

  ipcMain.handle('aether:listWebAccounts', async () => buildEnrichedAccounts());
  ipcMain.handle('aether:saveWebAccount', async (_, profile: WebAccountProfile) => {
    db.saveWebAccount(profile);
    await phoneBridge.applyPartitionProxy(profile.partition, profile.usePhoneProxy);
    return buildEnrichedAccounts();
  });
  ipcMain.handle('aether:deleteWebAccount', async (_, id: string) => {
    const existing = db.listWebAccounts().find((a) => a.id === id);
    if (existing) {
      await accountManager.clearAccountSession(existing);
    }
    db.deleteWebAccount(id);
    return buildEnrichedAccounts();
  });
  ipcMain.handle('aether:openAccountWindow', async (_, id: string) => {
    const profile = db.listWebAccounts().find((a) => a.id === id);
    if (profile) {
      await accountManager.openAccountWindow(profile);
    }
  });
  ipcMain.handle('aether:refreshAccountModels', async (_, id: string) => {
    const profile = db.listWebAccounts().find((a) => a.id === id);
    if (profile) {
      const discovered = await accountManager.discoverAccountModels(profile);
      if (discovered.length > 0) {
        db.setSetting(`cached.account_models.${profile.id}`, JSON.stringify(discovered));
      }
    }
    return buildEnrichedAccounts();
  });
  ipcMain.handle('aether:clearAccountSession', async (_, id: string) => {
    const profile = db.listWebAccounts().find((a) => a.id === id);
    if (profile) {
      await accountManager.clearAccountSession(profile);
    }
    return buildEnrichedAccounts();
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
      favoriteModels: Array.isArray(prefs.favoriteModels) ? prefs.favoriteModels : [],
      promptTemplates: Array.isArray(prefs.promptTemplates)
        ? prefs.promptTemplates
        : [...DEFAULT_APP_PREFERENCES.promptTemplates],
      skills: Array.isArray(prefs.skills) ? prefs.skills : [...DEFAULT_APP_PREFERENCES.skills],
      plugins: Array.isArray(prefs.plugins) ? prefs.plugins : [...DEFAULT_APP_PREFERENCES.plugins],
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

const gotSingleInstanceLock = app.requestSingleInstanceLock();
if (!gotSingleInstanceLock) {
  app.quit();
} else {
  app.on('second-instance', () => {
    if (mainWindow && !mainWindow.isDestroyed()) {
      if (mainWindow.isMinimized()) mainWindow.restore();
      mainWindow.show();
      mainWindow.focus();
    }
  });
}

app.whenReady().then(async () => {
  if (!gotSingleInstanceLock) return;
  // Allow microphone access for Skydive real-time VAD voice capture
  session.defaultSession.setPermissionRequestHandler((_wc, permission, callback) => {
    if (permission === 'media' || permission === 'notifications') {
      callback(true);
      return;
    }
    callback(false);
  });

  db = new AetherDatabase();
  await db.init();

  vault = new SecretVault(db);
  phoneBridge = new PhoneBridge(db, vault);
  accountManager = new AccountSessionManager(phoneBridge);
  accountManager.setThreadUrlStore({
    get(conversationId: string, accountId: string): string | null {
      try {
        const raw = db.getSetting('account.thread_urls');
        if (!raw) return null;
        const map = JSON.parse(raw) as Record<string, string>;
        return map[`${conversationId}::${accountId}`] || null;
      } catch {
        return null;
      }
    },
    set(conversationId: string, accountId: string, url: string): void {
      try {
        const raw = db.getSetting('account.thread_urls');
        const map = raw ? (JSON.parse(raw) as Record<string, string>) : {};
        map[`${conversationId}::${accountId}`] = url;
        db.setSetting('account.thread_urls', JSON.stringify(map));
      } catch {
        // ignore
      }
    },
    clearAccount(accountId: string): void {
      try {
        const raw = db.getSetting('account.thread_urls');
        if (!raw) return;
        const map = JSON.parse(raw) as Record<string, string>;
        const suffix = `::${accountId}`;
        for (const k of Object.keys(map)) {
          if (k.endsWith(suffix)) delete map[k];
        }
        db.setSetting('account.thread_urls', JSON.stringify(map));
      } catch {
        // ignore
      }
    },
  });
  accountManager.setOnModelsDiscovered((accountId, models) => {
    if (models.length > 0) {
      db.setSetting(`cached.account_models.${accountId}`, JSON.stringify(models));
    }
  });
  mcpManager = new McpManager();

  accountManager.setOnAccountsChanged(() => {
    void buildEnrichedAccounts().then((list) => {
      mainWindow?.webContents.send('aether:accountsChanged', list);
    });
  });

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

  skydive = new SkydiveEngine(vault, (ev) => {
    mainWindow?.webContents.send('aether:skydiveEvent', ev);
    skydiveWidget?.sendEvent(ev);
  });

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
  for (const p of runningTerminalProcs.values()) {
    try {
      p.kill();
    } catch {
      // ignore
    }
  }
  runningTerminalProcs.clear();
  if (interactiveShell && !interactiveShell.killed) {
    try {
      interactiveShell.kill();
    } catch {
      // ignore
    }
    interactiveShell = null;
  }
  skydiveWidget?.close();
  skydive?.dispose();
  accountManager?.destroyAll();
  phoneBridge?.stop();
  mcpManager?.shutdownAll();
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
