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

export interface FileRollbackSnapshot {
  relativePath: string;
  existed: boolean;
  previousContent: string;
}

export interface ToolCallRecord {
  id: string;
  name: string;
  argumentsJson: string;
  status: 'pending' | 'approved' | 'running' | 'completed' | 'rejected' | 'error';
  result?: string;
  diff?: string;
  durationMs?: number;
  rollback?: FileRollbackSnapshot;
  rolledBack?: boolean;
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

export interface PromptTemplateItem {
  id: string;
  command: string;
  title: string;
  content: string;
}

export interface SkillDefinition {
  id: string;
  slug: string;
  name: string;
  description: string;
  category: 'coding' | 'research' | 'writing' | 'agent' | 'custom';
  instructions: string;
  enabled: boolean;
  source?: 'builtin' | 'user' | 'workspace' | 'plugin';
  pluginId?: string;
}

export interface PluginDefinition {
  id: string;
  name: string;
  version: string;
  description: string;
  category: 'dev' | 'research' | 'productivity' | 'custom';
  enabled: boolean;
  builtin?: boolean;
  rulesPrompt?: string;
  skills: Array<{
    id: string;
    slug: string;
    name: string;
    description: string;
    category: SkillDefinition['category'];
    instructions: string;
  }>;
}

export interface UsageTotals {
  totalInputTokens: number;
  totalOutputTokens: number;
  totalCostUsd: number;
  requestCount: number;
  todayDate: string;
  todayCostUsd: number;
  todayTokens: number;
}

export type SystemPromptPresetId =
  | 'hardcore_agent'
  | 'chatbot'
  | 'senior_dev'
  | 'research'
  | 'custom';

export type AetherThemeId = 'carbon' | 'graphite' | 'oled';

export interface AppPreferences {
  maxAgentSteps: number;
  temperature: number;
  maxTokens: number;
  historyLimit: number;
  systemPromptPreset: SystemPromptPresetId;
  customSystemPrompt: string;
  userMemory: string;
  enabledTools: Record<string, boolean>;
  accountAgentBridge: boolean;
  accountNewChatMode: boolean;
  thinkingDefaultOpen: boolean;
  enterToSend: boolean;
  fontSize: 'sm' | 'md' | 'lg';
  theme: AetherThemeId;
  streamingEnabled: boolean;
  favoriteModels: string[];
  promptTemplates: PromptTemplateItem[];
  skills: SkillDefinition[];
  plugins: PluginDefinition[];
  showCostBadges: boolean;
  currency: 'RUB' | 'USD';
}

export const DEFAULT_SKILLS: SkillDefinition[] = [
  {
    id: 'skill_bug_hunter',
    slug: 'bug-hunter',
    name: 'Bug Hunter',
    description: 'Поиск корневой причины багов, гонок и граничных случаев с минимальным точным фиксом.',
    category: 'coding',
    instructions:
      'Сначала воспроизведи и докажи корневую причину ошибки, проверь смежные вызовы и граничные случаи, внеси минимальный чистый фикс и проверь результат сборкой/тестами.',
    enabled: false,
    source: 'builtin',
  },
  {
    id: 'skill_ui_craft',
    slug: 'ui-craft',
    name: 'Clean UI Craft',
    description: 'Строгий минималистичный дизайн интерфейсов без визуального шума и шаблонных градиентов.',
    category: 'coding',
    instructions:
      'Проектируй интерфейсы чисто, минималистично и иерархично: без лишних рамок, кислотных градиентов и дублирующихся панелей; уделяй внимание типографике, отступам и контрасту.',
    enabled: false,
    source: 'builtin',
  },
  {
    id: 'skill_architect',
    slug: 'architect',
    name: 'System Architect',
    description: 'Проектирование архитектуры, оценка компромиссов и пошаговый план внедрения.',
    category: 'agent',
    instructions:
      'Перед кодом сформулируй чёткую архитектуру, интерфейсы данных, риски и пошаговый план. Избегай избыточной абстракции.',
    enabled: false,
    source: 'builtin',
  },
  {
    id: 'skill_deep_research',
    slug: 'deep-research',
    name: 'Deep Research',
    description: 'Глубокий структурированный анализ с таблицами сравнения и чёткими выводами.',
    category: 'research',
    instructions:
      'Разбирай тему глубоко: сравни альтернативы по критериям, указывай плюсы/минусы, факты и дай однозначную рекомендацию в конце.',
    enabled: false,
    source: 'builtin',
  },
  {
    id: 'skill_test_writer',
    slug: 'tests',
    name: 'Test Engineer',
    description: 'Написание надёжных unit и integration тестов для ключевых и граничных сценариев.',
    category: 'coding',
    instructions:
      'Покрой тестами счастливый путь, граничные значения и обработку ошибок. Не тестируй внутренние детали реализации — тестируй поведение.',
    enabled: false,
    source: 'builtin',
  },
];

export const DEFAULT_PLUGINS: PluginDefinition[] = [
  {
    id: 'plugin_git_toolkit',
    name: 'Git & PR Toolkit',
    version: '1.0.0',
    description: 'Анализ git diff, генерация понятных коммитов и проверка кода перед push.',
    category: 'dev',
    enabled: false,
    builtin: true,
    rulesPrompt:
      'При работе с git проверяй `git status` и `git diff` перед коммитом, пиши лаконичные сообщения коммитов и никогда не коммить секреты или ключи.',
    skills: [
      {
        id: 'plg_git_review',
        slug: 'pr-review',
        name: 'PR & Diff Review',
        description: 'Анализ изменений в ветке и поиск скрытых регрессий перед пушем.',
        category: 'coding',
        instructions: 'Изучи diff, выдели критичные риски, потенциальные баги и лишние правки; предложи точные улучшения.',
      },
    ],
  },
  {
    id: 'plugin_frontend_pro',
    name: 'Frontend & Design Studio',
    version: '1.0.0',
    description: 'Паттерны React/TypeScript/CSS, доступность, производительность и чистый UI.',
    category: 'dev',
    enabled: false,
    builtin: true,
    rulesPrompt:
      'Пиши строго типизированный React + TypeScript без `any`, избегай лишних ререндеров и соблюдай чистую визуальную иерархию.',
    skills: [
      {
        id: 'plg_fe_audit',
        slug: 'ui-audit',
        name: 'UI/UX Audit',
        description: 'Аудит интерфейса: лишний шум, отступы, адаптивность и интуитивность.',
        category: 'coding',
        instructions: 'Проведи аудит UI: найди перегруженные элементы, дублирование действий, проблемы контраста и предложи упрощения.',
      },
    ],
  },
  {
    id: 'plugin_web_research',
    name: 'Web Research & Docs',
    version: '1.0.0',
    description: 'Интеллектуальный разбор веб-страниц и документации через встроенный браузер агента.',
    category: 'research',
    enabled: false,
    builtin: true,
    rulesPrompt:
      'Когда задача касается актуальных API или документации, используй `browse_page` / `fetch_web_page` для проверки фактов и ссылайся на источник.',
    skills: [
      {
        id: 'plg_docs_sum',
        slug: 'docs-digest',
        name: 'Docs Digest',
        description: 'Выжимка сути из технической документации с рабочими примерами.',
        category: 'research',
        instructions: 'Извлеки ключевые эндпоинты, параметры, ограничения и приведи минимальный рабочий пример.',
      },
    ],
  },
  {
    id: 'plugin_python_lab',
    name: 'Python & Automation Lab',
    version: '1.0.0',
    description: 'Скрипты автоматизации, парсинг данных, pytest и чистый Python 3.11+.',
    category: 'productivity',
    enabled: false,
    builtin: true,
    rulesPrompt:
      'Используй современный Python с type hints, `pathlib`, обработкой ошибок и понятным CLI-выводом.',
    skills: [
      {
        id: 'plg_py_opt',
        slug: 'py-script',
        name: 'Automation Script',
        description: 'Быстрый надёжный Python-скрипт с минимальными зависимостями.',
        category: 'coding',
        instructions: 'Напиши самодостаточный Python-скрипт, предпочитая стандартную библиотеку, с проверкой входных данных.',
      },
    ],
  },
];

export const DEFAULT_PROMPT_TEMPLATES: PromptTemplateItem[] = [
  {
    id: 'tpl_fix',
    command: '/fix',
    title: 'Найти и исправить баг',
    content: 'Найди причину ошибки, исправь код и проверь сборку/тесты: ',
  },
  {
    id: 'tpl_explain',
    command: '/explain',
    title: 'Подробное объяснение',
    content: 'Подробно и понятным языком разбери, как это работает: ',
  },
  {
    id: 'tpl_review',
    command: '/review',
    title: 'Код-ревью и безопасность',
    content: 'Проведи жёсткое код-ревью: найди баги, гонки, уязвимости и предложи исправления: ',
  },
  {
    id: 'tpl_plan',
    command: '/plan',
    title: 'Архитектурный план',
    content: 'Составь пошаговый технический план реализации с чеклистом и оценкой рисков: ',
  },
];

export const DEFAULT_APP_PREFERENCES: AppPreferences = {
  maxAgentSteps: 20,
  temperature: 0.4,
  maxTokens: 16384,
  historyLimit: 0,
  systemPromptPreset: 'hardcore_agent',
  customSystemPrompt: '',
  userMemory: '',
  enabledTools: {
    list_files: true,
    read_file: true,
    search_files: true,
    write_file: true,
    edit_file: true,
    delete_file: true,
    run_command: true,
    fetch_web_page: true,
    browse_page: true,
    create_pdf: true,
    create_file: true,
  },
  accountAgentBridge: true,
  accountNewChatMode: false,
  thinkingDefaultOpen: false,
  enterToSend: true,
  fontSize: 'md',
  theme: 'carbon',
  streamingEnabled: true,
  favoriteModels: [],
  promptTemplates: DEFAULT_PROMPT_TEMPLATES,
  skills: DEFAULT_SKILLS,
  plugins: DEFAULT_PLUGINS,
  showCostBadges: true,
  currency: 'RUB',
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
    description: 'Автономный инженер: строит план, правит файлы, создаёт PDF/документы, запускает сборки и тесты.',
    prompt:
      'Ты — Aether Autonomous Agent. Действуй точно, системно и без воды. Если пользователь просит PDF-файл, конспект в PDF, таблицу или любой файл — ВСЕГДА вызывай встроенный инструмент `create_pdf` (передавая красивый HTML/CSS формата A4) или `create_file` (для CSV/MD/TXT/JSON/кода), чтобы пользователь сразу получил готовый файл в чате. В задачах по коду изучи файлы, внеси точные правки, проверь сборку/тесты и дай краткий отчёт.',
  },
  chatbot: {
    name: 'Универсальный чат',
    description: 'Сбалансированный быстрый ассистент для любых вопросов, текстов, PDF-документов и задач.',
    prompt:
      'Ты — Aether, умный универсальный ассистент. Отвечай ясно, структурированно и по делу на языке пользователя. Если пользователь просит скинуть PDF или файл — используй инструмент `create_pdf` или `create_file`, чтобы создать настоящий готовый файл.',
  },
  senior_dev: {
    name: 'Senior Developer',
    description: 'Фокус на чистую архитектуру, безопасность, производительность и продакшн-код.',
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
