export type CurrencyCode = 'RUB' | 'USD';

export const USD_TO_RUB = 92;

export interface ModelPricingInfo {
  inputPer1M: number;
  outputPer1M: number;
  badge: string;
  isFree: boolean;
  isSubscription: boolean;
}

const FREE_PROVIDERS = new Set(['groq', 'github', 'cerebras', 'sambanova', 'huggingface', 'nvidia']);

function formatRatePair(inputUsd: number, outputUsd: number, currency: CurrencyCode): string {
  if (currency === 'RUB') {
    const inRub = Math.round(inputUsd * USD_TO_RUB);
    const outRub = Math.round(outputUsd * USD_TO_RUB);
    return `~${inRub} ₽ / ${outRub} ₽`;
  }
  const fmt = (n: number) => (n < 1 ? `$${n.toFixed(2)}` : `$${Number(n.toFixed(2))}`);
  return `~${fmt(inputUsd)} / ${fmt(outputUsd)}`;
}

export function getModelPricing(
  provider: string,
  modelId: string,
  currency: CurrencyCode = 'RUB'
): ModelPricingInfo {
  const p = (provider || '').toLowerCase();
  const m = (modelId || '').toLowerCase();

  if (p.startsWith('account:')) {
    return {
      inputPer1M: 0,
      outputPer1M: 0,
      badge: currency === 'RUB' ? 'Подписка · 0 ₽' : 'Подписка · $0',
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

  let inputPer1M = 0.5;
  let outputPer1M = 1.5;

  if (m.includes('opus')) {
    inputPer1M = 15;
    outputPer1M = 75;
  } else if (m.includes('sonnet')) {
    inputPer1M = 3;
    outputPer1M = 15;
  } else if (m.includes('haiku')) {
    inputPer1M = 0.8;
    outputPer1M = 4;
  } else if (m.includes('gpt-4o-mini')) {
    inputPer1M = 0.15;
    outputPer1M = 0.6;
  } else if (m.includes('gpt-4.1-mini') || m.includes('o4-mini') || m.includes('o3-mini')) {
    inputPer1M = 0.4;
    outputPer1M = 1.6;
  } else if (m.includes('gpt-4.1')) {
    inputPer1M = 2;
    outputPer1M = 8;
  } else if (m.includes('gpt-4o')) {
    inputPer1M = 2.5;
    outputPer1M = 10;
  } else if (/\bo1\b|\bo3\b/.test(m)) {
    inputPer1M = 10;
    outputPer1M = 40;
  } else if (m.includes('gemini') && m.includes('pro')) {
    inputPer1M = 1.25;
    outputPer1M = 10;
  } else if (m.includes('gemini') && m.includes('lite')) {
    inputPer1M = 0.075;
    outputPer1M = 0.3;
  } else if (m.includes('gemini')) {
    inputPer1M = 0.15;
    outputPer1M = 0.6;
  } else if (m.includes('deepseek') && m.includes('r1')) {
    inputPer1M = 0.55;
    outputPer1M = 2.19;
  } else if (m.includes('deepseek')) {
    inputPer1M = 0.27;
    outputPer1M = 1.1;
  } else if (m.includes('mistral-large') || m.includes('pixtral-large')) {
    inputPer1M = 2;
    outputPer1M = 6;
  } else if (m.includes('mistral') || m.includes('codestral') || m.includes('magistral')) {
    inputPer1M = 0.2;
    outputPer1M = 0.6;
  } else if (p === 'custom') {
    return { inputPer1M: 0, outputPer1M: 0, badge: 'Custom / Local', isFree: true, isSubscription: false };
  }

  return {
    inputPer1M,
    outputPer1M,
    badge: formatRatePair(inputPer1M, outputPer1M, currency),
    isFree: false,
    isSubscription: false,
  };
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
  const p = getModelPricing(provider, modelId, 'USD');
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

export function formatMoney(usd: number, currency: CurrencyCode = 'RUB'): string {
  if (currency === 'USD') return formatUsd(usd);
  if (!Number.isFinite(usd) || usd <= 0) return '0 ₽';
  const rub = usd * USD_TO_RUB;
  if (rub < 0.01) return '<0.01 ₽';
  if (rub < 1) return `${rub.toFixed(2)} ₽`;
  if (rub < 100) return `${rub.toFixed(1)} ₽`;
  return `${Math.round(rub)} ₽`;
}

export function formatTokenCount(tokens: number): string {
  if (!Number.isFinite(tokens) || tokens <= 0) return '0';
  if (tokens < 1000) return String(Math.round(tokens));
  if (tokens < 1_000_000) return `${(tokens / 1000).toFixed(1)}k`;
  return `${(tokens / 1_000_000).toFixed(2)}M`;
}
