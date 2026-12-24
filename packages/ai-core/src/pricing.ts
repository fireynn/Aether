export interface ModelPricingInfo {
  inputPer1M: number;
  outputPer1M: number;
  badge: string;
  isFree: boolean;
  isSubscription: boolean;
}

const FREE_PROVIDERS = new Set(['groq', 'github', 'cerebras', 'sambanova', 'huggingface', 'nvidia']);

export function getModelPricing(provider: string, modelId: string): ModelPricingInfo {
  const p = (provider || '').toLowerCase();
  const m = (modelId || '').toLowerCase();

  if (p.startsWith('account:')) {
    return {
      inputPer1M: 0,
      outputPer1M: 0,
      badge: 'Подписка · $0',
      isFree: true,
      isSubscription: true,
    };
  }

  if (m.includes(':free') || m === 'openrouter/free' || FREE_PROVIDERS.has(p)) {
    return {
      inputPer1M: 0,
      outputPer1M: 0,
      badge: 'Бесплатно',
      isFree: true,
      isSubscription: false,
    };
  }

  // Claude family
  if (m.includes('opus')) {
    return { inputPer1M: 15, outputPer1M: 75, badge: '~$15 / $75', isFree: false, isSubscription: false };
  }
  if (m.includes('sonnet')) {
    return { inputPer1M: 3, outputPer1M: 15, badge: '~$3 / $15', isFree: false, isSubscription: false };
  }
  if (m.includes('haiku')) {
    return { inputPer1M: 0.8, outputPer1M: 4, badge: '~$0.80 / $4', isFree: false, isSubscription: false };
  }

  // OpenAI family
  if (m.includes('gpt-4o-mini')) {
    return { inputPer1M: 0.15, outputPer1M: 0.6, badge: '~$0.15 / $0.60', isFree: false, isSubscription: false };
  }
  if (m.includes('gpt-4.1-mini') || m.includes('o4-mini') || m.includes('o3-mini')) {
    return { inputPer1M: 0.4, outputPer1M: 1.6, badge: '~$0.40 / $1.60', isFree: false, isSubscription: false };
  }
  if (m.includes('gpt-4.1')) {
    return { inputPer1M: 2, outputPer1M: 8, badge: '~$2 / $8', isFree: false, isSubscription: false };
  }
  if (m.includes('gpt-4o')) {
    return { inputPer1M: 2.5, outputPer1M: 10, badge: '~$2.50 / $10', isFree: false, isSubscription: false };
  }
  if (/\bo1\b|\bo3\b/.test(m)) {
    return { inputPer1M: 10, outputPer1M: 40, badge: '~$10 / $40', isFree: false, isSubscription: false };
  }

  // Gemini family
  if (m.includes('gemini') && m.includes('pro')) {
    return { inputPer1M: 1.25, outputPer1M: 10, badge: '~$1.25 / $10', isFree: false, isSubscription: false };
  }
  if (m.includes('gemini') && m.includes('lite')) {
    return { inputPer1M: 0.075, outputPer1M: 0.3, badge: '~$0.08 / $0.30', isFree: false, isSubscription: false };
  }
  if (m.includes('gemini')) {
    return { inputPer1M: 0.15, outputPer1M: 0.6, badge: '~$0.15 / $0.60', isFree: false, isSubscription: false };
  }

  // DeepSeek
  if (m.includes('deepseek') && m.includes('r1')) {
    return { inputPer1M: 0.55, outputPer1M: 2.19, badge: '~$0.55 / $2.19', isFree: false, isSubscription: false };
  }
  if (m.includes('deepseek')) {
    return { inputPer1M: 0.27, outputPer1M: 1.1, badge: '~$0.27 / $1.10', isFree: false, isSubscription: false };
  }

  // Mistral
  if (m.includes('mistral-large') || m.includes('pixtral-large')) {
    return { inputPer1M: 2, outputPer1M: 6, badge: '~$2 / $6', isFree: false, isSubscription: false };
  }
  if (m.includes('mistral') || m.includes('codestral') || m.includes('magistral')) {
    return { inputPer1M: 0.2, outputPer1M: 0.6, badge: '~$0.20 / $0.60', isFree: false, isSubscription: false };
  }

  // Local / custom Ollama
  if (p === 'custom') {
    return { inputPer1M: 0, outputPer1M: 0, badge: 'Custom / Local', isFree: true, isSubscription: false };
  }

  return { inputPer1M: 0.5, outputPer1M: 1.5, badge: '~$0.50 / $1.50', isFree: false, isSubscription: false };
}

export function estimateTokens(text: string): number {
  if (!text) return 0;
  return Math.max(1, Math.ceil(text.length / 3.6));
}

export function estimateCostUsd(
  provider: string,
  modelId: string,
  inputTokens: number,
  outputTokens: number
): number {
  const p = getModelPricing(provider, modelId);
  if (p.isFree || p.isSubscription) return 0;
  return (inputTokens / 1_000_000) * p.inputPer1M + (outputTokens / 1_000_000) * p.outputPer1M;
}

export function formatUsd(usd: number): string {
  if (!Number.isFinite(usd) || usd <= 0) return '$0.00';
  if (usd < 0.0001) return '<$0.0001';
  if (usd < 0.01) return `$${usd.toFixed(4)}`;
  if (usd < 1) return `$${usd.toFixed(3)}`;
  return `$${usd.toFixed(2)}`;
}

export function formatTokenCount(tokens: number): string {
  if (!Number.isFinite(tokens) || tokens <= 0) return '0';
  if (tokens < 1000) return String(Math.round(tokens));
  if (tokens < 1_000_000) return `${(tokens / 1000).toFixed(1)}k`;
  return `${(tokens / 1_000_000).toFixed(2)}M`;
}
