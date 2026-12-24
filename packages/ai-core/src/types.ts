export type ProviderId =
  | 'openrouter'
  | 'groq'
  | 'mistral'
  | 'cloudcompute'
  | 'github'
  | 'gemini'
  | 'cerebras'
  | 'sambanova'
  | 'huggingface'
  | 'nvidia'
  | 'custom';

export type SelectableProvider = 'auto' | ProviderId | `account:${string}`;

export interface AIModelInfo {
  id: string;
  name: string;
  supportsVision: boolean;
  supportsTools?: boolean;
  contextLength?: number | null;
}

export interface ProviderDefinition {
  id: ProviderId;
  name: string;
  keyHint: string;
  signupURL: string;
  defaultBaseURL: string;
  defaultModel: string;
  supportsLiveModels: boolean;
  secretName: string;
  fallbackModels: AIModelInfo[];
}

export interface ProviderRuntimeStatus {
  id: ProviderId;
  name: string;
  configured: boolean;
  keyCount: number;
  maskedKey: string | null;
  keyHint: string;
  signupURL: string;
  defaultModel: string;
  models: AIModelInfo[];
}

export interface GatewayConfigPayload {
  defaultProvider: SelectableProvider;
  providerOrder: ProviderId[];
  providers: Record<ProviderId, ProviderRuntimeStatus>;
  customBaseURL: string;
  customDefaultModel: string;
  pinEnabled?: boolean;
  proxyPort?: number;
}

export interface ImageAttachment {
  id: string;
  base64: string;
  mimeType: string;
  name?: string;
  sizeBytes?: number;
}

export interface ToolCallRecord {
  id: string;
  name: string;
  argumentsJson: string;
  status: 'pending' | 'approved' | 'running' | 'completed' | 'rejected' | 'error';
  result?: string;
  diff?: string;
}

export interface ChatMessageRecord {
  id: string;
  conversationId: string;
  role: 'user' | 'assistant' | 'system' | 'tool';
  content: string;
  reasoning?: string;
  images?: ImageAttachment[];
  provider?: string;
  model?: string;
  toolCalls?: ToolCallRecord[];
  createdAt: number;
}

export interface ConversationRecord {
  id: string;
  title: string;
  folder?: string;
  pinned?: boolean;
  systemPrompt?: string;
  provider: SelectableProvider;
  model: string;
  agentMode?: boolean;
  workspacePath?: string;
  createdAt: number;
  updatedAt: number;
}

export interface WebAccountProfile {
  id: string;
  service: 'gemini' | 'chatgpt' | 'claude' | 'deepseek' | 'mistral' | 'qwen' | 'perplexity' | 'custom';
  label: string;
  url: string;
  partition: string;
  usePhoneProxy: boolean;
  domBridgeEnabled: boolean;
  signedIn?: boolean;
}

export interface ToolDefinition {
  type: 'function';
  function: {
    name: string;
    description: string;
    parameters: Record<string, unknown>;
  };
}

export interface StreamCallbacks {
  onToken?: (delta: string) => void;
  onReasoning?: (delta: string) => void;
  onMeta?: (meta: { provider: string; model: string }) => void;
  onToolCalls?: (calls: Array<{ id: string; name: string; arguments: string }>) => void;
}

export interface ChatCompletionOutput {
  provider: ProviderId;
  model: string;
  content: string;
  reasoning: string;
  toolCalls: Array<{ id: string; name: string; arguments: string }>;
}

export interface LanSyncPayload {
  exportedAt: number;
  conversations: ConversationRecord[];
  messages: ChatMessageRecord[];
  keys?: Record<string, string>;
  customBaseURL?: string;
  customDefaultModel?: string;
}
