import React, { useState } from 'react';
import {
  Check,
  FileCode,
  Play,
  Plus,
  Sparkles,
  Terminal,
  X,
} from 'lucide-react';
import type { ToolCallRecord } from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';

interface TerminalEntry {
  id: string;
  command: string;
  exitCode: number;
  output: string;
  durationMs: number;
}

interface InspectorPanelProps {
  bridge: AetherBridge;
  activeTab: 'code' | 'terminal' | 'steps';
  onTabChange: (t: 'code' | 'terminal' | 'steps') => void;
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

  return (
    <aside className="inspector-panel">
      <div className="inspector-header">
        <div className="inspector-tabs">
          <button type="button" className={activeTab === 'code' ? 'active' : ''} onClick={() => onTabChange('code')}>
            <FileCode size={13} />
            Код
          </button>
          <button type="button" className={activeTab === 'terminal' ? 'active' : ''} onClick={() => onTabChange('terminal')}>
            <Terminal size={13} />
            Терминал
          </button>
          <button type="button" className={activeTab === 'steps' ? 'active' : ''} onClick={() => onTabChange('steps')}>
            <Sparkles size={13} />
            Шаги ({toolCalls.length})
          </button>
        </div>
        <button type="button" className="btn-icon" style={{ width: 26, height: 26 }} onClick={onClose}>
          <X size={14} />
        </button>
      </div>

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
              <FileCode size={22} color="var(--text-muted)" />
              <div>Выберите файл в левом проводнике (📁), чтобы просмотреть, отредактировать или прикрепить его к чату.</div>
            </div>
          )}
        </div>
      )}

      {activeTab === 'terminal' && (
        <div className="inspector-body">
          <div className="term-output">
            <div style={{ fontSize: 11, color: 'var(--text-muted)', marginBottom: 8 }}>
              Рабочая директория: <code>{workspacePath || 'Домашняя папка'}</code>
            </div>
            {termLogs.length === 0 ? (
              <div style={{ fontSize: 12, color: 'var(--text-muted)' }}>
                Выполните любую команду (например: <code>git status</code>, <code>npm test</code>, <code>python --version</code>).
              </div>
            ) : (
              termLogs.map((entry) => (
                <div key={entry.id} className="term-block">
                  <div className="term-cmd-line">
                    <span>$ {entry.command}</span>
                    <span className={`mini-chip ${entry.exitCode === 0 ? 'green' : 'red'}`}>
                      exit {entry.exitCode} • {entry.durationMs}ms
                    </span>
                  </div>
                  <pre className="term-pre">{entry.output}</pre>
                  {entry.exitCode !== 0 && (
                    <button
                      type="button"
                      className="btn-ghost"
                      style={{ padding: '3px 8px', fontSize: 11, marginTop: 6, color: 'var(--accent)' }}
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
            <span style={{ color: 'var(--cyan)', fontFamily: 'ui-monospace, monospace' }}>$</span>
            <input
              placeholder="Введите команду и нажмите Enter..."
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
            <button type="button" className="btn-primary" style={{ padding: '5px 10px', fontSize: 11.5 }} disabled={runningCmd} onClick={() => void runCmd()}>
              <Play size={11} />
            </button>
          </div>
        </div>
      )}

      {activeTab === 'steps' && (
        <div className="inspector-body" style={{ padding: 12, overflowY: 'auto', gap: 10 }}>
          {toolCalls.length === 0 ? (
            <div className="inspector-empty">
              <Sparkles size={22} color="var(--text-muted)" />
              <div>Здесь будут отображаться шаги агента, изменения файлов (diff) и выполненные команды.</div>
            </div>
          ) : (
            toolCalls.map((tc) => (
              <div key={tc.id} className="tool-card">
                <div className="tool-card-head">
                  <span style={{ color: 'var(--cyan)' }}>{tc.name}</span>
                  <span className={`mini-chip ${tc.status === 'completed' ? 'green' : tc.status === 'error' ? 'red' : ''}`}>
                    {tc.status}
                  </span>
                </div>
                {(tc.diff || tc.result) && (
                  <div className="tool-card-body">{tc.diff || tc.result}</div>
                )}
              </div>
            ))
          )}
        </div>
      )}
    </aside>
  );
};
