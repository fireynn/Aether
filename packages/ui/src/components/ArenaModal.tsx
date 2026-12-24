import React, { useMemo, useState } from 'react';
import { Check, Copy, Layers, Play, Sparkles, X } from 'lucide-react';
import type {
  GatewayConfigPayload,
  SelectableProvider,
  WebAccountProfile,
} from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';
import type { ArenaCompareResult, ArenaTarget } from '../desktopTypes.js';

interface ArenaModalProps {
  open: boolean;
  bridge: AetherBridge;
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  onClose: () => void;
  onAdoptWinner: (provider: SelectableProvider, model: string, prompt: string, answer: string) => void;
}

export const ArenaModal: React.FC<ArenaModalProps> = ({
  open,
  bridge,
  config,
  webAccounts,
  onClose,
  onAdoptWinner,
}) => {
  const [prompt, setPrompt] = useState('');
  const [selectedKeys, setSelectedKeys] = useState<string[]>([]);
  const [running, setRunning] = useState(false);
  const [results, setResults] = useState<ArenaCompareResult[]>([]);
  const [copiedIdx, setCopiedIdx] = useState<number | null>(null);

  const candidates = useMemo<Array<ArenaTarget & { key: string }>>(() => {
    const list: Array<ArenaTarget & { key: string }> = [];
    if (bridge.isDesktop) {
      for (const acc of webAccounts.filter((a) => a.signedIn)) {
        list.push({
          key: `account:${acc.id}::`,
          provider: `account:${acc.id}`,
          model: '',
          label: acc.label.replace(/\s*\(Аккаунт.*\)$/i, ''),
        });
      }
    }
    if (config) {
      for (const pid of config.providerOrder) {
        const info = config.providers[pid];
        if (!info?.configured) continue;
        for (const m of info.models.slice(0, 3)) {
          list.push({
            key: `${pid}::${m.id}`,
            provider: pid,
            model: m.id,
            label: `${info.name} · ${m.name}`,
          });
        }
      }
    }
    return list;
  }, [bridge.isDesktop, webAccounts, config]);

  if (!open) return null;

  const toggleKey = (key: string) => {
    setSelectedKeys((prev) => {
      if (prev.includes(key)) return prev.filter((k) => k !== key);
      if (prev.length >= 3) return [...prev.slice(1), key];
      return [...prev, key];
    });
  };

  const runArena = async () => {
    const clean = prompt.trim();
    if (!clean || running) return;
    const targets = candidates
      .filter((c) => selectedKeys.includes(c.key))
      .map(({ provider, model, label }) => ({ provider, model, label }));
    if (targets.length < 2) return;

    setRunning(true);
    setResults([]);
    try {
      const res = await bridge.runArenaCompare(clean, targets);
      setResults(res);
    } finally {
      setRunning(false);
    }
  };

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card catalog-modal" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <Layers size={15} />
            <strong>Arena Mode — Сравнение моделей</strong>
            <span className="mini-chip">2–3 модели рядом</span>
          </div>
          <button type="button" className="btn-icon" onClick={onClose}>
            <X size={15} />
          </button>
        </div>

        <div className="modal-body" style={{ gap: 12 }}>
          <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
            Выберите 2 или 3 доступные модели — один запрос отправится одновременно во все выбранные, и вы сравните ответы бок о бок.
          </div>

          {candidates.length < 2 ? (
            <div className="settings-empty-box">
              Для Arena Mode нужно минимум 2 доступные модели (подключите 2 аккаунта или API-провайдера в Настройках).
            </div>
          ) : (
            <>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                {candidates.map((c) => {
                  const active = selectedKeys.includes(c.key);
                  return (
                    <button
                      key={c.key}
                      type="button"
                      className={`catalog-filter-pill ${active ? 'active' : ''}`}
                      onClick={() => toggleKey(c.key)}
                    >
                      {active && <Check size={11} />}
                      <span>{c.label}</span>
                    </button>
                  );
                })}
              </div>

              <div style={{ display: 'flex', gap: 8 }}>
                <input
                  placeholder="Введите промпт для одновременного сравнения..."
                  value={prompt}
                  onChange={(e) => setPrompt(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') void runArena();
                  }}
                  style={{ flex: 1, padding: '8px 11px', fontSize: 13 }}
                />
                <button
                  type="button"
                  className="btn-primary"
                  disabled={running || selectedKeys.length < 2 || !prompt.trim()}
                  onClick={() => void runArena()}
                >
                  <Play size={12} />
                  {running ? 'Выполняю...' : `Запустить (${selectedKeys.length})`}
                </button>
              </div>

              {results.length > 0 && (
                <div
                  className="arena-columns"
                  style={{ gridTemplateColumns: `repeat(${results.length}, minmax(0, 1fr))` }}
                >
                  {results.map((r, idx) => (
                    <div key={`${r.provider}:${r.model}:${idx}`} className="arena-col">
                      <div className="arena-col-head">
                        <strong style={{ fontSize: 12, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                          {r.label}
                        </strong>
                        <span className="mini-chip mono">{(r.durationMs / 1000).toFixed(1)}s</span>
                      </div>
                      <div className="arena-col-body">
                        {r.error ? (
                          <span style={{ color: 'var(--red)' }}>Ошибка: {r.error}</span>
                        ) : (
                          r.content
                        )}
                      </div>
                      <div className="arena-col-foot">
                        <button
                          type="button"
                          className="btn-ghost"
                          style={{ padding: '4px 8px', fontSize: 11 }}
                          onClick={() => {
                            navigator.clipboard?.writeText(r.content || '').catch(() => {});
                            setCopiedIdx(idx);
                            setTimeout(() => setCopiedIdx(null), 1200);
                          }}
                        >
                          {copiedIdx === idx ? <Check size={11} /> : <Copy size={11} />}
                          Копировать
                        </button>
                        {!r.error && (
                          <button
                            type="button"
                            className="btn-primary"
                            style={{ padding: '4px 9px', fontSize: 11 }}
                            onClick={() => {
                              onAdoptWinner(r.provider, r.model, prompt.trim(), r.content);
                              onClose();
                            }}
                          >
                            <Sparkles size={11} />
                            В чат
                          </button>
                        )}
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </>
          )}
        </div>
      </div>
    </div>
  );
};
