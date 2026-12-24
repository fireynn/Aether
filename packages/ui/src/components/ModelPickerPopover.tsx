import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Check,
  ChevronDown,
  Globe,
  Plus,
  RefreshCw,
  Search,
  Sparkles,
  Zap,
} from 'lucide-react';
import {
  ACCOUNT_MODEL_PRESETS,
  type AIModelInfo,
  type GatewayConfigPayload,
  type ProviderId,
  type SelectableProvider,
  type WebAccountProfile,
} from '@aether/ai-core';

interface ModelPickerPopoverProps {
  isDesktop: boolean;
  placement?: 'up' | 'down';
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  modelsByProvider: Record<string, AIModelInfo[]>;
  provider: SelectableProvider;
  model: string;
  loadingModels: boolean;
  onSelect: (provider: SelectableProvider, model: string) => void;
  onRefreshProvider: (provider: ProviderId) => void;
  onOpenSettings: (tab: 'accounts' | 'keys') => void;
}

function fmtCtx(ctx?: number | null): string {
  if (!ctx) return '';
  if (ctx >= 1_000_000) return `${(ctx / 1_000_000).toFixed(ctx % 1_000_000 === 0 ? 0 : 1)}M`;
  if (ctx >= 1_000) return `${Math.round(ctx / 1_000)}K`;
  return String(ctx);
}

export const ModelPickerPopover: React.FC<ModelPickerPopoverProps> = ({
  isDesktop,
  placement = 'down',
  config,
  webAccounts,
  modelsByProvider,
  provider,
  model,
  loadingModels,
  onSelect,
  onRefreshProvider,
  onOpenSettings,
}) => {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');
  const [activeTab, setActiveTab] = useState<'all' | 'accounts' | 'api'>('all');
  const [customModelInput, setCustomModelInput] = useState('');
  const wrapRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const onDocClick = (e: MouseEvent) => {
      if (wrapRef.current && !wrapRef.current.contains(e.target as Node)) {
        setOpen(false);
      }
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setOpen(false);
    };
    document.addEventListener('mousedown', onDocClick);
    document.addEventListener('keydown', onKey);
    return () => {
      document.removeEventListener('mousedown', onDocClick);
      document.removeEventListener('keydown', onKey);
    };
  }, [open]);

  // ONLY configured API providers! Zero unconfigured clutter.
  const configuredProviders = useMemo<ProviderId[]>(() => {
    if (!config) return [];
    return config.providerOrder.filter((pid) => Boolean(config.providers[pid]?.configured));
  }, [config]);

  // Show signed-in accounts first (or all added accounts if user hasn't signed in yet so they can manage them)
  const signedInAccounts = useMemo(
    () => (isDesktop ? webAccounts.filter((a) => a.signedIn) : []),
    [isDesktop, webAccounts]
  );
  const visibleAccounts = useMemo(() => {
    if (!isDesktop) return [];
    return signedInAccounts.length > 0 ? signedInAccounts : webAccounts;
  }, [isDesktop, signedInAccounts, webAccounts]);

  const currentTriggerLabel = useMemo(() => {
    if (provider === 'auto') {
      return { prefix: 'AUTO', name: 'Авто-выбор (доступные API)', signed: true };
    }
    if (provider.startsWith('account:')) {
      const id = provider.slice('account:'.length);
      const acc = webAccounts.find((a) => a.id === id);
      const subModel = model && !model.toLowerCase().startsWith('auto') ? model : 'Auto';
      return {
        prefix: acc?.label.replace(/\s*\(Аккаунт.*\)$/i, '') || 'Аккаунт',
        name: subModel,
        signed: Boolean(acc?.signedIn),
      };
    }
    const info = config?.providers[provider as ProviderId];
    if (!info?.configured) {
      return { prefix: 'НЕТ МОДЕЛИ', name: 'Подключите аккаунт или API', signed: false };
    }
    const list = modelsByProvider[provider] || info.models || [];
    const found = list.find((m) => m.id === model);
    return {
      prefix: info.name,
      name: found?.name || model || info.defaultModel,
      signed: true,
    };
  }, [provider, model, webAccounts, config, modelsByProvider]);

  const q = query.trim().toLowerCase();
  const hasAnythingReady = signedInAccounts.length > 0 || configuredProviders.length > 0;

  return (
    <div className="picker-wrap" ref={wrapRef}>
      <button
        type="button"
        className={`picker-trigger ${open ? 'open' : ''}`}
        onClick={() => setOpen((v) => !v)}
        title="Выбрать доступную модель из ваших аккаунтов или API"
      >
        <span className={`status-dot ${currentTriggerLabel.signed ? 'green' : ''}`} style={{ width: 6, height: 6 }} />
        <span className="picker-trigger-tag">{currentTriggerLabel.prefix}</span>
        <span className="picker-trigger-sep">·</span>
        <span className="picker-trigger-name">{currentTriggerLabel.name}</span>
        <ChevronDown size={13} style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
      </button>

      {open && (
        <div className={`picker-popover ${placement === 'down' ? 'place-down' : 'place-up'}`}>
          <div className="picker-search">
            <Search size={13} />
            <input
              autoFocus
              placeholder="Найти доступную модель..."
              value={query}
              onChange={(e) => setQuery(e.target.value)}
            />
          </div>

          <div className="picker-tabs">
            <button type="button" className={activeTab === 'all' ? 'active' : ''} onClick={() => setActiveTab('all')}>
              Все доступные
            </button>
            {isDesktop && (
              <button
                type="button"
                className={activeTab === 'accounts' ? 'active' : ''}
                onClick={() => setActiveTab('accounts')}
              >
                Аккаунты ({signedInAccounts.length})
              </button>
            )}
            <button type="button" className={activeTab === 'api' ? 'active' : ''} onClick={() => setActiveTab('api')}>
              API ({configuredProviders.length})
            </button>
          </div>

          <div className="picker-list">
            {!hasAnythingReady && (
              <div className="picker-empty-callout">
                <div style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--text-primary)' }}>
                  Нет подключённых моделей
                </div>
                <div style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                  Войдите в свой аккаунт Google / ChatGPT / Claude или добавьте API-ключ — здесь появятся только ваши доступные модели.
                </div>
                <div style={{ display: 'flex', gap: 6, marginTop: 4 }}>
                  {isDesktop && (
                    <button
                      type="button"
                      className="btn-primary"
                      style={{ flex: 1, fontSize: 11.5, padding: '6px 8px' }}
                      onClick={() => {
                        setOpen(false);
                        onOpenSettings('accounts');
                      }}
                    >
                      Войти в аккаунт
                    </button>
                  )}
                  <button
                    type="button"
                    className="btn-ghost"
                    style={{ flex: 1, fontSize: 11.5, padding: '6px 8px' }}
                    onClick={() => {
                      setOpen(false);
                      onOpenSettings('keys');
                    }}
                  >
                    Добавить API
                  </button>
                </div>
              </div>
            )}

            {/* Auto mode ONLY when 2+ API providers are actually configured */}
            {configuredProviders.length >= 2 &&
              (activeTab === 'all' || activeTab === 'api') &&
              (!q || 'авто auto'.includes(q)) && (
                <button
                  type="button"
                  className={`picker-item ${provider === 'auto' ? 'selected' : ''}`}
                  onClick={() => {
                    onSelect('auto', '');
                    setOpen(false);
                  }}
                >
                  <div className="picker-item-left">
                    <Zap size={13} />
                    <div>
                      <div className="picker-item-title">Авто-выбор среди ваших API</div>
                      <div className="picker-item-sub">Умный переход при лимите 429 ({configuredProviders.length} активных)</div>
                    </div>
                  </div>
                  {provider === 'auto' && <Check size={13} />}
                </button>
              )}

            {/* Authenticated / Connected Subscription Accounts + Sub-models */}
            {isDesktop && (activeTab === 'all' || activeTab === 'accounts') && visibleAccounts.length > 0 && (
              <>
                <div className="picker-group-head">
                  <span>Аккаунты (подписки)</span>
                  <button
                    type="button"
                    className="picker-link-btn"
                    onClick={() => {
                      setOpen(false);
                      onOpenSettings('accounts');
                    }}
                  >
                    <Plus size={11} />
                    Управление
                  </button>
                </div>

                {visibleAccounts.map((acc) => {
                  const selVal: SelectableProvider = `account:${acc.id}`;
                  const subModels =
                    acc.availableModels && acc.availableModels.length > 0
                      ? acc.availableModels
                      : ACCOUNT_MODEL_PRESETS[acc.service] || ['Auto (текущая)'];

                  const filteredModels = subModels.filter(
                    (m) =>
                      !q ||
                      m.toLowerCase().includes(q) ||
                      acc.label.toLowerCase().includes(q) ||
                      acc.service.includes(q)
                  );
                  if (q && filteredModels.length === 0) return null;

                  return (
                    <div key={acc.id} className="picker-account-block">
                      <div className="picker-account-head">
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                          <Globe size={12} color={acc.signedIn ? 'var(--green)' : 'var(--text-muted)'} />
                          <strong>{acc.label}</strong>
                        </span>
                        <span className={`mini-chip ${acc.signedIn ? 'green' : ''}`}>
                          {acc.signedIn ? 'В сети' : 'Нужен вход'}
                        </span>
                      </div>

                      {filteredModels.map((subModel) => {
                        const normalized = subModel.toLowerCase().startsWith('auto') ? '' : subModel;
                        const isSel = provider === selVal && (model || '') === normalized;
                        return (
                          <button
                            key={`${acc.id}:${subModel}`}
                            type="button"
                            className={`picker-item sub ${isSel ? 'selected' : ''}`}
                            onClick={() => {
                              onSelect(selVal, normalized);
                              setOpen(false);
                            }}
                          >
                            <div className="picker-item-left">
                              <Sparkles size={12} color={isSel ? 'var(--text-primary)' : 'var(--text-muted)'} />
                              <div className="picker-item-title">{subModel}</div>
                            </div>
                            {isSel && <Check size={13} />}
                          </button>
                        );
                      })}
                    </div>
                  );
                })}
              </>
            )}

            {/* ONLY Configured API Providers */}
            {(activeTab === 'all' || activeTab === 'api') &&
              configuredProviders.map((pid) => {
                const info = config?.providers[pid];
                if (!info) return null;
                const rawList = modelsByProvider[pid] || info.models || [];
                const filtered = rawList.filter(
                  (m) =>
                    !q ||
                    m.id.toLowerCase().includes(q) ||
                    m.name.toLowerCase().includes(q) ||
                    info.name.toLowerCase().includes(q)
                );
                if (q && filtered.length === 0) return null;

                return (
                  <div key={pid}>
                    <div className="picker-group-head">
                      <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                        <span className="status-dot green" style={{ width: 6, height: 6 }} />
                        {info.name}
                        {info.keyCount > 1 ? ` (${info.keyCount} кл.)` : ''}
                      </span>
                      <button
                        type="button"
                        className="picker-link-btn"
                        disabled={loadingModels}
                        onClick={(e) => {
                          e.stopPropagation();
                          onRefreshProvider(pid);
                        }}
                      >
                        <RefreshCw size={10} />
                        Обновить
                      </button>
                    </div>
                    {filtered.slice(0, 14).map((m) => {
                      const isSel = provider === pid && model === m.id;
                      const ctx = fmtCtx(m.contextLength);
                      return (
                        <button
                          key={`${pid}:${m.id}`}
                          type="button"
                          className={`picker-item ${isSel ? 'selected' : ''}`}
                          onClick={() => {
                            onSelect(pid, m.id);
                            setOpen(false);
                          }}
                        >
                          <div className="picker-item-left">
                            <Sparkles size={12} color={isSel ? 'var(--text-primary)' : 'var(--text-muted)'} />
                            <div style={{ minWidth: 0 }}>
                              <div className="picker-item-title">{m.name}</div>
                              <div className="picker-item-sub">{m.id}</div>
                            </div>
                          </div>
                          <div className="picker-item-right">
                            {m.supportsVision && <span className="mini-chip">Vision</span>}
                            {ctx && <span className="mini-chip">{ctx}</span>}
                            {isSel && <Check size={13} />}
                          </div>
                        </button>
                      );
                    })}
                  </div>
                );
              })}
          </div>

          <div className="picker-custom-row">
            {provider !== 'auto' ? (
              <>
                <input
                  placeholder={
                    provider.startsWith('account:')
                      ? 'Ввести название модели в аккаунте (напр. Harbon 4)...'
                      : 'Или ввести ID модели вручную...'
                  }
                  value={customModelInput}
                  onChange={(e) => setCustomModelInput(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' && customModelInput.trim()) {
                      onSelect(provider, customModelInput.trim());
                      setCustomModelInput('');
                      setOpen(false);
                    }
                  }}
                  style={{ flex: 1, padding: '4px 8px', fontSize: 11.5 }}
                />
                <button
                  type="button"
                  className="btn-ghost"
                  style={{ padding: '4px 8px', fontSize: 11 }}
                  disabled={!customModelInput.trim()}
                  onClick={() => {
                    if (!customModelInput.trim()) return;
                    onSelect(provider, customModelInput.trim());
                    setCustomModelInput('');
                    setOpen(false);
                  }}
                >
                  Выбрать
                </button>
              </>
            ) : (
              <button
                type="button"
                className="btn-ghost"
                style={{ width: '100%', padding: '5px 8px', fontSize: 11.5 }}
                onClick={() => {
                  setOpen(false);
                  onOpenSettings(isDesktop ? 'accounts' : 'keys');
                }}
              >
                <Plus size={12} />
                Подключить новый аккаунт или API
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  );
};
