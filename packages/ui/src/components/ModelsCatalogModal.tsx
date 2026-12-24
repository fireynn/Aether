import React, { useMemo, useState } from 'react';
import {
  Bot,
  Check,
  Code,
  Eye,
  Globe,
  Plus,
  RefreshCw,
  Search,
  Sparkles,
  Star,
  X,
  Zap,
} from 'lucide-react';
import {
  ACCOUNT_MODEL_PRESETS,
  getModelPricing,
  type AIModelInfo,
  type CurrencyCode,
  type GatewayConfigPayload,
  type ProviderId,
  type SelectableProvider,
  type WebAccountProfile,
} from '@aether/ai-core';

export interface CatalogModelEntry {
  key: string; // `${provider}::${model}`
  provider: SelectableProvider;
  model: string;
  title: string;
  subtitle: string;
  sourceLabel: string;
  isAccount: boolean;
  accountId?: string;
  signedIn?: boolean;
  tags: Array<'code' | 'vision' | 'thinking' | 'fast' | 'agent'>;
  contextLabel: string;
}

type TaskFilter = 'all' | 'favorites' | 'code' | 'vision' | 'thinking' | 'fast' | 'agent';

interface ModelsCatalogModalProps {
  open: boolean;
  isDesktop: boolean;
  currency?: CurrencyCode;
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  modelsByProvider: Record<string, AIModelInfo[]>;
  activeProvider: SelectableProvider;
  activeModel: string;
  favoriteModels: string[];
  loadingModels: boolean;
  onClose: () => void;
  onSelect: (provider: SelectableProvider, model: string) => void;
  onToggleFavorite: (modelKey: string) => void;
  onRefreshProvider: (provider: ProviderId) => void;
  onRefreshAccountModels: (accountId: string) => Promise<void>;
  onOpenSettings: (tab: 'accounts' | 'keys') => void;
}

function fmtCtx(ctx?: number | null): string {
  if (!ctx) return '';
  if (ctx >= 1_000_000) return `${(ctx / 1_000_000).toFixed(ctx % 1_000_000 === 0 ? 0 : 1)}M`;
  if (ctx >= 1_000) return `${Math.round(ctx / 1_000)}K`;
  return String(ctx);
}

function inferTags(name: string, id: string, supportsVision: boolean, supportsTools: boolean): CatalogModelEntry['tags'] {
  const low = `${name} ${id}`.toLowerCase();
  const tags: CatalogModelEntry['tags'] = [];
  if (supportsVision || /vision|vl|4o|gemini|claude|pixtral|omni/.test(low)) tags.push('vision');
  if (/code|coder|codestral|sonnet|opus|gpt-4|gemini 2\.5 pro|harbon|deepseek/.test(low)) tags.push('code');
  if (/reason|think|r1|o3|o4|qwq|magistral|deep research|opus/.test(low)) tags.push('thinking');
  if (/flash|mini|haiku|instant|fast|8b|lightning|lite/.test(low)) tags.push('fast');
  if (supportsTools || /pro|sonnet|opus|gpt-4|o3|o4|harbon|agent|gemini/.test(low)) tags.push('agent');
  return tags;
}

export const ModelsCatalogModal: React.FC<ModelsCatalogModalProps> = ({
  open,
  isDesktop,
  currency = 'RUB',
  config,
  webAccounts,
  modelsByProvider,
  activeProvider,
  activeModel,
  favoriteModels,
  loadingModels,
  onClose,
  onSelect,
  onToggleFavorite,
  onRefreshProvider,
  onRefreshAccountModels,
  onOpenSettings,
}) => {
  const [query, setQuery] = useState('');
  const [filter, setFilter] = useState<TaskFilter>('all');
  const [customTarget, setCustomTarget] = useState<SelectableProvider | ''>('');
  const [customModelName, setCustomModelName] = useState('');
  const [refreshingAccId, setRefreshingAccId] = useState<string | null>(null);

  const favSet = useMemo(() => new Set(favoriteModels), [favoriteModels]);

  // Build ONLY actually available models (connected accounts + configured APIs)
  const entries = useMemo<CatalogModelEntry[]>(() => {
    const out: CatalogModelEntry[] = [];

    const signed = webAccounts.filter((a) => a.signedIn);
    const accountList = isDesktop ? (signed.length > 0 ? signed : webAccounts) : signed;
    for (const acc of accountList) {
      const providerKey: SelectableProvider = `account:${acc.id}`;
      const subModels =
        acc.availableModels && acc.availableModels.length > 0
          ? acc.availableModels
          : ACCOUNT_MODEL_PRESETS[acc.service] || ['Auto (текущая)'];
      for (const sub of subModels) {
        const low = sub.toLowerCase();
        const normalized = low.startsWith('auto') || low.startsWith('авто') ? '' : sub;
        out.push({
          key: `${providerKey}::${normalized}`,
          provider: providerKey,
          model: normalized,
          title: sub,
          subtitle: acc.signedIn ? 'Подписка аккаунта · Активен' : 'Требуется вход в Настройках',
          sourceLabel: acc.label.replace(/\s*\(Аккаунт.*\)$/i, ''),
          isAccount: true,
          accountId: acc.id,
          signedIn: Boolean(acc.signedIn),
          tags: inferTags(sub, acc.service, true, true),
          contextLabel: 'Sub',
        });
      }
    }

    if (config) {
      for (const pid of config.providerOrder) {
        const info = config.providers[pid];
        if (!info?.configured) continue;
        const models = modelsByProvider[pid] || info.models || [];
        for (const m of models) {
          out.push({
            key: `${pid}::${m.id}`,
            provider: pid,
            model: m.id,
            title: m.name,
            subtitle: m.id,
            sourceLabel: info.name,
            isAccount: false,
            signedIn: true,
            tags: inferTags(m.name, m.id, m.supportsVision, m.supportsTools !== false),
            contextLabel: fmtCtx(m.contextLength),
          });
        }
      }
    }

    return out;
  }, [isDesktop, webAccounts, config, modelsByProvider]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return entries
      .filter((item) => {
        if (filter === 'favorites' && !favSet.has(item.key)) return false;
        if (filter !== 'all' && filter !== 'favorites' && !item.tags.includes(filter)) return false;
        if (!q) return true;
        return (
          item.title.toLowerCase().includes(q) ||
          item.subtitle.toLowerCase().includes(q) ||
          item.sourceLabel.toLowerCase().includes(q)
        );
      })
      .sort((a, b) => Number(favSet.has(b.key)) - Number(favSet.has(a.key)));
  }, [entries, filter, query, favSet]);

  const customTargets = useMemo<Array<{ value: SelectableProvider; label: string }>>(() => {
    const list: Array<{ value: SelectableProvider; label: string }> = [];
    if (isDesktop) {
      for (const acc of webAccounts) {
        list.push({ value: `account:${acc.id}`, label: acc.label });
      }
    }
    if (config) {
      for (const pid of config.providerOrder) {
        if (config.providers[pid]?.configured) {
          list.push({ value: pid, label: config.providers[pid].name });
        }
      }
    }
    return list;
  }, [isDesktop, webAccounts, config]);

  if (!open) return null;

  const effectiveTarget = customTarget || customTargets[0]?.value || '';

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card catalog-modal" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div style={{ display: 'flex', alignItems: 'center', gap: 9 }}>
            <Sparkles size={16} />
            <strong>Все доступные модели</strong>
            <span className="mini-chip">{entries.length}</span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <button
              type="button"
              className="btn-ghost"
              style={{ fontSize: 11.5 }}
              onClick={() => {
                onClose();
                onOpenSettings(isDesktop ? 'accounts' : 'keys');
              }}
            >
              <Plus size={12} />
              Подключить ещё
            </button>
            <button type="button" className="btn-icon" onClick={onClose}>
              <X size={15} />
            </button>
          </div>
        </div>

        {/* Search + Task Grouping Bar */}
        <div className="catalog-toolbar">
          <div className="search-wrap" style={{ flex: 1, minWidth: 200 }}>
            <Search size={13} />
            <input
              autoFocus
              className="search-input"
              placeholder="Поиск среди доступных моделей, аккаунтов, API..."
              value={query}
              onChange={(e) => setQuery(e.target.value)}
            />
          </div>

          <div className="catalog-filters">
            {(
              [
                ['all', 'Все'],
                ['favorites', 'Избранное'],
                ['code', 'Код'],
                ['vision', 'Фото'],
                ['thinking', 'Думающие'],
                ['fast', 'Быстрые'],
                ['agent', 'Агент'],
              ] as Array<[TaskFilter, string]>
            ).map(([id, label]) => (
              <button
                key={id}
                type="button"
                className={`catalog-filter-pill ${filter === id ? 'active' : ''}`}
                onClick={() => setFilter(id)}
              >
                {id === 'favorites' && <Star size={11} />}
                {id === 'code' && <Code size={11} />}
                {id === 'vision' && <Eye size={11} />}
                {id === 'thinking' && <Sparkles size={11} />}
                {id === 'fast' && <Zap size={11} />}
                {id === 'agent' && <Bot size={11} />}
                <span>{label}</span>
              </button>
            ))}
          </div>
        </div>

        {/* Refresh Connected Sources Strip */}
        {(webAccounts.some((a) => a.signedIn) || (config && config.providerOrder.some((p) => config.providers[p]?.configured))) && (
          <div className="catalog-refresh-strip">
            <span style={{ fontSize: 11, color: 'var(--text-muted)' }}>Обновить модели:</span>
            {isDesktop &&
              webAccounts
                .filter((a) => a.signedIn)
                .map((acc) => (
                  <button
                    key={acc.id}
                    type="button"
                    className="mini-chip"
                    style={{ cursor: 'pointer', gap: 4 }}
                    disabled={refreshingAccId === acc.id}
                    onClick={async () => {
                      setRefreshingAccId(acc.id);
                      try {
                        await onRefreshAccountModels(acc.id);
                      } finally {
                        setRefreshingAccId(null);
                      }
                    }}
                  >
                    <RefreshCw size={10} />
                    {acc.label.replace(/\s*\(Аккаунт.*\)$/i, '')}
                  </button>
                ))}
            {config?.providerOrder
              .filter((p) => config.providers[p]?.configured)
              .map((pid) => (
                <button
                  key={pid}
                  type="button"
                  className="mini-chip"
                  style={{ cursor: 'pointer', gap: 4 }}
                  disabled={loadingModels}
                  onClick={() => onRefreshProvider(pid)}
                >
                  <RefreshCw size={10} />
                  {config.providers[pid].name}
                </button>
              ))}
          </div>
        )}

        {/* Model Cards Grid */}
        <div className="modal-body">
          {filtered.length === 0 ? (
            <div className="settings-empty-box">
              {entries.length === 0
                ? 'У вас пока нет подключённых аккаунтов или API. Нажмите «Подключить ещё» выше — в каталоге появятся только ваши доступные модели.'
                : 'По выбранному фильтру ничего не найдено.'}
            </div>
          ) : (
            <div className="catalog-grid">
              {filtered.map((item) => {
                const isSelected = activeProvider === item.provider && (activeModel || '') === item.model;
                const isFav = favSet.has(item.key);
                const pricing = getModelPricing(item.provider, item.model || item.title, currency);
                return (
                  <div
                    key={item.key}
                    className={`catalog-card ${isSelected ? 'selected' : ''}`}
                    onClick={() => {
                      onSelect(item.provider, item.model);
                      onClose();
                    }}
                  >
                    <div className="catalog-card-top">
                      <span className="catalog-source-tag">
                        {item.isAccount ? (
                          <Globe size={11} color={item.signedIn ? 'var(--green)' : 'var(--text-muted)'} />
                        ) : (
                          <span className="status-dot green" style={{ width: 6, height: 6 }} />
                        )}
                        <span>{item.sourceLabel}</span>
                      </span>

                      <div style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
                        <span
                          className={`mini-chip mono ${pricing.isFree ? 'green' : ''}`}
                          title={
                            pricing.isSubscription
                              ? 'Входит в вашу подписку ($0 API)'
                              : pricing.isFree
                                ? 'Бесплатный тариф'
                                : `Примерно $${pricing.inputPer1M} вход / $${pricing.outputPer1M} выход за 1M токенов`
                          }
                        >
                          {pricing.badge}
                        </span>
                        {item.contextLabel && !item.isAccount && (
                          <span className="mini-chip mono">{item.contextLabel}</span>
                        )}
                        <button
                          type="button"
                          className={`star-btn ${isFav ? 'active' : ''}`}
                          title={isFav ? 'Убрать из избранного' : 'В избранное ⭐'}
                          onClick={(e) => {
                            e.stopPropagation();
                            onToggleFavorite(item.key);
                          }}
                        >
                          <Star size={12} fill={isFav ? 'currentColor' : 'none'} />
                        </button>
                      </div>
                    </div>

                    <div className="catalog-card-title" title={item.title}>
                      {item.title}
                    </div>
                    <div className="catalog-card-sub mono" title={item.subtitle}>
                      {item.subtitle}
                    </div>

                    <div className="catalog-card-foot">
                      <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>
                        {item.tags.slice(0, 3).map((t) => (
                          <span key={t} className="mini-chip">
                            {t === 'vision'
                              ? 'Фото'
                              : t === 'code'
                                ? 'Код'
                                : t === 'thinking'
                                  ? 'Думающая'
                                  : t === 'fast'
                                    ? 'Быстрая'
                                    : 'Агент'}
                          </span>
                        ))}
                      </div>
                      {isSelected && <Check size={13} color="var(--green)" />}
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        {/* Custom Model Name Launcher (e.g. Harbon 4 / custom Ollama tag) */}
        {customTargets.length > 0 && (
          <div className="modal-footer" style={{ flexWrap: 'wrap' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 6, flex: 1, minWidth: 260 }}>
              <select
                value={effectiveTarget}
                onChange={(e) => setCustomTarget(e.target.value as SelectableProvider)}
                style={{ padding: '5px 8px', fontSize: 12, maxWidth: 180 }}
              >
                {customTargets.map((t) => (
                  <option key={t.value} value={t.value}>
                    {t.label}
                  </option>
                ))}
              </select>
              <input
                placeholder="Ввести модель вручную (напр. Harbon 4, o3-pro, llama3.3)..."
                value={customModelName}
                onChange={(e) => setCustomModelName(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' && effectiveTarget && customModelName.trim()) {
                    onSelect(effectiveTarget, customModelName.trim());
                    setCustomModelName('');
                    onClose();
                  }
                }}
                style={{ flex: 1, padding: '5px 9px', fontSize: 12 }}
              />
              <button
                type="button"
                className="btn-primary"
                disabled={!effectiveTarget || !customModelName.trim()}
                onClick={() => {
                  if (!effectiveTarget || !customModelName.trim()) return;
                  onSelect(effectiveTarget, customModelName.trim());
                  setCustomModelName('');
                  onClose();
                }}
              >
                Выбрать
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};
