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
  ToolCallRecord,
  WebAccountProfile,
} from '@aether/ai-core';

export interface PhoneGatewayStatus {
  enabled: boolean;
  connected: boolean;
  host: string;
  apiPort: number;
  proxyPort: number;
  discoveredDevices: Array<{ name: string; host: string; port: number }>;
  pin?: string;
}

export interface AgentApprovalRequest {
  requestId: string;
  conversationId: string;
  toolCallId: string;
  toolName: string;
  argumentsJson: string;
  previewDiff?: string;
  summary: string;
}

export interface McpServerStatus {
  name: string;
  transport: 'stdio' | 'http';
  connected: boolean;
  toolCount: number;
  error?: string;
}

export interface StreamEvent {
  conversationId: string;
  messageId: string;
  type: 'token' | 'reasoning' | 'meta' | 'tool_call' | 'tool_update' | 'done' | 'error';
  delta?: string;
  provider?: string;
  model?: string;
  toolCall?: ToolCallRecord;
  error?: string;
}

export interface WorkspaceTreeNode {
  name: string;
  relativePath: string;
  kind: 'file' | 'dir';
  children?: WorkspaceTreeNode[];
}

export interface TerminalCommandResult {
  exitCode: number;
  stdout: string;
  stderr: string;
  durationMs: number;
}

export interface TerminalChunkEvent {
  runId: string;
  stream: 'stdout' | 'stderr' | 'done';
  data?: string;
  exitCode?: number;
  durationMs?: number;
}

export interface ArenaTarget {
  provider: SelectableProvider;
  model: string;
  label: string;
}

export interface ArenaCompareResult {
  label: string;
  provider: SelectableProvider;
  model: string;
  content: string;
  durationMs: number;
  error?: string;
}

export interface AetherDesktopAPI {
  isDesktop: true;
  getConfig(): Promise<GatewayConfigPayload>;
  saveSettings(payload: {
    keys?: Record<string, string>;
    customBaseURL?: string;
    customDefaultModel?: string;
  }): Promise<GatewayConfigPayload>;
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
  skydiveTranscribe(audioBase64: string, mimeType: string): Promise<{ ok: boolean; text: string; provider?: string; error?: string }>;
  openLocalFile(filePath: string): Promise<{ ok: boolean; error?: string }>;
  revealLocalFile(filePath: string): Promise<{ ok: boolean }>;
  saveLocalFileAs(sourcePath: string, defaultName: string): Promise<{ ok: boolean; path?: string }>;
  exportHtmlToPdf(html: string, suggestedName?: string): Promise<{ ok: boolean; name: string; path: string; sizeBytes: number }>;
  shellStart(cwd?: string): Promise<{ ok: boolean }>;
  shellWrite(input: string): Promise<{ ok: boolean }>;
  shellRestart(cwd?: string): Promise<{ ok: boolean }>;
  onShellOutput(handler: (chunk: string) => void): () => void;
  skydiveStart(params: SkydiveStartPayload): Promise<{ ok: boolean; message: string }>;
  skydiveStop(): Promise<{ ok: boolean }>;
  onSkydiveEvent(handler: (ev: SkydiveEventPayload) => void): () => void;
}

export interface SkydiveStartPayload {
  goal: string;
  mode: 'act' | 'guide';
  provider: string;
  model: string;
  maxSteps?: number;
  minimizeMainWindow?: boolean;
}

export interface SkydiveEventPayload {
  type: 'status' | 'step' | 'speak' | 'done' | 'error';
  running?: boolean;
  step?: number;
  maxSteps?: number;
  thought?: string;
  actionsSummary?: string;
  durationMs?: number;
  costUsd?: number;
  totalCostUsd?: number;
  speakText?: string;
  message?: string;
}
