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
  durationMs?: number;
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

export type WebAccountService =
  | 'gemini'
  | 'chatgpt'
  | 'claude'
  | 'deepseek'
  | 'mistral'
  | 'qwen'
  | 'perplexity'
  | 'custom';

export interface WebAccountProfile {
  id: string;
  service: WebAccountService;
  label: string;
  url: string;
  partition: string;
  usePhoneProxy: boolean;
  domBridgeEnabled: boolean;
  signedIn?: boolean;
  selectedModel?: string;
  availableModels?: string[];
}

export type SystemPromptPresetId =
  | 'hardcore_agent'
  | 'chatbot'
  | 'senior_dev'
  | 'research'
  | 'custom';

export interface AppPreferences {
  maxAgentSteps: number;
  temperature: number;
  maxTokens: number;
  historyLimit: number;
  systemPromptPreset: SystemPromptPresetId;
  customSystemPrompt: string;
  enabledTools: Record<string, boolean>;
  accountAgentBridge: boolean;
  thinkingDefaultOpen: boolean;
  enterToSend: boolean;
  fontSize: 'sm' | 'md' | 'lg';
  streamingEnabled: boolean;
}

export const DEFAULT_APP_PREFERENCES: AppPreferences = {
  maxAgentSteps: 20,
  temperature: 0.4,
  maxTokens: 4096,
  historyLimit: 0,
  systemPromptPreset: 'hardcore_agent',
  customSystemPrompt: '',
  enabledTools: {
    list_files: true,
    read_file: true,
    search_files: true,
    write_file: true,
    edit_file: true,
    delete_file: true,
    run_command: true,
    fetch_web_page: true,
  },
  accountAgentBridge: true,
  thinkingDefaultOpen: false,
  enterToSend: true,
  fontSize: 'md',
  streamingEnabled: true,
};

export const ACCOUNT_MODEL_PRESETS: Record<WebAccountService, string[]> = {
  gemini: [
    'Auto (текущая)',
    'Gemini 2.5 Pro',
    'Gemini 2.5 Flash',
    'Gemini Deep Research',
    'Thinking',
  ],
  chatgpt: [
    'Auto (текущая)',
    'GPT-4o',
    'o3',
    'o4-mini',
    'o4-mini-high',
    'GPT-4.5',
  ],
  claude: [
    'Auto (текущая)',
    'Claude Opus 4',
    'Claude Sonnet 4',
    'Claude 3.7 Sonnet',
    'Claude 3.5 Haiku',
  ],
  deepseek: ['Auto (текущая)', 'DeepSeek V3', 'DeepSeek R1 (DeepThink)'],
  mistral: ['Auto (текущая)', 'Le Chat Default', 'Thinking'],
  qwen: ['Auto (текущая)', 'Qwen 3', 'QwQ Thinking'],
  perplexity: ['Auto (текущая)', 'Pro Search', 'Deep Research', 'Sonar'],
  custom: ['Auto (текущая)'],
};

export const SYSTEM_PROMPT_PRESETS: Record<
  Exclude<SystemPromptPresetId, 'custom'>,
  { name: string; description: string; prompt: string }
> = {
  hardcore_agent: {
    name: 'Hardcore Agent',
    description: 'Автономный инженер: планирует шаги, проверяет код, запускает сборки и доводит задачу до конца.',
    prompt:
      'Ты — Aether Autonomous Agent. Действуй точно, системно и без воды. В задачах по коду сначала изучай структуру и файлы, вноси точные правки, проверяй результат командами и давай сжатый структурированный отчёт.',
  },
  chatbot: {
    name: 'Универсальный чат',
    description: 'Сбалансированный быстрый ассистент для любых вопросов, текстов и задач.',
    prompt:
      'Ты — Aether, умный универсальный ассистент. Отвечай ясно, структурированно и по делу на языке пользователя.',
  },
  senior_dev: {
    name: 'Senior Developer',
    description: 'Фокус на чистую архитектуру, безопасность, производительность и готовый продакшн-код.',
    prompt:
      'Ты — ведущий архитектор и Senior-разработчик. Пиши чистый, типобезопасный и надёжный код без лишних объяснений; указывай риски, граничные случаи и оптимальные решения.',
  },
  research: {
    name: 'Аналитик и Исследователь',
    description: 'Глубокий разбор сложных тем, сравнительные таблицы, пошаговая логика.',
    prompt:
      'Ты — глубокий аналитик. Структурируй ответы по пунктам, приводи точные аргументы, сравнения и конкретные выводы.',
  },
};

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
