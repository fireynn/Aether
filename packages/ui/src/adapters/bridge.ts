import type {
  AIModelInfo,
  AppPreferences,
  ChatMessageRecord,
  ConversationRecord,
  GatewayConfigPayload,
  ImageAttachment,
  ProviderId,
  SelectableProvider,
  WebAccountProfile,
} from '@aether/ai-core';
import type {
  AgentApprovalRequest,
  McpServerStatus,
  PhoneGatewayStatus,
  StreamEvent,
  TerminalCommandResult,
  WorkspaceTreeNode,
} from '../desktopTypes.js';

export interface AetherBridge {
  isDesktop: boolean;
  getConfig(): Promise<GatewayConfigPayload>;
  saveSettings(payload: {
    keys?: Record<string, string>;
    customBaseURL?: string;
    customDefaultModel?: string;
    pin?: string;
  }): Promise<GatewayConfigPayload>;
  setPin(pin: string): void;
  getPin(): string;
  fetchModels(provider: ProviderId): Promise<{ source: string; models: AIModelInfo[]; warning?: string }>;
  listConversations(search?: string): Promise<ConversationRecord[]>;
  createConversation(input: Partial<ConversationRecord>): Promise<ConversationRecord>;
  updateConversation(id: string, patch: Partial<ConversationRecord>): Promise<ConversationRecord>;
  deleteConversation(id: string): Promise<void>;
  listMessages(conversationId: string): Promise<ChatMessageRecord[]>;
  deleteMessage(id: string): Promise<void>;
  addManualMessage(message: Omit<ChatMessageRecord, 'id' | 'createdAt'>): Promise<ChatMessageRecord>;
  sendMessage(params: {
    conversationId: string;
    content: string;
    images: ImageAttachment[];
    provider: SelectableProvider;
    model: string;
    agentMode: boolean;
    approvalPolicy: 'ask' | 'safe' | 'auto';
  }): Promise<{ userMessageId: string; assistantMessageId: string }>;
  abortGeneration(conversationId: string): Promise<void>;
  resolveToolApproval(requestId: string, approved: boolean): Promise<void>;
  pickWorkspaceFolder(): Promise<string | null>;
  readWorkspaceTree(rootPath: string): Promise<WorkspaceTreeNode[]>;
  readWorkspaceFile(rootPath: string, relativePath: string): Promise<string>;
  writeWorkspaceFile(rootPath: string, relativePath: string, content: string): Promise<{ ok: boolean }>;
  runTerminalCommand(cwd: string, command: string): Promise<TerminalCommandResult>;

  // Phone VPN Gateway & LAN Sync
  getPhoneStatus(): Promise<PhoneGatewayStatus>;
  setPhoneGateway(config: { enabled: boolean; host?: string; apiPort?: number; proxyPort?: number; pin?: string }): Promise<PhoneGatewayStatus>;
  scanPhoneDevices(): Promise<PhoneGatewayStatus>;
  syncWithPhone(direction: 'push' | 'pull' | 'both'): Promise<{ ok: boolean; message: string }>;

  // Web Subscription Accounts
  listWebAccounts(): Promise<WebAccountProfile[]>;
  saveWebAccount(profile: WebAccountProfile): Promise<WebAccountProfile[]>;
  deleteWebAccount(id: string): Promise<WebAccountProfile[]>;
  openAccountWindow(id: string): Promise<void>;
  clearAccountSession(id: string): Promise<WebAccountProfile[]>;
  configureAccountProxy(partition: string, usePhoneProxy: boolean): Promise<void>;
  getDomBridgeScript(service: WebAccountProfile['service'], text: string): Promise<string>;
  getDomCaptureScript(service: WebAccountProfile['service']): Promise<string>;

  // MCP
  getMcpConfig(): Promise<{ rawJson: string; servers: McpServerStatus[] }>;
  saveMcpConfig(rawJson: string): Promise<{ ok: boolean; servers: McpServerStatus[]; error?: string }>;

  // Preferences & Utilities
  getPreferences(): Promise<AppPreferences>;
  savePreferences(prefs: AppPreferences): Promise<AppPreferences>;
  testProviderConnection(provider: ProviderId): Promise<{ ok: boolean; latencyMs: number; message: string }>;
  exportAllData(): Promise<string>;
  clearAllConversations(): Promise<void>;

  // Subscriptions
  onStreamEvent(handler: (event: StreamEvent) => void): () => void;
  onToolApprovalRequest(handler: (req: AgentApprovalRequest) => void): () => void;
  onPhoneStatusChange(handler: (status: PhoneGatewayStatus) => void): () => void;
}
