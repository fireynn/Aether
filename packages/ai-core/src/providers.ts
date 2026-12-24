import type { AIModelInfo, ProviderDefinition, ProviderId } from './types';

export const PROVIDER_ORDER: ProviderId[] = [
  'openrouter',
  'groq',
  'mistral',
  'cloudcompute',
  'github',
  'gemini',
  'cerebras',
  'sambanova',
  'huggingface',
  'nvidia',
  'custom',
];

export const PROVIDERS: Record<ProviderId, ProviderDefinition> = {
  openrouter: {
    id: 'openrouter',
    name: 'OpenRouter',
    keyHint: 'sk-or-v1-...',
    signupURL: 'https://openrouter.ai/settings/keys',
    defaultBaseURL: 'https://openrouter.ai/api/v1',
    defaultModel: 'openrouter/free',
    supportsLiveModels: true,
    secretName: 'OPENROUTER_API_KEY',
    fallbackModels: [
      { id: 'openrouter/free', name: 'Auto Free Router (Vision + Text)', supportsVision: true, supportsTools: true, contextLength: null },
      { id: 'nvidia/nemotron-3.5-super-vl:free', name: 'NVIDIA Nemotron 3.5 Super VL (Free)', supportsVision: true, supportsTools: true, contextLength: 1_000_000 },
      { id: 'google/gemma-4-31b-it:free', name: 'Google Gemma 4 31B IT (Free)', supportsVision: true, supportsTools: true, contextLength: 131_072 },
      { id: 'google/gemma-4-26b-a4b-it:free', name: 'Google Gemma 4 26B A4B IT (Free)', supportsVision: true, supportsTools: true, contextLength: 131_072 },
      { id: 'nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free', name: 'NVIDIA Nemotron 3 Nano Omni 30B (Free)', supportsVision: true, supportsTools: true, contextLength: 262_144 },
      { id: 'nvidia/nemotron-3-ultra-550b-a55b:free', name: 'NVIDIA Nemotron 3 Ultra 550B (Free)', supportsVision: false, supportsTools: true, contextLength: 1_000_000 },
      { id: 'nvidia/nemotron-3.5-lightning:free', name: 'NVIDIA Nemotron 3.5 Lightning (Free)', supportsVision: false, supportsTools: true, contextLength: 1_000_000 },
    ],
  },
  groq: {
    id: 'groq',
    name: 'Groq',
    keyHint: 'gsk_...',
    signupURL: 'https://console.groq.com/keys',
    defaultBaseURL: 'https://api.groq.com/openai/v1',
    defaultModel: 'qwen/qwen3.8-27b',
    supportsLiveModels: true,
    secretName: 'GROQ_API_KEY',
    fallbackModels: [
      { id: 'meta-llama/llama-4-scout-17b-16e-instruct', name: 'Llama 4 Scout 17B Vision (Ультрабыстрая)', supportsVision: true, supportsTools: true, contextLength: 131_072 },
      { id: 'meta-llama/llama-4-maverick-17b-128e-instruct', name: 'Llama 4 Maverick 17B Vision (Точная)', supportsVision: true, supportsTools: true, contextLength: 131_072 },
      { id: 'qwen/qwen3.8-27b', name: 'Qwen 3.8 27B (Vision + Reasoning)', supportsVision: true, supportsTools: true, contextLength: 131_072 },
      { id: 'openai/gpt-oss-120b', name: 'OpenAI GPT-OSS 120B (Reasoning)', supportsVision: false, supportsTools: true, contextLength: 131_072 },
      { id: 'openai/gpt-oss-20b', name: 'OpenAI GPT-OSS 20B (Fast)', supportsVision: false, supportsTools: true, contextLength: 131_072 },
      { id: 'llama-3.1-8b-instant', name: 'Llama 3.1 8B Instant', supportsVision: false, supportsTools: true, contextLength: 131_072 },
    ],
  },
  mistral: {
    id: 'mistral',
    name: 'Mistral',
    keyHint: 'Mistral API key',
    signupURL: 'https://console.mistral.ai/api-keys',
    defaultBaseURL: 'https://api.mistral.ai/v1',
    defaultModel: 'mistral-small-latest',
    supportsLiveModels: true,
    secretName: 'MISTRAL_API_KEY',
    fallbackModels: [
      { id: 'mistral-small-latest', name: 'Mistral Small Latest (Vision + Text)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
      { id: 'mistral-large-latest', name: 'Mistral Large Latest (Vision + Reasoning)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
      { id: 'mistral-medium-latest', name: 'Mistral Medium Latest (Vision)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
      { id: 'pixtral-large-latest', name: 'Pixtral Large Latest (Vision)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
      { id: 'pixtral-12b-2409', name: 'Pixtral 12B (Vision)', supportsVision: true, supportsTools: false, contextLength: 128_000 },
      { id: 'magistral-small-latest', name: 'Magistral Small Latest (Reasoning)', supportsVision: false, supportsTools: true, contextLength: 128_000 },
      { id: 'codestral-latest', name: 'Codestral Latest (Code)', supportsVision: false, supportsTools: true, contextLength: 256_000 },
      { id: 'ministral-8b-latest', name: 'Ministral 8B Latest (Fast)', supportsVision: false, supportsTools: true, contextLength: 128_000 },
    ],
  },
  cloudcompute: {
    id: 'cloudcompute',
    name: 'CloudCompute',
    keyHint: 'cc-...',
    signupURL: 'https://app.cloudcompute.ru',
    defaultBaseURL: 'https://app.cloudcompute.ru/api/v1',
    defaultModel: 'openai/gpt-4o-mini',
    supportsLiveModels: true,
    secretName: 'CLOUDCOMPUTE_API_KEY',
    fallbackModels: [
      { id: 'openai/gpt-4o-mini', name: 'OpenAI GPT-4o Mini (Быстрая Vision)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
      { id: 'openai/gpt-4.1-mini', name: 'OpenAI GPT-4.1 Mini (Vision)', supportsVision: true, supportsTools: true, contextLength: 1_000_000 },
      { id: 'anthropic/claude-haiku-4.5', name: 'Claude Haiku 4.5 (Fast Vision)', supportsVision: true, supportsTools: true, contextLength: 200_000 },
      { id: 'openai/gpt-4o', name: 'OpenAI GPT-4o (Vision)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
      { id: 'anthropic/claude-sonnet-4.6', name: 'Claude Sonnet 4.6 (Vision + Tools)', supportsVision: true, supportsTools: true, contextLength: 200_000 },
      { id: 'anthropic/claude-opus-4.6', name: 'Claude Opus 4.6 (Vision + Reasoning)', supportsVision: true, supportsTools: true, contextLength: 200_000 },
    ],
  },
  github: {
    id: 'github',
    name: 'GitHub Models',
    keyHint: 'github_pat_... / ghp_...',
    signupURL: 'https://github.com/settings/personal-access-tokens',
    defaultBaseURL: 'https://models.github.ai/inference',
    defaultModel: 'openai/gpt-4o',
    supportsLiveModels: false,
    secretName: 'GITHUB_MODELS_TOKEN',
    fallbackModels: [
      { id: 'openai/gpt-4o', name: 'OpenAI GPT-4o (Vision, Free GitHub)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
      { id: 'openai/gpt-4.1', name: 'OpenAI GPT-4.1 (Vision, Free GitHub)', supportsVision: true, supportsTools: true, contextLength: 1_000_000 },
      { id: 'openai/gpt-4.1-mini', name: 'OpenAI GPT-4.1 Mini (Vision)', supportsVision: true, supportsTools: true, contextLength: 1_000_000 },
      { id: 'openai/gpt-4o-mini', name: 'OpenAI GPT-4o Mini (Vision)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
      { id: 'openai/o4-mini', name: 'OpenAI o4-mini (Reasoning + Vision)', supportsVision: true, supportsTools: true, contextLength: 200_000 },
      { id: 'meta/llama-4-scout-17b-16e-instruct', name: 'Llama 4 Scout 17B (Vision)', supportsVision: true, supportsTools: true, contextLength: 131_072 },
      { id: 'deepseek/deepseek-r1', name: 'DeepSeek R1 (Reasoning)', supportsVision: false, supportsTools: false, contextLength: 128_000 },
      { id: 'mistral-ai/mistral-medium-2505', name: 'Mistral Medium (Vision)', supportsVision: true, supportsTools: true, contextLength: 128_000 },
    ],
  },
  gemini: {
    id: 'gemini',
    name: 'Gemini',
    keyHint: 'AIza...',
    signupURL: 'https://aistudio.google.com/apikey',
    defaultBaseURL: 'https://generativelanguage.googleapis.com/v1beta/openai',
    defaultModel: 'gemini-3.8-flash',
    supportsLiveModels: false,
    secretName: 'GEMINI_API_KEY',
    fallbackModels: [
      { id: 'gemini-3.8-flash', name: 'Gemini 3.8 Flash (Vision + Reasoning)', supportsVision: true, supportsTools: true, contextLength: 1_048_576 },
      { id: 'gemini-2.5-flash', name: 'Gemini 2.5 Flash (Vision)', supportsVision: true, supportsTools: true, contextLength: 1_048_576 },
      { id: 'gemini-2.5-flash-lite', name: 'Gemini 2.5 Flash-Lite (Fast Vision)', supportsVision: true, supportsTools: true, contextLength: 1_048_576 },
    ],
  },
  cerebras: {
    id: 'cerebras',
    name: 'Cerebras',
    keyHint: 'csk-...',
    signupURL: 'https://cloud.cerebras.ai/',
    defaultBaseURL: 'https://api.cerebras.ai/v1',
    defaultModel: 'gpt-oss-120b',
    supportsLiveModels: true,
    secretName: 'CEREBRAS_API_KEY',
    fallbackModels: [
      { id: 'gpt-oss-120b', name: 'OpenAI GPT-OSS 120B (Ultra-fast)', supportsVision: false, supportsTools: true, contextLength: 131_072 },
      { id: 'qwen-3.8-27b', name: 'Qwen 3.8 27B (Fast)', supportsVision: false, supportsTools: true, contextLength: 131_072 },
      { id: 'llama3.1-8b', name: 'Llama 3.1 8B (Instant)', supportsVision: false, supportsTools: true, contextLength: 131_072 },
    ],
  },
  sambanova: {
    id: 'sambanova',
    name: 'SambaNova',
    keyHint: 'SambaNova key',
    signupURL: 'https://cloud.sambanova.ai/apis',
    defaultBaseURL: 'https://api.sambanova.ai/v1',
    defaultModel: 'gemma-4-31B-it',
    supportsLiveModels: true,
    secretName: 'SAMBANOVA_API_KEY',
    fallbackModels: [
      { id: 'gemma-4-31B-it', name: 'Google Gemma 4 31B IT (Vision)', supportsVision: true, supportsTools: true, contextLength: 131_072 },
      { id: 'gpt-oss-120b', name: 'OpenAI GPT-OSS 120B', supportsVision: false, supportsTools: true, contextLength: 131_072 },
      { id: 'DeepSeek-V3.2', name: 'DeepSeek V3.2', supportsVision: false, supportsTools: true, contextLength: 131_072 },
      { id: 'MiniMax-M3.1-Flash', name: 'MiniMax M3.1 Flash', supportsVision: false, supportsTools: true, contextLength: 131_072 },
    ],
  },
  huggingface: {
    id: 'huggingface',
    name: 'HuggingFace',
    keyHint: 'hf_...',
    signupURL: 'https://huggingface.co/settings/tokens',
    defaultBaseURL: 'https://router.huggingface.co/v1',
    defaultModel: 'Qwen/Qwen2.5-VL-72B-Instruct:fastest',
    supportsLiveModels: false,
    secretName: 'HF_TOKEN',
    fallbackModels: [
      { id: 'Qwen/Qwen2.5-VL-72B-Instruct:fastest', name: 'Qwen 2.5 VL 72B (Vision)', supportsVision: true, supportsTools: false, contextLength: 128_000 },
      { id: 'deepseek-ai/DeepSeek-R1:fastest', name: 'DeepSeek R1 (Reasoning)', supportsVision: false, supportsTools: false, contextLength: 128_000 },
      { id: 'openai/gpt-oss-120b:fastest', name: 'OpenAI GPT-OSS 120B', supportsVision: false, supportsTools: true, contextLength: 131_072 },
      { id: 'Qwen/Qwen3-32B:fastest', name: 'Qwen 3 32B', supportsVision: false, supportsTools: true, contextLength: 131_072 },
    ],
  },
  nvidia: {
    id: 'nvidia',
    name: 'NVIDIA NIM',
    keyHint: 'nvapi-...',
    signupURL: 'https://build.nvidia.com/',
    defaultBaseURL: 'https://integrate.api.nvidia.com/v1',
    defaultModel: 'meta/llama-3.2-90b-vision-instruct',
    supportsLiveModels: true,
    secretName: 'NVIDIA_API_KEY',
    fallbackModels: [
      { id: 'meta/llama-3.2-90b-vision-instruct', name: 'Llama 3.2 90B Vision', supportsVision: true, supportsTools: false, contextLength: 128_000 },
      { id: 'nvidia/llama-3.3-nemotron-super-49b-v1', name: 'Nemotron Super 49B (Reasoning)', supportsVision: false, supportsTools: true, contextLength: 128_000 },
      { id: 'deepseek-ai/deepseek-r1', name: 'DeepSeek R1 (NVIDIA NIM)', supportsVision: false, supportsTools: false, contextLength: 128_000 },
    ],
  },
  custom: {
    id: 'custom',
    name: 'Custom API',
    keyHint: 'Bearer key (опц.)',
    signupURL: '',
    defaultBaseURL: '',
    defaultModel: 'gpt-4o-mini',
    supportsLiveModels: true,
    secretName: 'CUSTOM_API_KEY',
    fallbackModels: [
      { id: 'gpt-4o-mini', name: 'Custom Model', supportsVision: true, supportsTools: true, contextLength: null },
    ],
  },
};

export function splitKeyPool(raw: string | undefined | null): string[] {
  if (!raw) return [];
  return raw
    .split(/[\r\n,;]+/)
    .map((k) => k.trim())
    .filter(Boolean);
}

export function maskApiKey(key: string): string {
  if (key.length <= 10) return '****';
  return `${key.slice(0, 5)}…${key.slice(-4)}`;
}

export function normalizeBaseUrl(raw: string): string {
  let out = raw.trim();
  while (out.endsWith('/')) out = out.slice(0, -1);
  return out;
}

export function getFallbackModels(provider: ProviderId, customDefaultModel?: string): AIModelInfo[] {
  if (provider === 'custom' && customDefaultModel?.trim()) {
    const m = customDefaultModel.trim();
    return [{ id: m, name: `${m} (Custom)`, supportsVision: true, supportsTools: true, contextLength: null }];
  }
  return PROVIDERS[provider].fallbackModels;
}
