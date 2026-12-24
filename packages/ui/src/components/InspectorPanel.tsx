import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Bot,
  Check,
  FileCode,
  FolderOpen,
  Globe,
  Plus,
  RefreshCw,
  RotateCcw,
  Terminal,
  Trash2,
  X,
} from 'lucide-react';
import type { AppPreferences, ToolCallRecord } from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';
import type { McpServerStatus, WorkspaceTreeNode } from '../desktopTypes.js';
import { WorkspaceTree } from './WorkspaceTree.js';

const TOOL_ITEMS: Array<{ id: string; label: string }> = [
  { id: 'create_pdf', label: 'create_pdf' },
  { id: 'create_file', label: 'create_file' },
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
  workspaceTree: WorkspaceTreeNode[];
  onPickWorkspace: () => void;
  onRefreshWorkspace: () => void;
  onOpenFile: (relPath: string) => void;
  openFilePath: string | null;
  openFileContent: string;
  openFileDirty: boolean;
  onChangeFileContent: (next: string) => void;
  onSaveFile: () => Promise<void>;
  onAttachFileToChat: (relPath: string) => void;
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
  workspaceTree,
  onPickWorkspace,
  onRefreshWorkspace,
  onOpenFile,
  openFilePath,
  openFileContent,
  openFileDirty,
  onChangeFileContent,
  onSaveFile,
  onAttachFileToChat,
  toolCalls,
  onClose,
}) => {
  const [cmdInput, setCmdInput] = useState('');
  const [cmdBuffer, setCmdBuffer] = useState('');
  const [cmdHistory, setCmdHistory] = useState<string[]>([]);
  const [historyIdx, setHistoryIdx] = useState<number>(-1);
  const [savedFlag, setSavedFlag] = useState(false);
  const [browserUrlInput, setBrowserUrlInput] = useState('https://www.google.com');
  const [browserCurrentUrl, setBrowserCurrentUrl] = useState('https://www.google.com');
  const termEndRef = useRef<HTMLDivElement>(null);
  const webviewRef = useRef<HTMLElement | null>(null);
  const cmdInputRef = useRef<HTMLInputElement>(null);

  // Real persistent interactive CMD session
  useEffect(() => {
    const off = bridge.onShellOutput((chunk) => {
      setCmdBuffer((prev) => {
        const next = prev + chunk;
        return next.length > 60_000 ? next.slice(-60_000) : next;
      });
    });
    return off;
  }, [bridge]);

  useEffect(() => {
    if (activeTab === 'terminal') {
      void bridge.shellStart(workspacePath || undefined);
      setTimeout(() => cmdInputRef.current?.focus(), 60);
    }
  }, [activeTab, bridge, workspacePath]);

  useEffect(() => {
    termEndRef.current?.scrollIntoView({ behavior: 'auto', block: 'end' });
  }, [cmdBuffer]);

  const sendCmdLine = async () => {
    const raw = cmdInput;
    const clean = raw.trim();
    setCmdInput('');
    if (clean.toLowerCase() === 'cls' || clean.toLowerCase() === 'clear') {
      setCmdBuffer('');
      return;
    }
    if (clean) {
      setCmdHistory((prev) => [clean, ...prev.filter((c) => c !== clean)].slice(0, 60));
      setHistoryIdx(-1);
    }
    await bridge.shellWrite(`${raw}\r\n`);
  };

  const navigateBrowser = (raw: string) => {
    let target = raw.trim();
    if (!target) return;
    if (!/^https?:\/\//i.test(target)) {
      target =
        target.includes('.') && !target.includes(' ')
          ? `https://${target}`
          : `https://www.google.com/search?q=${encodeURIComponent(target)}`;
    }
    setBrowserUrlInput(target);
    setBrowserCurrentUrl(target);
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
  const workspaceName = workspacePath ? workspacePath.split(/[\\/]/).filter(Boolean).pop() || workspacePath : '';

  return (
    <aside className="inspector-panel">
      <div className="inspector-header">
        <div className="inspector-tabs">
          <button type="button" className={activeTab === 'code' ? 'active' : ''} onClick={() => onTabChange('code')}>
            <FolderOpen size={12} />
            Проводник
          </button>
          <button type="button" className={activeTab === 'browser' ? 'active' : ''} onClick={() => onTabChange('browser')}>
            <Globe size={12} />
            Браузер
          </button>
          <button type="button" className={activeTab === 'terminal' ? 'active' : ''} onClick={() => onTabChange('terminal')}>
            <Terminal size={12} />
            CMD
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

      {/* TAB 1: ПРОВОДНИК (Workspace Tree + File Viewer/Editor) */}
      {activeTab === 'code' && (
        <div className="inspector-body explorer-split">
          <div className="editor-bar">
            <span className="editor-path" title={workspacePath || 'Папка не выбрана'}>
              {workspaceName ? `Папка: ${workspaceName}` : 'Проводник'}
            </span>
            <div style={{ display: 'flex', gap: 4 }}>
              {workspacePath && (
                <button type="button" className="btn-icon-sm" title="Обновить файлы" onClick={onRefreshWorkspace}>
                  <RefreshCw size={12} />
                </button>
              )}
              <button type="button" className="btn-ghost btn-xs" onClick={onPickWorkspace}>
                <FolderOpen size={11} /> Открыть
              </button>
            </div>
          </div>

          {!workspacePath ? (
            <div className="inspector-empty">
              <FolderOpen size={22} color="var(--text-muted)" />
              <div>Откройте папку проекта, чтобы просматривать файлы и прикреплять их в чат.</div>
              <button type="button" className="btn-primary btn-sm" onClick={onPickWorkspace}>
                Выбрать папку
              </button>
            </div>
          ) : (
            <>
              <div className={`explorer-tree-pane ${openFilePath ? 'compact' : ''}`}>
                <WorkspaceTree
                  nodes={workspaceTree}
                  activeFile={openFilePath}
                  onOpenFile={onOpenFile}
                  onAttachFile={onAttachFileToChat}
                />
              </div>

              {openFilePath && (
                <div className="explorer-editor-pane">
                  <div className="editor-bar">
                    <span className="editor-path" title={openFilePath}>
                      <FileCode size={11} style={{ marginRight: 5 }} />
                      {openFilePath}
                      {openFileDirty ? ' •' : ''}
                    </span>
                    <div style={{ display: 'flex', gap: 5 }}>
                      <button
                        type="button"
                        className="btn-ghost btn-xs"
                        onClick={() => onAttachFileToChat(openFilePath)}
                      >
                        <Plus size={11} /> В чат
                      </button>
                      <button
                        type="button"
                        className="btn-primary btn-xs"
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
                </div>
              )}
            </>
          )}
        </div>
      )}

      {/* TAB 2: ВСТРОЕННЫЙ МИНИ-БРАУЗЕР */}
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
              ref: webviewRef,
              src: browserCurrentUrl,
              partition: 'persist:aether_mini_browser',
              style: { width: '100%', height: '100%', border: 'none' },
            })}
          </div>
        </div>
      )}

      {/* TAB 3: РЕАЛЬНЫЙ ИНТЕРАКТИВНЫЙ CMD ТЕРМИНАЛ */}
      {activeTab === 'terminal' && (
        <div className="inspector-body real-cmd-shell" onClick={() => cmdInputRef.current?.focus()}>
          <div className="editor-bar">
            <span className="editor-path mono">cmd.exe · Интерактивная консоль</span>
            <div style={{ display: 'flex', gap: 4 }}>
              <button
                type="button"
                className="btn-icon-sm"
                title="Перезапустить cmd.exe"
                onClick={() => {
                  setCmdBuffer('');
                  void bridge.shellRestart(workspacePath || undefined);
                }}
              >
                <RotateCcw size={12} />
              </button>
              <button
                type="button"
                className="btn-icon-sm"
                title="Очистить экран (cls)"
                onClick={() => setCmdBuffer('')}
              >
                <Trash2 size={12} />
              </button>
            </div>
          </div>

          <div className="real-cmd-screen">
            <pre className="real-cmd-output">{cmdBuffer || 'Microsoft Windows [Aether CMD]\nЗапуск командной строки...\n'}</pre>
            <div ref={termEndRef} />
          </div>

          <div className="real-cmd-input-row">
            <span className="mono" style={{ color: '#a1a1aa', fontSize: 12 }}>&gt;</span>
            <input
              ref={cmdInputRef}
              className="real-cmd-input mono"
              value={cmdInput}
              onChange={(e) => setCmdInput(e.target.value)}
              placeholder="Введите команду CMD (dir, cd, python, ipconfig, cls)..."
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault();
                  void sendCmdLine();
                } else if (e.key === 'ArrowUp') {
                  e.preventDefault();
                  if (cmdHistory.length > 0) {
                    const nextIdx = Math.min(cmdHistory.length - 1, historyIdx + 1);
                    setHistoryIdx(nextIdx);
                    setCmdInput(cmdHistory[nextIdx] || '');
                  }
                } else if (e.key === 'ArrowDown') {
                  e.preventDefault();
                  if (historyIdx > 0) {
                    const nextIdx = historyIdx - 1;
                    setHistoryIdx(nextIdx);
                    setCmdInput(cmdHistory[nextIdx] || '');
                  } else {
                    setHistoryIdx(-1);
                    setCmdInput('');
                  }
                }
              }}
            />
          </div>
        </div>
      )}

      {/* TAB 4: АГЕНТ / ИНСПЕКТОР */}
      {activeTab === 'inspector' && (
        <div className="inspector-body inspector-scroll">
          <div className="inspector-section">
            <div className="inspector-label">СОСТОЯНИЕ СИСТЕМЫ</div>
            <div className="inspector-stat-row">
              <span>Агент</span>
              <span className={agentMode ? 'text-live' : 'text-dim'}>
                {agentMode ? (isStreaming ? 'Выполняет задачу' : 'Активен') : 'Чат'}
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
                const enabled = preferences.enabledTools[item.id] !== false;
                return (
                  <label key={item.id} className="tool-check-row">
                    <input
                      type="checkbox"
                      checked={enabled}
                      onChange={(e) => onToggleTool(item.id, e.target.checked)}
                    />
                    <span className="mono">{item.label}</span>
                  </label>
                );
              })}
            </div>
          </div>

          <div className="inspector-section">
            <div className="inspector-label">СЕССИЯ</div>
            <div className="inspector-meta-line">{activeModelSummary}</div>
            <div className="inspector-meta-sub">
              {isAccountMode
                ? 'Подписка аккаунта'
                : `Сообщений: ${messageCount} · ~${estimatedTokens.toLocaleString()} токенов`}
            </div>
          </div>

          <div className="inspector-section">
            <div className="inspector-label">
              <span>АКТИВНОСТЬ</span>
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
        </div>
      )}
    </aside>
  );
};
