import { contextBridge, ipcRenderer } from 'electron';

const api = {
  isDesktop: true,
  getConfig: () => ipcRenderer.invoke('aether:getConfig'),
  saveSettings: (payload: unknown) => ipcRenderer.invoke('aether:saveSettings', payload),
  fetchModels: (provider: string) => ipcRenderer.invoke('aether:fetchModels', provider),
  listConversations: (search?: string) => ipcRenderer.invoke('aether:listConversations', search),
  createConversation: (input: unknown) => ipcRenderer.invoke('aether:createConversation', input),
  updateConversation: (id: string, patch: unknown) => ipcRenderer.invoke('aether:updateConversation', id, patch),
  deleteConversation: (id: string) => ipcRenderer.invoke('aether:deleteConversation', id),
  listMessages: (conversationId: string) => ipcRenderer.invoke('aether:listMessages', conversationId),
  deleteMessage: (id: string) => ipcRenderer.invoke('aether:deleteMessage', id),
  deleteMessagesFrom: (conversationId: string, createdAt: number) =>
    ipcRenderer.invoke('aether:deleteMessagesFrom', conversationId, createdAt),
  addManualMessage: (msg: unknown) => ipcRenderer.invoke('aether:addManualMessage', msg),
  sendMessage: (params: unknown) => ipcRenderer.invoke('aether:sendMessage', params),
  abortGeneration: (conversationId: string) => ipcRenderer.invoke('aether:abortGeneration', conversationId),
  resolveToolApproval: (requestId: string, approved: boolean) =>
    ipcRenderer.invoke('aether:resolveToolApproval', requestId, approved),
  rollbackFile: (workspaceRoot: string, snapshot: unknown) =>
    ipcRenderer.invoke('aether:rollbackFile', workspaceRoot, snapshot),
  pickWorkspaceFolder: () => ipcRenderer.invoke('aether:pickWorkspaceFolder'),
  readWorkspaceTree: (rootPath: string) => ipcRenderer.invoke('aether:readWorkspaceTree', rootPath),
  readWorkspaceFile: (rootPath: string, relativePath: string) =>
    ipcRenderer.invoke('aether:readWorkspaceFile', rootPath, relativePath),
  writeWorkspaceFile: (rootPath: string, relativePath: string, content: string) =>
    ipcRenderer.invoke('aether:writeWorkspaceFile', rootPath, relativePath, content),
  runTerminalCommand: (cwd: string, command: string) =>
    ipcRenderer.invoke('aether:runTerminalCommand', cwd, command),
  spawnTerminalCommand: (runId: string, cwd: string, command: string) =>
    ipcRenderer.invoke('aether:spawnTerminalCommand', runId, cwd, command),
  killTerminalCommand: (runId: string) =>
    ipcRenderer.invoke('aether:killTerminalCommand', runId),
  runArenaCompare: (prompt: string, targets: unknown) =>
    ipcRenderer.invoke('aether:runArenaCompare', prompt, targets),

  getPhoneStatus: () => ipcRenderer.invoke('aether:getPhoneStatus'),
  setPhoneGateway: (config: unknown) => ipcRenderer.invoke('aether:setPhoneGateway', config),
  scanPhoneDevices: () => ipcRenderer.invoke('aether:scanPhoneDevices'),
  syncWithPhone: (direction: string) => ipcRenderer.invoke('aether:syncWithPhone', direction),

  listWebAccounts: () => ipcRenderer.invoke('aether:listWebAccounts'),
  saveWebAccount: (profile: unknown) => ipcRenderer.invoke('aether:saveWebAccount', profile),
  deleteWebAccount: (id: string) => ipcRenderer.invoke('aether:deleteWebAccount', id),
  openAccountWindow: (id: string) => ipcRenderer.invoke('aether:openAccountWindow', id),
  refreshAccountModels: (id: string) => ipcRenderer.invoke('aether:refreshAccountModels', id),
  clearAccountSession: (id: string) => ipcRenderer.invoke('aether:clearAccountSession', id),
  configureAccountProxy: (partition: string, usePhoneProxy: boolean) =>
    ipcRenderer.invoke('aether:configureAccountProxy', partition, usePhoneProxy),
  getDomBridgeScript: (service: string, text: string) =>
    ipcRenderer.invoke('aether:getDomBridgeScript', service, text),
  getDomCaptureScript: (service: string) => ipcRenderer.invoke('aether:getDomCaptureScript', service),

  getMcpConfig: () => ipcRenderer.invoke('aether:getMcpConfig'),
  saveMcpConfig: (rawJson: string) => ipcRenderer.invoke('aether:saveMcpConfig', rawJson),

  getPreferences: () => ipcRenderer.invoke('aether:getPreferences'),
  savePreferences: (prefs: unknown) => ipcRenderer.invoke('aether:savePreferences', prefs),
  testProviderConnection: (provider: string) => ipcRenderer.invoke('aether:testProviderConnection', provider),
  exportAllData: () => ipcRenderer.invoke('aether:exportAllData'),
  clearAllConversations: () => ipcRenderer.invoke('aether:clearAllConversations'),

  onStreamEvent: (handler: (ev: unknown) => void) => {
    const listener = (_: Electron.IpcRendererEvent, ev: unknown) => handler(ev);
    ipcRenderer.on('aether:stream', listener);
    return () => ipcRenderer.removeListener('aether:stream', listener);
  },
  onToolApprovalRequest: (handler: (req: unknown) => void) => {
    const listener = (_: Electron.IpcRendererEvent, req: unknown) => handler(req);
    ipcRenderer.on('aether:toolApproval', listener);
    return () => ipcRenderer.removeListener('aether:toolApproval', listener);
  },
  onPhoneStatusChange: (handler: (st: unknown) => void) => {
    const listener = (_: Electron.IpcRendererEvent, st: unknown) => handler(st);
    ipcRenderer.on('aether:phoneStatus', listener);
    return () => ipcRenderer.removeListener('aether:phoneStatus', listener);
  },
  onTerminalChunk: (handler: (chunk: unknown) => void) => {
    const listener = (_: Electron.IpcRendererEvent, chunk: unknown) => handler(chunk);
    ipcRenderer.on('aether:terminalChunk', listener);
    return () => ipcRenderer.removeListener('aether:terminalChunk', listener);
  },
  onAccountsChanged: (handler: (accounts: unknown) => void) => {
    const listener = (_: Electron.IpcRendererEvent, accounts: unknown) => handler(accounts);
    ipcRenderer.on('aether:accountsChanged', listener);
    return () => ipcRenderer.removeListener('aether:accountsChanged', listener);
  },
  skydiveOpenWidget: () => ipcRenderer.invoke('aether:skydiveOpenWidget'),
  skydiveCloseWidget: () => ipcRenderer.invoke('aether:skydiveCloseWidget'),
  skydiveTranscribe: (audioBase64: string, mimeType: string) =>
    ipcRenderer.invoke('aether:skydiveTranscribe', audioBase64, mimeType),
  openLocalFile: (filePath: string) => ipcRenderer.invoke('aether:openLocalFile', filePath),
  revealLocalFile: (filePath: string) => ipcRenderer.invoke('aether:revealLocalFile', filePath),
  saveLocalFileAs: (sourcePath: string, defaultName: string) =>
    ipcRenderer.invoke('aether:saveLocalFileAs', sourcePath, defaultName),
  exportHtmlToPdf: (html: string, suggestedName?: string) =>
    ipcRenderer.invoke('aether:exportHtmlToPdf', html, suggestedName),
  shellStart: (cwd?: string) => ipcRenderer.invoke('aether:shellStart', cwd),
  shellWrite: (input: string) => ipcRenderer.invoke('aether:shellWrite', input),
  shellRestart: (cwd?: string) => ipcRenderer.invoke('aether:shellRestart', cwd),
  onShellOutput: (handler: (chunk: string) => void) => {
    const listener = (_: Electron.IpcRendererEvent, chunk: string) => handler(chunk);
    ipcRenderer.on('aether:shellOutput', listener);
    return () => ipcRenderer.removeListener('aether:shellOutput', listener);
  },
  skydiveStart: (params: unknown) => ipcRenderer.invoke('aether:skydiveStart', params),
  skydiveStop: () => ipcRenderer.invoke('aether:skydiveStop'),
  onSkydiveEvent: (handler: (ev: unknown) => void) => {
    const listener = (_: Electron.IpcRendererEvent, ev: unknown) => handler(ev);
    ipcRenderer.on('aether:skydiveEvent', listener);
    return () => ipcRenderer.removeListener('aether:skydiveEvent', listener);
  },
};

contextBridge.exposeInMainWorld('aetherDesktop', api);
