import type { AetherDesktopAPI } from '../desktopTypes.js';
import type { AetherBridge } from './bridge.js';

export function createDesktopBridge(api: AetherDesktopAPI): AetherBridge {
  let cachedPin = '';
  return {
    isDesktop: true,
    getConfig: () => api.getConfig(),
    saveSettings: (payload) => api.saveSettings(payload),
    setPin: (pin) => {
      cachedPin = pin;
    },
    getPin: () => cachedPin,
    fetchModels: (provider) => api.fetchModels(provider),
    listConversations: (search) => api.listConversations(search),
    createConversation: (input) => api.createConversation(input),
    updateConversation: (id, patch) => api.updateConversation(id, patch),
    deleteConversation: (id) => api.deleteConversation(id),
    listMessages: (conversationId) => api.listMessages(conversationId),
    deleteMessage: (id) => api.deleteMessage(id),
    addManualMessage: (msg) => api.addManualMessage(msg),
    sendMessage: (params) => api.sendMessage(params),
    abortGeneration: (conversationId) => api.abortGeneration(conversationId),
    resolveToolApproval: (requestId, approved) => api.resolveToolApproval(requestId, approved),
    pickWorkspaceFolder: () => api.pickWorkspaceFolder(),
    readWorkspaceTree: (root) => api.readWorkspaceTree(root),
    readWorkspaceFile: (root, rel) => api.readWorkspaceFile(root, rel),
    writeWorkspaceFile: (root, rel, content) => api.writeWorkspaceFile(root, rel, content),
    runTerminalCommand: (cwd, cmd) => api.runTerminalCommand(cwd, cmd),
    getPhoneStatus: () => api.getPhoneStatus(),
    setPhoneGateway: (config) => api.setPhoneGateway(config),
    scanPhoneDevices: () => api.scanPhoneDevices(),
    syncWithPhone: (dir) => api.syncWithPhone(dir),
    listWebAccounts: () => api.listWebAccounts(),
    saveWebAccount: (profile) => api.saveWebAccount(profile),
    deleteWebAccount: (id) => api.deleteWebAccount(id),
    openAccountWindow: (id) => api.openAccountWindow(id),
    clearAccountSession: (id) => api.clearAccountSession(id),
    configureAccountProxy: (partition, useProxy) => api.configureAccountProxy(partition, useProxy),
    getDomBridgeScript: (service, text) => api.getDomBridgeScript(service, text),
    getDomCaptureScript: (service) => api.getDomCaptureScript(service),
    getMcpConfig: () => api.getMcpConfig(),
    saveMcpConfig: (rawJson) => api.saveMcpConfig(rawJson),
    getPreferences: () => api.getPreferences(),
    savePreferences: (prefs) => api.savePreferences(prefs),
    testProviderConnection: (provider) => api.testProviderConnection(provider),
    exportAllData: () => api.exportAllData(),
    clearAllConversations: () => api.clearAllConversations(),
    onStreamEvent: (handler) => api.onStreamEvent(handler),
    onToolApprovalRequest: (handler) => api.onToolApprovalRequest(handler),
    onPhoneStatusChange: (handler) => api.onPhoneStatusChange(handler),
  };
}
