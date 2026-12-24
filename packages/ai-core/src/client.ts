import {
  getFallbackModels,
  normalizeBaseUrl,
  PROVIDER_ORDER,
  PROVIDERS,
  splitKeyPool,
} from './providers';
import type {
  AIModelInfo,
  ChatCompletionOutput,
  ChatMessageRecord,
  ProviderId,
  SelectableProvider,
  StreamCallbacks,
  ToolDefinition,
} from './types';

export interface OpenAIMessagePayload {
  role: 'system' | 'user' | 'assistant' | 'tool';
  content:
    | string
    | null
    | Array<
        | { type: 'text'; text: string }
        | { type: 'image_url'; image_url: { url: string } }
      >;
  tool_call_id?: string;
  tool_calls?: Array<{
    id: string;
    type: 'function';
    function: { name: string; arguments: string };
  }>;
}

export interface ProviderCredentialsSource {
  getRawKeys(provider: ProviderId): string;
  getCustomBaseURL(): string;
  getCustomDefaultModel(): string;
}

export interface RunCompletionOptions {
  provider: SelectableProvider;
  model: string;
  messages: OpenAIMessagePayload[];
  tools?: ToolDefinition[];
  hasImages?: boolean;
  temperature?: number;
  maxTokens?: number;
  stream?: boolean;
  signal?: AbortSignal;
  fetchImpl?: typeof fetch;
  callbacks?: StreamCallbacks;
}

export function toOpenAIMessages(
  history: ChatMessageRecord[],
  systemPrompt?: string
): { messages: OpenAIMessagePayload[]; hasImages: boolean } {
  const messages: OpenAIMessagePayload[] = [];
  let hasImages = false;

  if (systemPrompt?.trim()) {
    messages.push({ role: 'system', content: systemPrompt.trim() });
  }

  for (const msg of history) {
    if (msg.role === 'user') {
      const imgs = msg.images ?? [];
      if (imgs.length > 0) {
        hasImages = true;
        const parts: Array<{ type: 'text'; text: string } | { type: 'image_url'; image_url: { url: string } }> = [];
        const text = msg.content.trim() || 'Реши задачу на этом изображении. Дай точный и понятный ответ.';
        parts.push({ type: 'text', text });
        for (const img of imgs) {
          const clean = img.base64.includes('base64,')
            ? img.base64.slice(img.base64.indexOf('base64,') + 7)
            : img.base64;
          parts.push({
            type: 'image_url',
            image_url: { url: `data:${img.mimeType || 'image/png'};base64,${clean.replace(/\s+/g, '')}` },
          });
        }
        messages.push({ role: 'user', content: parts });
      } else {
        messages.push({ role: 'user', content: msg.content });
      }
    } else if (msg.role === 'assistant') {
      if (msg.content.trim()) {
        messages.push({ role: 'assistant', content: msg.content });
      }
    }
  }

  return { messages, hasImages };
}

function chatEndpointFor(provider: ProviderId, customBaseURL: string): string | null {
  const base = normalizeBaseUrl(provider === 'custom' ? customBaseURL : PROVIDERS[provider].defaultBaseURL);
  if (!base) return null;
  return base.endsWith('/chat/completions') ? base : `${base}/chat/completions`;
}

function modelsEndpointFor(provider: ProviderId, customBaseURL: string, apiKey?: string): string | null {
  if (provider === 'github') {
    return 'https://models.github.ai/catalog/models';
  }
  if (provider === 'gemini' && apiKey) {
    return `https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(apiKey)}&pageSize=200`;
  }
  const base = normalizeBaseUrl(provider === 'custom' ? customBaseURL : PROVIDERS[provider].defaultBaseURL);
  if (!base) return null;
  if (base.endsWith('/chat/completions')) {
    return `${base.slice(0, -'/chat/completions'.length)}/models`;
  }
  return `${base}/models`;
}

export async function fetchProviderModels(
  provider: ProviderId,
  creds: ProviderCredentialsSource,
  fetchImpl: typeof fetch = fetch
): Promise<{ source: 'live' | 'curated' | 'fallback'; models: AIModelInfo[]; warning?: string }> {
  const fallback = getFallbackModels(provider, creds.getCustomDefaultModel());
  const def = PROVIDERS[provider];
  if (!def.supportsLiveModels) {
    return { source: 'curated', models: fallback };
  }

  const keys = splitKeyPool(creds.getRawKeys(provider));
  if (provider !== 'openrouter' && provider !== 'custom' && keys.length === 0) {
    return { source: 'fallback', models: fallback, warning: `Ключ ${def.name} не задан — показан базовый список.` };
  }

  const url = modelsEndpointFor(provider, creds.getCustomBaseURL(), keys[0]);
  if (!url) {
    return { source: 'fallback', models: fallback, warning: 'Укажите Custom Base URL в настройках.' };
  }

  try {
    const headers: Record<string, string> = { Accept: 'application/json' };
    if (keys[0] && provider !== 'gemini') headers['Authorization'] = `Bearer ${keys[0]}`;
    if (provider === 'openrouter') {
      headers['HTTP-Referer'] = 'https://aether.local';
      headers['X-Title'] = 'Aether';
    }

    const res = await fetchImpl(url, { method: 'GET', headers });
    if (!res.ok) {
      return { source: 'fallback', models: fallback, warning: `HTTP ${res.status} при загрузке моделей.` };
    }
    const rawJson = (await res.json()) as unknown;
    let items: Array<Record<string, unknown>> = [];
    if (Array.isArray(rawJson)) {
      items = rawJson as Array<Record<string, unknown>>;
    } else if (rawJson && typeof rawJson === 'object') {
      const obj = rawJson as { data?: unknown; models?: unknown };
      if (Array.isArray(obj.data)) items = obj.data as Array<Record<string, unknown>>;
      else if (Array.isArray(obj.models)) items = obj.models as Array<Record<string, unknown>>;
    }

    if (provider === 'openrouter') {
      const seen = new Set<string>(['openrouter/free']);
      const list: AIModelInfo[] = [
        { id: 'openrouter/free', name: 'Auto Free Router (Vision + Text)', supportsVision: true, supportsTools: true, contextLength: null },
      ];
      const freeModels: AIModelInfo[] = [];
      const paidModels: AIModelInfo[] = [];
      for (const item of items) {
        const id = typeof item.id === 'string' ? item.id : '';
        if (!id || seen.has(id)) continue;
        seen.add(id);
        const pricing = item.pricing as { prompt?: string; completion?: string } | undefined;
        const isFree =
          id.endsWith(':free') ||
          (pricing?.prompt !== undefined &&
            pricing?.completion !== undefined &&
            Number(pricing.prompt) === 0 &&
            Number(pricing.completion) === 0);
        const arch = item.architecture as { modality?: string; input_modalities?: string[] } | undefined;
        const mods = (arch?.input_modalities ?? []).map((m) => String(m).toLowerCase());
        const low = id.toLowerCase();
        const isVision =
          mods.includes('image') ||
          String(arch?.modality ?? '').toLowerCase().includes('image') ||
          low.includes('-vl') ||
          low.includes('vision') ||
          low.includes('omni') ||
          low.includes('gemini') ||
          low.includes('claude-3') ||
          low.includes('claude-4') ||
          low.includes('gpt-4o') ||
          low.includes('gpt-4.1');
        const entry: AIModelInfo = {
          id,
          name: typeof item.name === 'string' && item.name ? item.name : id,
          supportsVision: isVision,
          supportsTools: true,
          contextLength: typeof item.context_length === 'number' ? item.context_length : null,
        };
        if (isFree) freeModels.push(entry);
        else paidModels.push(entry);
      }
      freeModels.sort((a, b) => Number(b.supportsVision) - Number(a.supportsVision) || a.name.localeCompare(b.name));
      paidModels.sort((a, b) => Number(b.supportsVision) - Number(a.supportsVision) || a.name.localeCompare(b.name));
      list.push(...freeModels, ...paidModels);
      return list.length > 1 ? { source: 'live', models: list } : { source: 'fallback', models: fallback };
    }

    const excluded = [
      'whisper',
      'tts',
      'playai',
      'orpheus',
      'guard',
      'safeguard',
      'moderation',
      'embed',
      'rerank',
      'ocr',
      'voxtral',
      'transcribe',
      'imagen',
      'veo-',
      'lyria',
      'aqa',
    ];
    const fallbackById = new Map(fallback.map((m) => [m.id, m]));
    const seen = new Set<string>();
    const parsed: AIModelInfo[] = [];

    for (const item of items) {
      let id = typeof item.id === 'string' && item.id ? item.id : typeof item.name === 'string' ? item.name : '';
      if (provider === 'gemini' && id.startsWith('models/')) {
        id = id.slice('models/'.length);
      }
      if (!id || seen.has(id)) continue;
      if (item.active === false) continue;
      if (provider === 'mistral' && item.deprecation) continue;
      if (provider === 'gemini') {
        const methods = item.supportedGenerationMethods;
        if (Array.isArray(methods) && !methods.includes('generateContent')) continue;
      }
      const caps = item.capabilities as { completion_chat?: boolean; vision?: boolean } | undefined;
      if (caps?.completion_chat === false) continue;
      const low = id.toLowerCase();
      if (excluded.some((k) => low.includes(k))) continue;

      seen.add(id);
      const known = fallbackById.get(id);
      const rawDisplayName =
        (typeof item.displayName === 'string' && item.displayName) ||
        (typeof item.name === 'string' && item.name && !item.name.startsWith('models/') ? item.name : '') ||
        id;
      const isVision =
        typeof caps?.vision === 'boolean'
          ? caps.vision
          : known?.supportsVision ??
            (low.includes('vision') ||
              low.includes('llama-4') ||
              low.includes('qwen3.8') ||
              low.includes('gemma-4') ||
              low.includes('-vl') ||
              low.includes('vl-') ||
              low.includes('omni') ||
              low.includes('pixtral') ||
              low.includes('gpt-4o') ||
              low.includes('gpt-4.1') ||
              low.includes('gpt-5') ||
              low.includes('claude-') ||
              low.includes('gemini'));

      const ctx =
        typeof item.context_length === 'number'
          ? item.context_length
          : typeof item.context_window === 'number'
            ? item.context_window
            : typeof item.max_context_length === 'number'
              ? item.max_context_length
              : typeof item.inputTokenLimit === 'number'
                ? item.inputTokenLimit
                : known?.contextLength ?? null;

      parsed.push({
        id,
        name: known?.name ?? rawDisplayName,
        supportsVision: isVision,
        supportsTools: known?.supportsTools ?? true,
        contextLength: ctx,
      });
    }

    parsed.sort((a, b) => {
      if (provider === 'mistral') {
        const aLat = a.id.endsWith('-latest') ? 1 : 0;
        const bLat = b.id.endsWith('-latest') ? 1 : 0;
        if (aLat !== bLat) return bLat - aLat;
      }
      if (a.supportsVision !== b.supportsVision) return Number(b.supportsVision) - Number(a.supportsVision);
      return a.id.localeCompare(b.id);
    });

    return parsed.length > 0 ? { source: 'live', models: parsed } : { source: 'fallback', models: fallback };
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    return { source: 'fallback', models: fallback, warning: `Не удалось обновить модели (${msg}).` };
  }
}

export async function runChatCompletion(
  options: RunCompletionOptions,
  creds: ProviderCredentialsSource
): Promise<ChatCompletionOutput> {
  const fetchImpl = options.fetchImpl ?? fetch;

  if (options.provider === 'auto') {
    const candidates: Array<{ provider: ProviderId; model: string }> = [];
    for (const pid of PROVIDER_ORDER) {
      const ready =
        pid === 'custom'
          ? Boolean(normalizeBaseUrl(creds.getCustomBaseURL()))
          : splitKeyPool(creds.getRawKeys(pid)).length > 0;
      if (!ready) continue;
      const models = getFallbackModels(pid, creds.getCustomDefaultModel());
      if (options.hasImages) {
        const vision = models.find((m) => m.supportsVision);
        if (vision) candidates.push({ provider: pid, model: vision.id });
      } else {
        candidates.push({ provider: pid, model: models[0]?.id ?? PROVIDERS[pid].defaultModel });
      }
    }

    if (candidates.length === 0) {
      throw new Error('Не настроен ни один провайдер. Откройте «Ключи API» и добавьте хотя бы один ключ.');
    }

    const errors: string[] = [];
    for (const c of candidates) {
      try {
        return await runSingleProviderCompletion(
          c.provider,
          c.model,
          options.messages,
          creds,
          fetchImpl,
          options.tools,
          options.signal,
          options.callbacks,
          options.temperature,
          options.maxTokens,
          options.stream
        );
      } catch (err) {
        if (options.signal?.aborted) throw err;
        errors.push(`${PROVIDERS[c.provider].name} (${c.model}): ${err instanceof Error ? err.message : String(err)}`);
      }
    }
    throw new Error(`Все настроенные провайдеры вернули ошибку:\n• ${errors.join('\n• ')}`);
  }

  if (options.provider.startsWith('account:')) {
    throw new Error('Аккаунтные подписки обрабатываются через встроенную сессию аккаунта в Aether Desktop.');
  }

  const pid = options.provider as ProviderId;
  const model = options.model.trim() || (pid === 'custom' ? creds.getCustomDefaultModel().trim() || PROVIDERS.custom.defaultModel : PROVIDERS[pid].defaultModel);
  return runSingleProviderCompletion(
    pid,
    model,
    options.messages,
    creds,
    fetchImpl,
    options.tools,
    options.signal,
    options.callbacks,
    options.temperature,
    options.maxTokens,
    options.stream
  );
}

async function runSingleProviderCompletion(
  provider: ProviderId,
  model: string,
  messages: OpenAIMessagePayload[],
  creds: ProviderCredentialsSource,
  fetchImpl: typeof fetch,
  tools?: ToolDefinition[],
  signal?: AbortSignal,
  callbacks?: StreamCallbacks,
  temperature?: number,
  maxTokens?: number,
  stream = true
): Promise<ChatCompletionOutput> {
  const keys = splitKeyPool(creds.getRawKeys(provider));
  if (provider !== 'custom' && keys.length === 0) {
    throw new Error(`API-ключ ${PROVIDERS[provider].name} не задан.`);
  }
  const url = chatEndpointFor(provider, creds.getCustomBaseURL());
  if (!url) {
    throw new Error(`Некорректный Base URL для ${PROVIDERS[provider].name}.`);
  }

  const keyList: Array<string | null> = keys.length > 0 ? keys : [null];
  let lastError: Error | null = null;

  for (let i = 0; i < keyList.length; i++) {
    const key = keyList[i];
    const headers: Record<string, string> = { 'Content-Type': 'application/json' };
    if (key) headers['Authorization'] = `Bearer ${key}`;
    if (provider === 'openrouter') {
      headers['HTTP-Referer'] = 'https://aether.local';
      headers['X-Title'] = 'Aether';
    }

    const body: Record<string, unknown> = {
      model,
      messages,
      stream,
    };
    if (typeof temperature === 'number' && !Number.isNaN(temperature)) {
      body.temperature = temperature;
    }
    if (typeof maxTokens === 'number' && maxTokens > 0) {
      body.max_tokens = maxTokens;
    }
    if (tools && tools.length > 0) {
      body.tools = tools;
      body.tool_choice = 'auto';
    }

    const response = await fetchImpl(url, {
      method: 'POST',
      headers,
      body: JSON.stringify(body),
      signal,
    });

    if (!response.ok) {
      const shouldRotate = [401, 402, 403, 429].includes(response.status) && i + 1 < keyList.length;
      const errText = await response.text().catch(() => '');
      let message = errText.slice(0, 500);
      try {
        const parsed = JSON.parse(errText) as { error?: { message?: string; metadata?: { raw?: string } } };
        if (parsed.error?.message) {
          message = parsed.error.message;
          if (parsed.error.metadata?.raw && parsed.error.metadata.raw !== message) {
            message += ` (${parsed.error.metadata.raw})`;
          }
        }
      } catch {
        // keep raw snippet
      }
      lastError = new Error(`HTTP ${response.status}: ${message || response.statusText}`);
      if (shouldRotate) continue;
      throw lastError;
    }

    const contentType = response.headers.get('content-type') ?? '';
    if (!contentType.includes('text/event-stream') || !response.body) {
      const json = (await response.json()) as {
        model?: string;
        choices?: Array<{
          message?: {
            content?: string | Array<{ text?: string }>;
            reasoning?: string;
            reasoning_content?: string;
            tool_calls?: Array<{ id?: string; function?: { name?: string; arguments?: string } }>;
          };
        }>;
      };
      const usedModel = json.model ?? model;
      callbacks?.onMeta?.({ provider: PROVIDERS[provider].name, model: usedModel });
      const msg = json.choices?.[0]?.message;
      const content =
        typeof msg?.content === 'string'
          ? msg.content
          : Array.isArray(msg?.content)
            ? msg.content.map((p) => p.text ?? '').join('\n')
            : '';
      const reasoning = msg?.reasoning ?? msg?.reasoning_content ?? '';
      const toolCalls = (msg?.tool_calls ?? []).map((tc, idx) => ({
        id: tc.id || `call_${idx}`,
        name: tc.function?.name || '',
        arguments: tc.function?.arguments || '{}',
      }));
      if (reasoning) callbacks?.onReasoning?.(reasoning);
      if (content) callbacks?.onToken?.(content);
      if (toolCalls.length > 0) callbacks?.onToolCalls?.(toolCalls);
      return { provider, model: usedModel, content, reasoning, toolCalls };
    }

    const reader = response.body.getReader();
    const decoder = new TextDecoder('utf-8');
    let sseBuffer = '';
    let content = '';
    let reasoning = '';
    let usedModel = model;
    let metaSent = false;

    const toolCallMap = new Map<number, { id: string; name: string; arguments: string }>();

    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      sseBuffer += decoder.decode(value, { stream: true });

      const lines = sseBuffer.split(/\r?\n/);
      sseBuffer = lines.pop() ?? '';

      for (const rawLine of lines) {
        const line = rawLine.trim();
        if (!line || line.startsWith(':') || !line.startsWith('data:')) continue;
        const payload = line.slice(5).trim();
        if (payload === '[DONE]') continue;

        let chunk: {
          model?: string;
          choices?: Array<{
            delta?: {
              content?: string | null;
              reasoning?: string | null;
              reasoning_content?: string | null;
              tool_calls?: Array<{
                index?: number;
                id?: string;
                function?: { name?: string; arguments?: string };
              }>;
            };
          }>;
        };
        try {
          chunk = JSON.parse(payload);
        } catch {
          continue;
        }

        if (chunk.model) usedModel = chunk.model;
        if (!metaSent) {
          metaSent = true;
          callbacks?.onMeta?.({ provider: PROVIDERS[provider].name, model: usedModel });
        }

        const delta = chunk.choices?.[0]?.delta;
        if (!delta) continue;

        const rDelta = delta.reasoning ?? delta.reasoning_content;
        if (typeof rDelta === 'string' && rDelta.length > 0) {
          reasoning += rDelta;
          callbacks?.onReasoning?.(rDelta);
        }

        if (typeof delta.content === 'string' && delta.content.length > 0) {
          content += delta.content;
          callbacks?.onToken?.(delta.content);
        }

        if (Array.isArray(delta.tool_calls)) {
          for (const tc of delta.tool_calls) {
            const idx = typeof tc.index === 'number' ? tc.index : 0;
            const existing = toolCallMap.get(idx) ?? { id: tc.id || `call_${idx}`, name: '', arguments: '' };
            if (tc.id) existing.id = tc.id;
            if (tc.function?.name) existing.name += tc.function.name;
            if (tc.function?.arguments) existing.arguments += tc.function.arguments;
            toolCallMap.set(idx, existing);
          }
        }
      }
    }

    const toolCalls = Array.from(toolCallMap.entries())
      .sort((a, b) => a[0] - b[0])
      .map(([, v]) => v)
      .filter((v) => v.name.length > 0);

    if (toolCalls.length > 0) {
      callbacks?.onToolCalls?.(toolCalls);
    }

    if (!content.trim() && reasoning.trim() && toolCalls.length === 0) {
      content = reasoning;
      callbacks?.onToken?.(reasoning);
    }

    return { provider, model: usedModel, content, reasoning, toolCalls };
  }

  throw lastError ?? new Error(`Ошибка запроса к ${PROVIDERS[provider].name}`);
}
