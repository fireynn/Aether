import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Check,
  ChevronDown,
  ChevronRight,
  Plus,
  RefreshCw,
  Search,
} from 'lucide-react';
import { ProviderSprite } from './BrandSprites.js';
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

interface ModelPickerPopoverProps {
  isDesktop: boolean;
  placement?: 'up' | 'down';
  currency?: CurrencyCode;
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  modelsByProvider: Record<string, AIModelInfo[]>;
  provider: SelectableProvider;
  model: string;
  loadingModels: boolean;
  onSelect: (provider: SelectableProvider, model: string) => void;
  onRefreshProvider: (provider: ProviderId) => void;
  onRefreshAccount?: (accountId: string) => void;
  onOpenSettings: (tab: 'accounts' | 'keys') => void;
}

interface AccordionGroup {
  id: string;
  label: string;
  kind: 'account' | 'api';
  providerKey: SelectableProvider;
  apiId?: ProviderId;
  accountId?: string;
  signedIn: boolean;
  items: Array<{ id: string; name: string; priceBadge: string; isFree: boolean }>;
}

export const ModelPickerPopover: React.FC<ModelPickerPopoverProps> = ({
  isDesktop,
  placement = 'up',
  currency = 'RUB',
  config,
  webAccounts,
  modelsByProvider,
  provider,
  model,
  loadingModels,
  onSelect,
  onRefreshProvider,
  onRefreshAccount,
  onOpenSettings,
}) => {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');
  const [expandedGroups, setExpandedGroups] = useState<Record<string, boolean>>({});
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

  // Unified list of ALL connected sources (accounts + configured APIs) — zero separate tabs!
  const groups = useMemo<AccordionGroup[]>(() => {
    const out: AccordionGroup[] = [];

    // Account sessions are intentionally unavailable in the UI. API and Custom/Sub2API remain available.
    const accountList: WebAccountProfile[] = [];
    for (const acc of accountList) {
      const providerKey: SelectableProvider = `account:${acc.id}`;
      const subModels =
        acc.availableModels && acc.availableModels.length > 0
          ? acc.availableModels
          : ACCOUNT_MODEL_PRESETS[acc.service] || ['Auto (текущая)'];
      const pricing = getModelPricing(providerKey, '', currency);
      out.push({
        id: providerKey,
        label: acc.service === 'gemini' ? 'Google' : acc.label.replace(/\s*\(.*\)$/, ''),
        kind: 'account',
        providerKey,
        accountId: acc.id,
        signedIn: Boolean(acc.signedIn),
        items: subModels.map((sub) => {
          const low = sub.toLowerCase();
          return {
            id: low.startsWith('auto') || low.startsWith('авто') ? '' : sub,
            name: sub,
            priceBadge: pricing.badge,
            isFree: true,
          };
        }),
      });
    }

    if (config) {
      for (const pid of config.providerOrder) {
        const info = config.providers[pid];
        if (!info?.configured) continue;
        const models = modelsByProvider[pid] || info.models || [];
        out.push({
          id: pid,
          label: info.name,
          kind: 'api',
          providerKey: pid,
          apiId: pid,
          signedIn: true,
          items: models.map((m) => {
            const p = getModelPricing(pid, m.id, currency);
            return {
              id: m.id,
              name: m.name,
              priceBadge: p.badge,
              isFree: p.isFree,
            };
          }),
        });
      }
    }

    return out;
  }, [isDesktop, webAccounts, config, modelsByProvider, currency]);

  const currentTriggerLabel = useMemo(() => {
    if (provider === 'auto') {
      return { prefix: 'Auto', name: 'Доступные API' };
    }
    if (provider.startsWith('account:')) {
      const id = provider.slice('account:'.length);
      const acc = webAccounts.find((a) => a.id === id);
      const base = acc?.service === 'gemini' ? 'Google' : acc?.label.replace(/\s*\(.*\)$/, '') || 'Аккаунт';
      const lowM = (model || '').toLowerCase();
      const subModel = model && !lowM.startsWith('auto') && !lowM.startsWith('авто') ? model : 'Авто';
      return { prefix: base, name: subModel };
    }
    const info = config?.providers[provider as ProviderId];
    if (!info?.configured) {
      return { prefix: 'Модель', name: 'Подключить' };
    }
    const list = modelsByProvider[provider] || info.models || [];
    const found = list.find((m) => m.id === model);
    return {
      prefix: info.name,
      name: found?.name || model || info.defaultModel,
    };
  }, [provider, model, webAccounts, config, modelsByProvider]);

  const isGroupExpanded = (g: AccordionGroup, idx: number): boolean => {
    if (query.trim()) return true;
    if (expandedGroups[g.id] !== undefined) return expandedGroups[g.id];
    if (provider === g.providerKey) return true;
    return idx === 0;
  };

  const toggleGroup = (id: string, currentlyOpen: boolean) => {
    setExpandedGroups((prev) => ({ ...prev, [id]: !currentlyOpen }));
  };

  const q = query.trim().toLowerCase();

  return (
    <div className="picker-wrap" ref={wrapRef}>
      <button
        type="button"
        className={`picker-trigger compact ${open ? 'open' : ''}`}
        onClick={() => setOpen((v) => !v)}
        title="Выбрать модель (все подключённые аккаунты и API)"
      >
        <span className="picker-trigger-tag">{currentTriggerLabel.prefix}</span>
        <span className="picker-trigger-sep">·</span>
        <span className="picker-trigger-name">{currentTriggerLabel.name}</span>
        <ChevronDown size={12} />
      </button>

      {open && (
        <div className={`picker-popover ${placement === 'up' ? 'place-up' : 'place-down'}`}>
          <div className="picker-search">
            <Search size={13} />
            <input
              autoFocus
              placeholder="Найти модель..."
              value={query}
              onChange={(e) => setQuery(e.target.value)}
            />
          </div>

          <div className="picker-list">
            {groups.length === 0 ? (
              <div className="picker-empty-callout">
                <strong style={{ fontSize: 12 }}>Нет подключённых моделей</strong>
                <span style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                  Войдите в Google / ChatGPT или добавьте API-ключ.
                </span>
                <button
                  type="button"
                  className="btn-primary btn-sm"
                  onClick={() => {
                    setOpen(false);
                    onOpenSettings(isDesktop ? 'accounts' : 'keys');
                  }}
                >
                  <Plus size={12} /> Подключить
                </button>
              </div>
            ) : (
              groups.map((g, idx) => {
                const matchedItems = q
                  ? g.items.filter(
                      (it) =>
                        it.name.toLowerCase().includes(q) ||
                        it.id.toLowerCase().includes(q) ||
                        g.label.toLowerCase().includes(q)
                    )
                  : g.items;

                if (q && matchedItems.length === 0) return null;

                const expanded = isGroupExpanded(g, idx);
                return (
                  <div key={g.id} className="accordion-group">
                    <div className="accordion-header-row">
                      <button
                        type="button"
                        className="accordion-toggle-btn"
                        onClick={() => toggleGroup(g.id, expanded)}
                      >
                        {expanded ? <ChevronDown size={12} /> : <ChevronRight size={12} />}
                        <span style={{ display: 'inline-flex', color: g.signedIn ? '#fafafa' : 'var(--text-muted)' }}>
                          <ProviderSprite id={g.id} size={12} />
                        </span>
                        <span className="accordion-label">{g.label}</span>
                        <span className="accordion-count">{matchedItems.length}</span>
                      </button>

                      {g.kind === 'api' && g.apiId && (
                        <button
                          type="button"
                          className="picker-link-btn"
                          title="Обновить список моделей"
                          disabled={loadingModels}
                          onClick={(e) => {
                            e.stopPropagation();
                            onRefreshProvider(g.apiId!);
                          }}
                        >
                          <RefreshCw size={10} />
                        </button>
                      )}
                      {g.kind === 'account' && g.accountId && g.signedIn && onRefreshAccount && (
                        <button
                          type="button"
                          className="picker-link-btn"
                          title="Считать актуальные модели из аккаунта"
                          disabled={loadingModels}
                          onClick={(e) => {
                            e.stopPropagation();
                            onRefreshAccount(g.accountId!);
                          }}
                        >
                          <RefreshCw size={10} />
                        </button>
                      )}
                    </div>

                    {expanded && (
                      <div className="accordion-body">
                        {matchedItems.map((it) => {
                          const isSelected = provider === g.providerKey && (model || '') === it.id;
                          return (
                            <button
                              key={`${g.id}_${it.id || it.name}`}
                              type="button"
                              className={`picker-item sub ${isSelected ? 'selected' : ''}`}
                              onClick={() => {
                                onSelect(g.providerKey, it.id);
                                setOpen(false);
                              }}
                            >
                              <div className="picker-item-left">
                                <span className="picker-item-title">{it.name}</span>
                              </div>
                              <div className="picker-item-right">
                                <span className={`mini-chip mono ${it.isFree ? 'green' : ''}`}>
                                  {it.priceBadge}
                                </span>
                                {isSelected && <Check size={12} color="var(--green)" />}
                              </div>
                            </button>
                          );
                        })}
                      </div>
                    )}
                  </div>
                );
              })
            )}
          </div>

          <div className="picker-custom-row" style={{ justifyContent: 'space-between' }}>
            <button
              type="button"
              className="picker-link-btn"
              onClick={() => {
                setOpen(false);
                onOpenSettings('accounts');
              }}
            >
              <Plus size={11} /> Аккаунт
            </button>
            <button
              type="button"
              className="picker-link-btn"
              onClick={() => {
                setOpen(false);
                onOpenSettings('keys');
              }}
            >
              <Plus size={11} /> API-ключ
            </button>
          </div>
        </div>
      )}
    </div>
  );
};
