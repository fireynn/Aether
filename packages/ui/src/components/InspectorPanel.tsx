import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Bot,
  Check,
  FileCode,
  Globe,
  Play,
  Plus,
  RefreshCw,
  RotateCcw,
  Sparkles,
  Square,
  Terminal,
  Trash2,
  X,
} from 'lucide-react';
import type { AppPreferences, ToolCallRecord } from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';
import type { McpServerStatus } from '../desktopTypes.js';

interface TerminalEntry {
  id: string;
  command: string;
  running: boolean;
  exitCode?: number;
  output: string;
  durationMs?: number;
}

const TOOL_ITEMS: Array<{ id: string; label: string }> = [
  { id: 'read_file', label: 'read_file' },
  { id: 'list_files', label: 'list_files' },
  { id: 'search_files', label: 'search_files' },
  { id: 'edit_file', label: 'edit_file' },
  { id: 'write_file', label: 'write_file' },
  { id: 'delete_file', label: 'delete_file' },
  { id: 'run_command', label: 'run_command' },
  { id: 'fetch_web_page', label: 'fetch_web_page' },
  { id: 'browse_page', label: 'browse_page' },
];

interface InspectorPanelProps {
  bridge: AetherBridge;
  activeTab: 'inspector' | 'code' | 'browser' | 'terminal';
  onTabChange: (t: 'inspector' | 'code' | 'browser' | 'terminal') => void;
  agentMode: boolean;
  isStreaming: boolean;
  activeModelSummary: string;
  isAccountMode: boolean;
  preferences: AppPreferences;
  onToggleTool: (toolName: string, enabled: boolean) => void;
  mcpServers: McpServerStatus[];
  messageCount: number;
  estimatedTokens: number;
  workspacePath: string;
  openFilePath: string | null;
  openFileContent: string;
  openFileDirty: boolean;
  onChangeFileContent: (next: string) => void;
  onSaveFile: () => Promise<void>;
  onAttachFileToChat: (relPath: string) => void;
  onAskAiToFix: (command: string, output: string) => void;
  toolCalls: ToolCallRecord[];
  onClose: () => void;
}

export const InspectorPanel: React.FC<InspectorPanelProps> = ({
  bridge,
  activeTab,
  onTabChange,
  agentMode,
  isStreaming,
  activeModelSummary,
  isAccountMode,
  preferences,
  onToggleTool,
  mcpServers,
  messageCount,
  estimatedTokens,
  workspacePath,
  openFilePath,
  openFileContent,
  openFileDirty,
  onChangeFileContent,
  onSaveFile,
  onAttachFileToChat,
  onAskAiToFix,
  toolCalls,
  onClose,
}) => {
  const [cmdInput, setCmdInput] = useState('');
  const [activeRunId, setActiveRunId] = useState<string | null>(null);
  const [termLogs, setTermLogs] = useState<TerminalEntry[]>([]);
  const [cmdHistory, setCmdHistory] = useState<string[]>([]);
  const [historyIdx, setHistoryIdx] = useState<number>(-1);
  const [savedFlag, setSavedFlag] = useState(false);
  const [browserUrlInput, setBrowserUrlInput] = useState('https://www.google.com');
  const [browserCurrentUrl, setBrowserCurrentUrl] = useState('https://www.google.com');
  const termEndRef = useRef<HTMLDivElement>(null);
  const webviewRef = useRef<HTMLElement | null>(null);

  const navigateBrowser = (raw: string) => {
    let target = raw.trim();
    if (!target) return;
    if (!/^https?:\/\//i.test(target)) {
      target = target.includes('.') && !target.includes(' ')
        ? `https://${target}`
        : `https://www.google.com/search?q=${encodeURIComponent(target)}`;
    }
    setBrowserUrlInput(target);
    setBrowserCurrentUrl(target);
  };

  useEffect(() => {
    const off = bridge.onTerminalChunk((chunk) => {
      setTermLogs((prev) =>
        prev.map((entry) => {
          if (entry.id !== chunk.runId) return entry;
          if (chunk.stream === 'done') {
            return {
              ...entry,
              running: false,
              exitCode: chunk.exitCode ?? 0,
              durationMs: chunk.durationMs ?? 0,
              output: entry.output || '(вывод пуст)',
            };
          }
          return { ...entry, output: entry.output + (chunk.data || '') };
        })
      );
      if (chunk.stream === 'done') {
        setActiveRunId((cur) => (cur === chunk.runId ? null : cur));
      }
    });
    return off;
  }, [bridge]);

  useEffect(() => {
    termEndRef.current?.scrollIntoView({ behavior: 'smooth', block: 'end' });
  }, [termLogs]);

  const runCmd = async () => {
    const clean = cmdInput.trim();
    if (!clean || activeRunId) return;
    const runId = `term_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`;
    setCmdHistory((prev) => [clean, ...prev.filter((c) => c !== clean)].slice(0, 50));
    setHistoryIdx(-1);
    setCmdInput('');
    setActiveRunId(runId);

    setTermLogs((prev) => [
      ...prev,
      { id: runId, command: clean, running: true, output: '' },
    ]);

    const res = await bridge.spawnTerminalCommand(runId, workspacePath, clean);
    if (!res.started) {
      // Fallback if running in non-streaming mode
      const fallback = await bridge.runTerminalCommand(workspacePath, clean);
      setTermLogs((prev) =>
        prev.map((e) =>
          e.id === runId
            ? {
                ...e,
                running: false,
                exitCode: fallback.exitCode,
                durationMs: fallback.durationMs,
                output: [fallback.stdout, fallback.stderr].filter(Boolean).join('\n').trim() || '(вывод пуст)',
              }
            : e
        )
      );
      setActiveRunId(null);
    }
  };

  const sparkPoints = useMemo(() => {
    const slots = 28;
    const values = new Array<number>(slots).fill(2);
    const recent = toolCalls.slice(-14);
    recent.forEach((tc, idx) => {
      const pos = Math.min(slots - 1, Math.floor(((idx + 1) / (recent.length + 1)) * slots));
      const ms = tc.durationMs || (tc.status === 'running' ? 600 : 180);
      values[pos] = Math.min(28, Math.max(6, Math.round(Math.log10(ms + 10) * 9)));
      if (pos > 0) values[pos - 1] = Math.max(values[pos - 1], Math.round(values[pos] * 0.45));
      if (pos < slots - 1) values[pos + 1] = Math.max(values[pos + 1], Math.round(values[pos] * 0.45));
    });
    if (isStreaming) {
      values[slots - 2] = 22;
      values[slots - 1] = 14;
    }
    return values
      .map((v, i) => {
        const x = (i / (slots - 1)) * 260;
        const y = 34 - v;
        return `${x.toFixed(1)},${y.toFixed(1)}`;
      })
      .join(' ');
  }, [toolCalls, isStreaming]);

  const connectedMcpTools = mcpServers.reduce((acc, s) => acc + (s.connected ? s.toolCount : 0), 0);

  return (
    <aside className="inspector-panel">
      <div className="inspector-header">
        <div className="inspector-tabs">
          <button type="button" className={activeTab === 'code' ? 'active' : ''} onClick={() => onTabChange('code')}>
            <FileCode size={12} />
            Файлы
          </button>
          <button type="button" className={activeTab === 'browser' ? 'active' : ''} onClick={() => onTabChange('browser')}>
            <Globe size={12} />
            Браузер
          </button>
          <button type="button" className={activeTab === 'terminal' ? 'active' : ''} onClick={() => onTabChange('terminal')}>
            <Terminal size={12} />
            Терминал
          </button>
          <button type="button" className={activeTab === 'inspector' ? 'active' : ''} onClick={() => onTabChange('inspector')}>
            <Bot size={12} />
            Агент
          </button>
        </div>
        <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} onClick={onClose}>
          <X size={13} />
        </button>
      </div>

      {activeTab === 'browser' && (
        <div className="inspector-body" style={{ display: 'flex', flexDirection: 'column', height: '100%' }}>
          <div className="mini-browser-bar">
            <button
              type="button"
              className="btn-icon-sm"
              title="Назад"
              onClick={() => {
                const wv = webviewRef.current as unknown as { goBack?: () => void } | null;
                wv?.goBack?.();
              }}
            >
              <RotateCcw size={12} />
            </button>
            <button
              type="button"
              className="btn-icon-sm"
              title="Обновить"
              onClick={() => {
                const wv = webviewRef.current as unknown as { reload?: () => void } | null;
                wv?.reload?.();
              }}
            >
              <RefreshCw size={12} />
            </button>
            <input
              className="mini-browser-input"
              value={browserUrlInput}
              onChange={(e) => setBrowserUrlInput(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') navigateBrowser(browserUrlInput);
              }}
              placeholder="URL или поиск в Google..."
            />
          </div>
          <div className="mini-browser-bookmarks">
            {[
              ['Google', 'https://www.google.com'],
              ['YouTube', 'https://www.youtube.com'],
              ['GitHub', 'https://github.com'],
            ].map(([name, url]) => (
              <button key={name} type="button" className="ext-skill-chip" onClick={() => navigateBrowser(url)}>
                {name}
              </button>
            ))}
          </div>
          <div style={{ flex: 1, minHeight: 0, background: '#09090b' }}>
            {React.createElement('webview', {
              ref: (el: HTMLElement | null) => {
                webviewRef.current = el;
              },
              src: browserCurrentUrl,
              partition: 'persist:aether_mini_browser',
              style: { width: '100%', height: '100%', border: 'none' },
            })}
          </div>
        </div>
      )}

      {activeTab === 'inspector' && (
        <div className="inspector-body inspector-scroll">
          <div className="inspector-section">
            <div className="inspector-label">СОСТОЯНИЕ СИСТЕМЫ</div>
            <div className="inspector-stat-row">
              <span>Auto-Agent</span>
              <span className={agentMode ? 'text-live' : 'text-dim'}>
                {agentMode ? (isStreaming ? 'Выполняет задачу' : 'Активен') : 'Чат-режим'}
              </span>
            </div>
            <div className="inspector-stat-row">
              <span>Лимит шагов</span>
              <span className="mono">{preferences.maxAgentSteps}</span>
            </div>
            <div className="inspector-stat-row">
              <span>MCP-инструменты</span>
              <span className="mono">{connectedMcpTools} активн.</span>
            </div>
          </div>

          <div className="inspector-section">
            <div className="inspector-label">АКТИВНЫЕ ИНСТРУМЕНТЫ</div>
            <div className="tools-checklist">
              {TOOL_ITEMS.map((item) => {
                const checked = preferences.enabledTools[item.id] !== false;
                return (
                  <label key={item.id} className="tool-check-row">
                    <input
                      type="checkbox"
                      checked={checked}
                      onChange={(e) => onToggleTool(item.id, e.target.checked)}
                    />
                    <span className="mono">{item.label}</span>
                  </label>
                );
              })}
            </div>
          </div>

          <div className="inspector-section">
            <div className="inspector-label">СЕССИЯ И КОНТЕКСТ</div>
            <div className="inspector-meta-line">{activeModelSummary}</div>
            <div className="inspector-meta-sub">
              {isAccountMode
                ? 'Подписка аккаунта: безлимитная сессия'
                : `Сообщений: ${messageCount} · ~${estimatedTokens.toLocaleString()} токенов`}
            </div>
          </div>

          <div className="inspector-section">
            <div className="inspector-label">
              <span>АКТИВНОСТЬ ИНСТРУМЕНТОВ</span>
              <span className="mono" style={{ color: 'var(--text-secondary)' }}>
                {toolCalls.length} шагов
              </span>
            </div>
            <div className="sparkline-box">
              <svg viewBox="0 0 260 38" preserveAspectRatio="none" className="sparkline-svg">
                <line x1="0" y1="34" x2="260" y2="34" stroke="rgba(255,255,255,0.1)" strokeWidth="1" />
                <polyline fill="none" stroke="#d4d4d8" strokeWidth="1.5" points={sparkPoints} />
              </svg>
            </div>
          </div>

          {toolCalls.length > 0 && (
            <div className="inspector-section">
              <div className="inspector-label">ПОСЛЕДНИЕ ШАГИ</div>
              <div className="inspector-steps-list">
                {toolCalls.slice(-8).reverse().map((tc) => (
                  <div key={tc.id} className="inspector-step-pill">
                    <span className="mono" style={{ overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      {tc.name}
                    </span>
                    <span className={`mini-chip ${tc.status === 'completed' ? 'green' : tc.status === 'error' ? 'red' : ''}`}>
                      {tc.durationMs ? `${tc.durationMs}ms` : tc.status}
                    </span>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {activeTab === 'code' && (
        <div className="inspector-body">
          {openFilePath ? (
            <>
              <div className="editor-bar">
                <span className="editor-path" title={openFilePath}>
                  {openFilePath}
                  {openFileDirty ? ' •' : ''}
                </span>
                <div style={{ display: 'flex', gap: 6 }}>
                  <button
                    type="button"
                    className="btn-ghost"
                    style={{ padding: '3px 8px', fontSize: 11 }}
                    onClick={() => onAttachFileToChat(openFilePath)}
                  >
                    <Plus size={11} />
                    @ В чат
                  </button>
                  <button
                    type="button"
                    className="btn-primary"
                    style={{ padding: '3px 9px', fontSize: 11 }}
                    disabled={!openFileDirty}
                    onClick={async () => {
                      await onSaveFile();
                      setSavedFlag(true);
                      setTimeout(() => setSavedFlag(false), 1200);
                    }}
                  >
                    {savedFlag ? <Check size={11} /> : 'Сохранить'}
                  </button>
                </div>
              </div>
              <textarea
                className="code-editor-area"
                spellCheck={false}
                value={openFileContent}
                onChange={(e) => onChangeFileContent(e.target.value)}
                onKeyDown={(e) => {
                  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 's') {
                    e.preventDefault();
                    if (openFileDirty) void onSaveFile();
                  }
                }}
              />
            </>
          ) : (
            <div className="inspector-empty">
              <FileCode size={20} color="var(--text-muted)" />
              <div>Откройте любой файл в левом проводнике, чтобы редактировать или прикрепить его в контекст агента.</div>
            </div>
          )}
        </div>
      )}

      {activeTab === 'terminal' && (
        <div className="inspector-body">
          <div className="editor-bar">
            <span className="editor-path" title={workspacePath || 'Home'}>
              CWD: {workspacePath || 'Домашняя папка'}
            </span>
            {termLogs.length > 0 && (
              <button
                type="button"
                className="btn-icon-sm"
                title="Очистить терминал"
                onClick={() => setTermLogs([])}
              >
                <Trash2 size={12} />
              </button>
            )}
          </div>

          <div className="term-output">
            {termLogs.length === 0 ? (
              <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>
                Живой терминал с потоковым выводом и историей по стрелкам ↑/↓.
              </div>
            ) : (
              termLogs.map((entry) => (
                <div key={entry.id} className="term-block">
                  <div className="term-cmd-line">
                    <span>$ {entry.command}</span>
                    {entry.running ? (
                      <span className="mini-chip">Выполняется...</span>
                    ) : (
                      <span className={`mini-chip ${entry.exitCode === 0 ? 'green' : 'red'}`}>
                        exit {entry.exitCode ?? 0} · {entry.durationMs ?? 0}ms
                      </span>
                    )}
                  </div>
                  <pre className="term-pre">{entry.output || (entry.running ? '...' : '(пусто)')}</pre>
                  {!entry.running && entry.exitCode !== 0 && (
                    <button
                      type="button"
                      className="btn-ghost"
                      style={{ padding: '3px 8px', fontSize: 11, marginTop: 6 }}
                      onClick={() => onAskAiToFix(entry.command, entry.output)}
                    >
                      <Sparkles size={11} />
                      Исправить ошибку с ИИ
                    </button>
                  )}
                </div>
              ))
            )}
            <div ref={termEndRef} />
          </div>

          <div className="term-input-row">
            <span className="mono" style={{ color: 'var(--text-secondary)' }}>$</span>
            <input
              placeholder="Команда (↑/↓ история)..."
              value={cmdInput}
              disabled={Boolean(activeRunId)}
              onChange={(e) => setCmdInput(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault();
                  void runCmd();
                } else if (e.key === 'ArrowUp' && cmdHistory.length > 0) {
                  e.preventDefault();
                  const next = Math.min(cmdHistory.length - 1, historyIdx + 1);
                  setHistoryIdx(next);
                  setCmdInput(cmdHistory[next]);
                } else if (e.key === 'ArrowDown') {
                  e.preventDefault();
                  const next = historyIdx - 1;
                  if (next < 0) {
                    setHistoryIdx(-1);
                    setCmdInput('');
                  } else {
                    setHistoryIdx(next);
                    setCmdInput(cmdHistory[next]);
                  }
                }
              }}
            />
            {activeRunId ? (
              <button
                type="button"
                className="btn-ghost"
                style={{ padding: '5px 8px', color: 'var(--red)', borderColor: 'rgba(239,68,68,0.4)' }}
                title="Остановить процесс"
                onClick={() => {
                  void bridge.killTerminalCommand(activeRunId);
                  setActiveRunId(null);
                }}
              >
                <Square size={11} fill="currentColor" />
              </button>
            ) : (
              <button
                type="button"
                className="btn-primary"
                style={{ padding: '5px 9px', fontSize: 11 }}
                onClick={() => void runCmd()}
              >
                <Play size={11} />
              </button>
            )}
          </div>
        </div>
      )}
    </aside>
  );
};
