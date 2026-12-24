import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Eye,
  Mic,
  MicOff,
  Play,
  Settings,
  Sparkles,
  Square,
  Volume2,
  VolumeX,
  X,
  Zap,
} from 'lucide-react';
import {
  formatUsd,
  getModelPricing,
  type GatewayConfigPayload,
  type ProviderId,
} from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';
import type { SkydiveEventPayload } from '../desktopTypes.js';

interface SkydiveModalProps {
  open: boolean;
  bridge: AetherBridge;
  config: GatewayConfigPayload | null;
  onClose: () => void;
  onOpenSettings: (tab: 'keys') => void;
}

interface SkydiveCandidate {
  key: string;
  provider: ProviderId;
  model: string;
  label: string;
  providerName: string;
  speedTag: string;
  priceBadge: string;
  isFree: boolean;
  sortScore: number;
}

interface StepLogItem {
  id: string;
  step: number;
  thought: string;
  actions: string;
  durationMs: number;
  costUsd: number;
}

interface SpeechRecognitionLike {
  lang: string;
  interimResults: boolean;
  continuous: boolean;
  onresult: ((ev: { results: ArrayLike<{ 0?: { transcript?: string } }> }) => void) | null;
  onerror: (() => void) | null;
  onend: (() => void) | null;
  start(): void;
  stop(): void;
}

const QUICK_GOALS = [
  { label: 'Открой Калькулятор и посчитай', goal: 'Открой Калькулятор Windows и посчитай 1337 * 42' },
  { label: 'Покажи где настройки (Guide)', goal: 'Покажи на экране главные элементы и кнопки управления в текущем окне', mode: 'guide' as const },
  { label: 'Открой Блокнот и запиши план', goal: 'Открой Блокнот (notepad) и напиши краткий чеклист на сегодня' },
];

export const SkydiveModal: React.FC<SkydiveModalProps> = ({
  open,
  bridge,
  config,
  onClose,
  onOpenSettings,
}) => {
  const [goal, setGoal] = useState('');
  const [mode, setMode] = useState<'act' | 'guide'>('act');
  const [selectedKey, setSelectedKey] = useState('');
  const [maxSteps, setMaxSteps] = useState(10);
  const [minimizeOnAct, setMinimizeOnAct] = useState(true);
  const [ttsEnabled, setTtsEnabled] = useState(true);
  const [listening, setListening] = useState(false);

  const [running, setRunning] = useState(false);
  const [statusMsg, setStatusMsg] = useState('Готов к запуску');
  const [totalCostUsd, setTotalCostUsd] = useState(0);
  const [logs, setLogs] = useState<StepLogItem[]>([]);
  const recognitionRef = useRef<SpeechRecognitionLike | null>(null);

  // Build list of ONLY configured Vision-capable models, sorted by fastest & cheapest FIRST
  const candidates = useMemo<SkydiveCandidate[]>(() => {
    if (!config) return [];
    const out: SkydiveCandidate[] = [];
    for (const pid of config.providerOrder) {
      const info = config.providers[pid];
      if (!info?.configured) continue;
      const visionModels = (info.models || []).filter((m) => m.supportsVision);
      const list = visionModels.length > 0 ? visionModels : info.models.slice(0, 1);
      for (const m of list) {
        const pricing = getModelPricing(pid, m.id);
        const low = `${m.id} ${m.name}`.toLowerCase();
        const isUltraFast =
          pid === 'groq' ||
          low.includes('flash-lite') ||
          low.includes('flash') ||
          low.includes('mini') ||
          low.includes('haiku') ||
          low.includes('scout') ||
          low.includes('small');
        const speedTag = pid === 'groq' ? '⚡ Ультра' : isUltraFast ? '⚡ Быстрая' : 'Точная';
        const priceScore = pricing.isFree ? 0 : pricing.inputPer1M;
        const speedBonus = pid === 'groq' ? -0.5 : isUltraFast ? -0.2 : 0.4;
        out.push({
          key: `${pid}::${m.id}`,
          provider: pid,
          model: m.id,
          label: m.name,
          providerName: info.name,
          speedTag,
          priceBadge: pricing.badge,
          isFree: pricing.isFree,
          sortScore: priceScore + speedBonus,
        });
      }
    }
    return out.sort((a, b) => a.sortScore - b.sortScore);
  }, [config]);

  useEffect(() => {
    if (!selectedKey && candidates.length > 0) {
      setSelectedKey(candidates[0].key);
    }
  }, [candidates, selectedKey]);

  useEffect(() => {
    const unsub = bridge.onSkydiveEvent((ev: SkydiveEventPayload) => {
      if (typeof ev.running === 'boolean') setRunning(ev.running);
      if (typeof ev.totalCostUsd === 'number') setTotalCostUsd(ev.totalCostUsd);

      if (ev.type === 'status' && ev.message) {
        setStatusMsg(ev.message);
      } else if (ev.type === 'step') {
        setStatusMsg(`Шаг ${ev.step}/${ev.maxSteps}: ${ev.thought || ''}`);
        setLogs((prev) => [
          {
            id: `${Date.now()}_${ev.step}`,
            step: ev.step || prev.length + 1,
            thought: ev.thought || '',
            actions: ev.actionsSummary || '',
            durationMs: ev.durationMs || 0,
            costUsd: ev.costUsd || 0,
          },
          ...prev,
        ]);
      } else if (ev.type === 'speak' && ev.speakText && ttsEnabled && 'speechSynthesis' in window) {
        try {
          window.speechSynthesis.cancel();
          const u = new SpeechSynthesisUtterance(ev.speakText);
          u.lang = 'ru-RU';
          window.speechSynthesis.speak(u);
        } catch {
          // ignore
        }
      } else if (ev.type === 'done') {
        setStatusMsg(`Готово: ${ev.message || 'Задача выполнена'}`);
      } else if (ev.type === 'error') {
        setStatusMsg(`Ошибка: ${ev.message || 'Неизвестная ошибка'}`);
      }
    });
    return unsub;
  }, [bridge, ttsEnabled]);

  useEffect(() => {
    return () => {
      try {
        recognitionRef.current?.stop();
      } catch {
        // ignore
      }
    };
  }, []);

  if (!open) return null;

  const activeCandidate = candidates.find((c) => c.key === selectedKey) || candidates[0] || null;

  const toggleVoice = () => {
    if (listening) {
      recognitionRef.current?.stop();
      setListening(false);
      return;
    }
    const w = window as unknown as {
      SpeechRecognition?: new () => SpeechRecognitionLike;
      webkitSpeechRecognition?: new () => SpeechRecognitionLike;
    };
    const Ctor = w.SpeechRecognition || w.webkitSpeechRecognition;
    if (!Ctor) return;
    const rec = new Ctor();
    rec.lang = 'ru-RU';
    rec.interimResults = false;
    rec.continuous = false;
    rec.onresult = (ev) => {
      const text = ev.results[0]?.[0]?.transcript?.trim();
      if (text) setGoal(text);
    };
    rec.onerror = () => setListening(false);
    rec.onend = () => setListening(false);
    recognitionRef.current = rec;
    setListening(true);
    try {
      rec.start();
    } catch {
      setListening(false);
    }
  };

  const handleStart = async () => {
    const trimmed = goal.trim();
    if (!trimmed || !activeCandidate) return;
    setLogs([]);
    setTotalCostUsd(0);
    setRunning(true);
    setStatusMsg('Запуск Skydive...');
    const res = await bridge.skydiveStart({
      goal: trimmed,
      mode,
      provider: activeCandidate.provider,
      model: activeCandidate.model,
      maxSteps: mode === 'guide' ? 1 : maxSteps,
      minimizeMainWindow: minimizeOnAct,
    });
    if (!res.ok) {
      setRunning(false);
      setStatusMsg(res.message);
    }
  };

  const handleStop = async () => {
    await bridge.skydiveStop();
    setRunning(false);
    setStatusMsg('Остановлено');
  };

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-panel modal-panel-wide" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
              <Zap size={16} />
              <h2>Aether Skydive — Управление экраном</h2>
              <span className={`mini-chip ${running ? 'green' : ''}`}>
                {running ? 'В работе' : 'Готов'}
              </span>
            </div>
            <p className="muted-sm">
              Быстрый Computer-Use агент поверх Windows: видит экран, кликает, печатает или подсвечивает элементы.
              Экстренная остановка: <code>Ctrl+Shift+X</code> или отведите мышь в левый верхний угол <code>(0,0)</code>.
            </p>
          </div>
          <button type="button" className="icon-btn" onClick={onClose}>
            <X size={16} />
          </button>
        </div>

        <div className="modal-body" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
          {candidates.length === 0 ? (
            <div className="card-box">
              <strong>Нужен хотя бы один Vision API-ключ</strong>
              <p className="muted-sm">
                Для высокой скорости и низкой цены рекомендуем бесплатный <b>Groq (Llama 4 Scout Vision)</b>,{' '}
                <b>OpenRouter Free</b> или дешёвый <b>Gemini 2.5 Flash / Flash-Lite (~$0.08–$0.15)</b>.
              </p>
              <div>
                <button
                  type="button"
                  className="btn-primary btn-sm"
                  onClick={() => {
                    onClose();
                    onOpenSettings('keys');
                  }}
                >
                  <Settings size={13} /> Подключить API-ключ
                </button>
              </div>
            </div>
          ) : (
            <>
              {/* Mode + Fast/Cheap Vision Model Selector */}
              <div className="skydive-controls-grid">
                <div className="card-box">
                  <div className="card-box-head">
                    <strong>Режим Skydive</strong>
                  </div>
                  <div className="mode-segment" style={{ width: '100%' }}>
                    <button
                      type="button"
                      style={{ flex: 1, justifyContent: 'center' }}
                      className={mode === 'act' ? 'active' : ''}
                      onClick={() => setMode('act')}
                      disabled={running}
                    >
                      <Zap size={12} /> Действовать (Act)
                    </button>
                    <button
                      type="button"
                      style={{ flex: 1, justifyContent: 'center' }}
                      className={mode === 'guide' ? 'active' : ''}
                      onClick={() => setMode('guide')}
                      disabled={running}
                    >
                      <Eye size={12} /> Показать (Guide)
                    </button>
                  </div>
                  <span className="muted-sm">
                    {mode === 'act'
                      ? 'Сам двигает AI-курсор, кликает, вводит текст и выполняет задачу.'
                      : 'Не кликает сам — рисует яркие рамки и подсказки поверх экрана.'}
                  </span>
                </div>

                <div className="card-box">
                  <div className="card-box-head">
                    <strong>Быстрая / дешёвая Vision-модель</strong>
                    {activeCandidate && (
                      <span className={`mini-chip mono ${activeCandidate.isFree ? 'green' : ''}`}>
                        {activeCandidate.speedTag} · {activeCandidate.priceBadge}
                      </span>
                    )}
                  </div>
                  <select
                    value={activeCandidate?.key || ''}
                    onChange={(e) => setSelectedKey(e.target.value)}
                    disabled={running}
                    style={{ width: '100%', padding: '7px 9px', fontSize: 12.5 }}
                  >
                    {candidates.map((c) => (
                      <option key={c.key} value={c.key}>
                        {c.speedTag} · {c.priceBadge} — {c.providerName}: {c.label}
                      </option>
                    ))}
                  </select>
                  <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
                    <label style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 11.5, color: 'var(--text-secondary)' }}>
                      <input
                        type="checkbox"
                        checked={minimizeOnAct}
                        onChange={(e) => setMinimizeOnAct(e.target.checked)}
                      />
                      Сворачивать Aether при старте
                    </label>
                    <div style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 11.5 }}>
                      <span className="muted-sm" style={{ margin: 0 }}>Шагов:</span>
                      <input
                        type="number"
                        min={1}
                        max={25}
                        value={maxSteps}
                        onChange={(e) => setMaxSteps(Math.max(1, Math.min(25, Number(e.target.value) || 10)))}
                        style={{ width: 52, padding: '2px 6px', fontSize: 11.5 }}
                      />
                    </div>
                  </div>
                </div>
              </div>

              {/* Goal input + Voice + Start/Stop */}
              <div className="card-box">
                <div className="card-box-head">
                  <strong>Что сделать на компьютере?</strong>
                  <div style={{ display: 'flex', gap: 6 }}>
                    <button
                      type="button"
                      className={`btn-ghost btn-xs ${ttsEnabled ? '' : 'muted'}`}
                      onClick={() => setTtsEnabled((v) => !v)}
                      title="Голосовая озвучка действий Skydive"
                    >
                      {ttsEnabled ? <Volume2 size={12} /> : <VolumeX size={12} />}
                      <span>{ttsEnabled ? 'Озвучка вкл' : 'Без звука'}</span>
                    </button>
                    <button
                      type="button"
                      className={`btn-ghost btn-xs ${listening ? 'recording' : ''}`}
                      onClick={toggleVoice}
                      disabled={running}
                    >
                      {listening ? <MicOff size={12} /> : <Mic size={12} />}
                      <span>{listening ? 'Слушаю...' : 'Сказать голосом'}</span>
                    </button>
                  </div>
                </div>

                <textarea
                  rows={2}
                  value={goal}
                  onChange={(e) => setGoal(e.target.value)}
                  disabled={running}
                  placeholder="Например: Открой браузер, найди курс доллара и запиши его в Блокнот..."
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) {
                      e.preventDefault();
                      void handleStart();
                    }
                  }}
                />

                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap', gap: 8 }}>
                  <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                    {QUICK_GOALS.map((q) => (
                      <button
                        key={q.label}
                        type="button"
                        className="ext-skill-chip"
                        disabled={running}
                        onClick={() => {
                          setGoal(q.goal);
                          if (q.mode) setMode(q.mode);
                        }}
                      >
                        <Sparkles size={10} /> {q.label}
                      </button>
                    ))}
                  </div>

                  {running ? (
                    <button
                      type="button"
                      className="btn-primary btn-sm"
                      style={{ background: 'rgba(239,68,68,0.2)', color: 'var(--red)', border: '1px solid var(--red)' }}
                      onClick={() => void handleStop()}
                    >
                      <Square size={12} fill="currentColor" /> STOP (Ctrl+Shift+X)
                    </button>
                  ) : (
                    <button
                      type="button"
                      className="btn-primary btn-sm"
                      disabled={!goal.trim() || !activeCandidate}
                      onClick={() => void handleStart()}
                    >
                      <Play size={12} fill="currentColor" /> Запустить Skydive
                    </button>
                  )}
                </div>
              </div>

              {/* Live Status & Step Timeline */}
              <div className="card-box">
                <div className="card-box-head">
                  <span>{statusMsg}</span>
                  <span className="mini-chip mono">
                    Расход сессии: {formatUsd(totalCostUsd)}
                  </span>
                </div>
                {logs.length > 0 && (
                  <div className="skydive-log-list">
                    {logs.map((item) => (
                      <div key={item.id} className="skydive-log-row">
                        <div className="skydive-log-top">
                          <strong>Шаг {item.step}</strong>
                          <span className="mono muted-sm" style={{ margin: 0 }}>
                            {(item.durationMs / 1000).toFixed(2)}s · {formatUsd(item.costUsd)}
                          </span>
                        </div>
                        <div style={{ fontSize: 12.5 }}>{item.thought}</div>
                        <div className="mono muted-sm" style={{ margin: 0 }}>{item.actions}</div>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </>
          )}
        </div>
      </div>
    </div>
  );
};
