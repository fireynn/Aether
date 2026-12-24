import type {
  AIModelInfo,
  AppPreferences,
  ChatMessageRecord,
  ConversationRecord,
  FileRollbackSnapshot,
  GatewayConfigPayload,
  ImageAttachment,
  ProviderId,
  SelectableProvider,
  WebAccountProfile,
} from '@aether/ai-core';
import type {
  AgentApprovalRequest,
  ArenaCompareResult,
  ArenaTarget,
  McpServerStatus,
  PhoneGatewayStatus,
  SkydiveEventPayload,
  SkydiveStartPayload,
  StreamEvent,
  TerminalChunkEvent,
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
  deleteMessagesFrom(conversationId: string, createdAt: number): Promise<void>;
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
  rollbackFile(workspaceRoot: string, snapshot: FileRollbackSnapshot): Promise<{ ok: boolean; message: string }>;
  pickWorkspaceFolder(): Promise<string | null>;
  readWorkspaceTree(rootPath: string): Promise<WorkspaceTreeNode[]>;
  readWorkspaceFile(rootPath: string, relativePath: string): Promise<string>;
  writeWorkspaceFile(rootPath: string, relativePath: string, content: string): Promise<{ ok: boolean }>;
  runTerminalCommand(cwd: string, command: string): Promise<TerminalCommandResult>;
  spawnTerminalCommand(runId: string, cwd: string, command: string): Promise<{ started: boolean }>;
  killTerminalCommand(runId: string): Promise<void>;
  runArenaCompare(prompt: string, targets: ArenaTarget[]): Promise<ArenaCompareResult[]>;

  getPhoneStatus(): Promise<PhoneGatewayStatus>;
  setPhoneGateway(config: { enabled: boolean; host?: string; apiPort?: number; proxyPort?: number; pin?: string }): Promise<PhoneGatewayStatus>;
  scanPhoneDevices(): Promise<PhoneGatewayStatus>;
  syncWithPhone(direction: 'push' | 'pull' | 'both'): Promise<{ ok: boolean; message: string }>;

  listWebAccounts(): Promise<WebAccountProfile[]>;
  saveWebAccount(profile: WebAccountProfile): Promise<WebAccountProfile[]>;
  deleteWebAccount(id: string): Promise<WebAccountProfile[]>;
  openAccountWindow(id: string): Promise<void>;
  refreshAccountModels(id: string): Promise<WebAccountProfile[]>;
  clearAccountSession(id: string): Promise<WebAccountProfile[]>;
  configureAccountProxy(partition: string, usePhoneProxy: boolean): Promise<void>;
  getDomBridgeScript(service: WebAccountProfile['service'], text: string): Promise<string>;
  getDomCaptureScript(service: WebAccountProfile['service']): Promise<string>;

  getMcpConfig(): Promise<{ rawJson: string; servers: McpServerStatus[] }>;
  saveMcpConfig(rawJson: string): Promise<{ ok: boolean; servers: McpServerStatus[]; error?: string }>;

  getPreferences(): Promise<AppPreferences>;
  savePreferences(prefs: AppPreferences): Promise<AppPreferences>;
  testProviderConnection(provider: ProviderId): Promise<{ ok: boolean; latencyMs: number; message: string }>;
  exportAllData(): Promise<string>;
  clearAllConversations(): Promise<void>;

  onStreamEvent(handler: (event: StreamEvent) => void): () => void;
  onToolApprovalRequest(handler: (req: AgentApprovalRequest) => void): () => void;
  onPhoneStatusChange(handler: (status: PhoneGatewayStatus) => void): () => void;
  onTerminalChunk(handler: (chunk: TerminalChunkEvent) => void): () => void;
  onAccountsChanged(handler: (accounts: WebAccountProfile[]) => void): () => void;
  skydiveOpenWidget(): Promise<{ ok: boolean }>;
  skydiveCloseWidget(): Promise<{ ok: boolean }>;
  skydiveStart(params: SkydiveStartPayload): Promise<{ ok: boolean; message: string }>;
  skydiveStop(): Promise<{ ok: boolean }>;
  onSkydiveEvent(handler: (ev: SkydiveEventPayload) => void): () => void;
  openLocalFile(filePath: string): Promise<{ ok: boolean; error?: string }>;
  revealLocalFile(filePath: string): Promise<{ ok: boolean }>;
  saveLocalFileAs(sourcePath: string, defaultName: string): Promise<{ ok: boolean; path?: string }>;
  exportHtmlToPdf(html: string, suggestedName?: string): Promise<{ ok: boolean; name: string; path: string; sizeBytes: number }>;
  shellStart(cwd?: string): Promise<{ ok: boolean }>;
  shellWrite(input: string): Promise<{ ok: boolean }>;
  shellRestart(cwd?: string): Promise<{ ok: boolean }>;
  onShellOutput(handler: (chunk: string) => void): () => void;
}
