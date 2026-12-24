import React, { useMemo, useState } from 'react';
import {
  Bot,
  Check,
  FileCode,
  Play,
  Plus,
  Sparkles,
  Terminal,
  X,
} from 'lucide-react';
import type { AppPreferences, ToolCallRecord } from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';
import type { McpServerStatus } from '../desktopTypes.js';

interface TerminalEntry {
  id: string;
  command: string;
  exitCode: number;
  output: string;
  durationMs: number;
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
];

interface InspectorPanelProps {
  bridge: AetherBridge;
  activeTab: 'inspector' | 'code' | 'terminal';
  onTabChange: (t: 'inspector' | 'code' | 'terminal') => void;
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
  const [runningCmd, setRunningCmd] = useState(false);
  const [termLogs, setTermLogs] = useState<TerminalEntry[]>([]);
  const [savedFlag, setSavedFlag] = useState(false);

  const runCmd = async () => {
    const clean = cmdInput.trim();
    if (!clean || runningCmd) return;
    setRunningCmd(true);
    setCmdInput('');
    try {
      const res = await bridge.runTerminalCommand(workspacePath, clean);
      const output = [res.stdout, res.stderr].filter(Boolean).join('\n').trim() || '(вывод пуст)';
      setTermLogs((prev) => [
        ...prev,
        {
          id: `${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
          command: clean,
          exitCode: res.exitCode,
          output,
          durationMs: res.durationMs,
        },
      ]);
    } finally {
      setRunningCmd(false);
    }
  };

  // Build crisp monochrome sparkline polyline points from tool latencies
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
          <button
            type="button"
            className={activeTab === 'inspector' ? 'active' : ''}
            onClick={() => onTabChange('inspector')}
          >
            <Bot size={12} />
            Инспектор
          </button>
          <button
            type="button"
            className={activeTab === 'code' ? 'active' : ''}
            onClick={() => onTabChange('code')}
          >
            <FileCode size={12} />
            Код
          </button>
          <button
            type="button"
            className={activeTab === 'terminal' ? 'active' : ''}
            onClick={() => onTabChange('terminal')}
          >
            <Terminal size={12} />
            Терминал
          </button>
        </div>
        <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} onClick={onClose}>
          <X size={13} />
        </button>
      </div>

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
                <polyline
                  fill="none"
                  stroke="#d4d4d8"
                  strokeWidth="1.5"
                  points={sparkPoints}
                />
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
          <div className="term-output">
            <div style={{ fontSize: 11, color: 'var(--text-muted)', marginBottom: 8 }}>
              CWD: <code>{workspacePath || 'Домашняя папка'}</code>
            </div>
            {termLogs.length === 0 ? (
              <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>
                Запустите команду (например: <code>git status</code>, <code>npm run build</code>).
              </div>
            ) : (
              termLogs.map((entry) => (
                <div key={entry.id} className="term-block">
                  <div className="term-cmd-line">
                    <span>$ {entry.command}</span>
                    <span className={`mini-chip ${entry.exitCode === 0 ? 'green' : 'red'}`}>
                      exit {entry.exitCode} · {entry.durationMs}ms
                    </span>
                  </div>
                  <pre className="term-pre">{entry.output}</pre>
                  {entry.exitCode !== 0 && (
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
          </div>
          <div className="term-input-row">
            <span className="mono" style={{ color: 'var(--text-secondary)' }}>$</span>
            <input
              placeholder="Команда + Enter..."
              value={cmdInput}
              disabled={runningCmd}
              onChange={(e) => setCmdInput(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault();
                  void runCmd();
                }
              }}
            />
            <button
              type="button"
              className="btn-primary"
              style={{ padding: '5px 9px', fontSize: 11 }}
              disabled={runningCmd}
              onClick={() => void runCmd()}
            >
              <Play size={11} />
            </button>
          </div>
        </div>
      )}
    </aside>
  );
};
