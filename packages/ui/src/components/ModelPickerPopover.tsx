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
import type {
  AIModelInfo,
  GatewayConfigPayload,
  ProviderId,
  SelectableProvider,
  WebAccountProfile,
} from '@aether/ai-core';

interface ModelPickerPopoverProps {
  isDesktop: boolean;
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  modelsByProvider: Record<string, AIModelInfo[]>;
  provider: SelectableProvider;
  model: string;
  loadingModels: boolean;
  onSelect: (provider: SelectableProvider, model: string) => void;
  onRefreshProvider: (provider: ProviderId) => void;
  onOpenAccountsSettings: () => void;
}

function fmtCtx(ctx?: number | null): string {
  if (!ctx) return '';
  if (ctx >= 1_000_000) return `${(ctx / 1_000_000).toFixed(ctx % 1_000_000 === 0 ? 0 : 1)}M`;
  if (ctx >= 1_000) return `${Math.round(ctx / 1_000)}K`;
  return String(ctx);
}

export const ModelPickerPopover: React.FC<ModelPickerPopoverProps> = ({
  isDesktop,
  config,
  webAccounts,
  modelsByProvider,
  provider,
  model,
  loadingModels,
  onSelect,
  onRefreshProvider,
  onOpenAccountsSettings,
}) => {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');
  const [activeTab, setActiveTab] = useState<'all' | 'accounts' | 'api'>('all');
  const [customId, setCustomId] = useState('');
  const [customTargetProvider, setCustomTargetProvider] = useState<ProviderId>('openrouter');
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

  const currentTriggerLabel = useMemo(() => {
    if (provider === 'auto') return { badge: 'AUTO', name: 'Авто-выбор модели', accent: true };
    if (provider.startsWith('account:')) {
      const id = provider.slice('account:'.length);
      const acc = webAccounts.find((a) => a.id === id);
      return { badge: 'АККАУНТ', name: acc?.label || 'Аккаунт', accent: true };
    }
    const pName = config?.providers[provider as ProviderId]?.name || provider;
    const list = modelsByProvider[provider] || config?.providers[provider as ProviderId]?.models || [];
    const found = list.find((m) => m.id === model);
    return { badge: pName, name: found?.name || model || pName, accent: false };
  }, [provider, model, webAccounts, config, modelsByProvider]);

  const providerOrder: ProviderId[] = config?.providerOrder ?? [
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

  const q = query.trim().toLowerCase();

  return (
    <div className="picker-wrap" ref={wrapRef}>
      <button
        type="button"
        className={`picker-trigger ${open ? 'open' : ''}`}
        onClick={() => setOpen((v) => !v)}
        title="Выбрать аккаунт или модель (переключается в любой момент чата)"
      >
        <span className={`picker-trigger-tag ${currentTriggerLabel.accent ? 'accent' : ''}`}>
          {currentTriggerLabel.badge}
        </span>
        <span className="picker-trigger-name">{currentTriggerLabel.name}</span>
        <ChevronDown size={13} style={{ color: 'var(--text-muted)', flexShrink: 0 }} />
      </button>

      {open && (
        <div className="picker-popover">
          <div className="picker-search">
            <Search size={13} />
            <input
              autoFocus
              placeholder="Найти модель, провайдера или аккаунт..."
              value={query}
              onChange={(e) => setQuery(e.target.value)}
            />
          </div>

          <div className="picker-tabs">
            <button type="button" className={activeTab === 'all' ? 'active' : ''} onClick={() => setActiveTab('all')}>
              Все
            </button>
            {isDesktop && (
              <button type="button" className={activeTab === 'accounts' ? 'active' : ''} onClick={() => setActiveTab('accounts')}>
                Аккаунты ({webAccounts.length})
              </button>
            )}
            <button type="button" className={activeTab === 'api' ? 'active' : ''} onClick={() => setActiveTab('api')}>
              API-модели
            </button>
          </div>

          <div className="picker-list">
            {(activeTab === 'all' || activeTab === 'api') && (!q || 'авто auto'.includes(q)) && (
              <button
                type="button"
                className={`picker-item ${provider === 'auto' ? 'selected' : ''}`}
                onClick={() => {
                  onSelect('auto', '');
                  setOpen(false);
                }}
              >
                <div className="picker-item-left">
                  <Zap size={14} color="var(--amber)" />
                  <div>
                    <div className="picker-item-title">Авто (лучший доступный API)</div>
                    <div className="picker-item-sub">Автоматически обходит лимиты 429 и выбирает Vision для фото</div>
                  </div>
                </div>
                {provider === 'auto' && <Check size={14} color="var(--accent)" />}
              </button>
            )}

            {isDesktop && (activeTab === 'all' || activeTab === 'accounts') && (
              <>
                <div className="picker-group-head">
                  <span>Аккаунты (подписки)</span>
                  <button
                    type="button"
                    className="picker-link-btn"
                    onClick={() => {
                      setOpen(false);
                      onOpenAccountsSettings();
                    }}
                  >
                    <Plus size={11} />
                    Добавить
                  </button>
                </div>

                {webAccounts
                  .filter((a) => !q || a.label.toLowerCase().includes(q) || a.service.includes(q))
                  .map((acc) => {
                    const selVal: SelectableProvider = `account:${acc.id}`;
                    const isSel = provider === selVal;
                    return (
                      <button
                        key={acc.id}
                        type="button"
                        className={`picker-item ${isSel ? 'selected' : ''}`}
                        onClick={() => {
                          onSelect(selVal, '');
                          setOpen(false);
                        }}
                      >
                        <div className="picker-item-left">
                          <Globe size={14} color={acc.signedIn ? 'var(--green)' : 'var(--text-muted)'} />
                          <div>
                            <div className="picker-item-title">{acc.label}</div>
                            <div className="picker-item-sub">
                              {acc.signedIn ? 'Подключён • работает в обычном чате' : 'Требуется вход в Настройках'}
                            </div>
                          </div>
                        </div>
                        <div className="picker-item-right">
                          <span className={`mini-chip ${acc.signedIn ? 'green' : ''}`}>
                            {acc.signedIn ? 'В сети' : 'Войти'}
                          </span>
                          {isSel && <Check size={14} color="var(--accent)" />}
                        </div>
                      </button>
                    );
                  })}
              </>
            )}

            {(activeTab === 'all' || activeTab === 'api') &&
              providerOrder.map((pid) => {
                const info = config?.providers[pid];
                const rawList = modelsByProvider[pid] || info?.models || [];
                const filtered = rawList.filter(
                  (m) =>
                    !q ||
                    m.id.toLowerCase().includes(q) ||
                    m.name.toLowerCase().includes(q) ||
                    (info?.name || pid).toLowerCase().includes(q)
                );
                if (q && filtered.length === 0) return null;

                return (
                  <div key={pid}>
                    <div className="picker-group-head">
                      <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                        <span className={`status-dot ${info?.configured ? 'green' : ''}`} style={{ width: 6, height: 6 }} />
                        {info?.name || pid}
                        {info && info.keyCount > 1 ? ` (${info.keyCount} кл.)` : ''}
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
                    {filtered.slice(0, 12).map((m) => {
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
                            <Sparkles size={13} color={isSel ? 'var(--accent)' : 'var(--text-muted)'} />
                            <div style={{ minWidth: 0 }}>
                              <div className="picker-item-title">{m.name}</div>
                              <div className="picker-item-sub">{m.id}</div>
                            </div>
                          </div>
                          <div className="picker-item-right">
                            {m.supportsVision && <span className="mini-chip">Vision</span>}
                            {ctx && <span className="mini-chip">{ctx}</span>}
                            {isSel && <Check size={14} color="var(--accent)" />}
                          </div>
                        </button>
                      );
                    })}
                  </div>
                );
              })}
          </div>

          <div className="picker-custom-row">
            <select
              value={customTargetProvider}
              onChange={(e) => setCustomTargetProvider(e.target.value as ProviderId)}
              style={{ width: 112, padding: '4px 6px', fontSize: 11 }}
            >
              {providerOrder.map((pid) => (
                <option key={pid} value={pid}>
                  {config?.providers[pid]?.name || pid}
                </option>
              ))}
            </select>
            <input
              placeholder="Или свой ID модели..."
              value={customId}
              onChange={(e) => setCustomId(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter' && customId.trim()) {
                  onSelect(customTargetProvider, customId.trim());
                  setCustomId('');
                  setOpen(false);
                }
              }}
              style={{ flex: 1, padding: '4px 8px', fontSize: 11.5 }}
            />
            <button
              type="button"
              className="btn-ghost"
              style={{ padding: '4px 8px', fontSize: 11 }}
              disabled={!customId.trim()}
              onClick={() => {
                if (!customId.trim()) return;
                onSelect(customTargetProvider, customId.trim());
                setCustomId('');
                setOpen(false);
              }}
            >
              ОК
            </button>
          </div>
        </div>
      )}
    </div>
  );
};
