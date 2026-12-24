import React, { useMemo, useState } from 'react';
import {
  Bot,
  Check,
  Edit2,
  Folder,
  FolderOpen,
  Globe,
  Layers,
  Pin,
  Plus,
  RefreshCw,
  Search,
  Settings,
  Smartphone,
  Sparkles,
  Trash2,
  Zap,
} from 'lucide-react';
import {
  ACCOUNT_MODEL_PRESETS,
  type ConversationRecord,
  type GatewayConfigPayload,
  type ProviderId,
  type SelectableProvider,
  type WebAccountProfile,
} from '@aether/ai-core';
import type { McpServerStatus, PhoneGatewayStatus, WorkspaceTreeNode } from '../desktopTypes.js';
import type { SettingsTabId } from './SettingsModal.js';
import { WorkspaceTree } from './WorkspaceTree.js';

export type SidebarMode = 'chats' | 'providers' | 'files';

interface SidebarProps {
  open: boolean;
  isDesktop: boolean;
  mode: SidebarMode;
  onModeChange: (m: SidebarMode) => void;
  config: GatewayConfigPayload | null;
  conversations: ConversationRecord[];
  activeConversationId: string | null;
  searchQuery: string;
  onSearchChange: (q: string) => void;
  onNewChat: (folder?: string) => void;
  onSelectChat: (id: string) => void;
  onRenameChat: (id: string, title: string) => void;
  onSetChatFolder: (id: string, folder: string) => void;
  onTogglePinChat: (id: string, pinned: boolean) => void;
  onDeleteChat: (id: string) => void;
  workspacePath: string;
  workspaceTree: WorkspaceTreeNode[];
  activeFilePath: string | null;
  onPickWorkspace: () => void;
  onRefreshWorkspace: () => void;
  onOpenFile: (relativePath: string) => void;
  onAttachFile: (relativePath: string) => void;
  webAccounts: WebAccountProfile[];
  mcpServers: McpServerStatus[];
  activeProvider: SelectableProvider;
  onSelectProviderAndModel: (provider: SelectableProvider, model: string) => void;
  onOpenAccountWindow: (accountId: string) => void;
  onOpenCatalog: () => void;
  onOpenArena: () => void;
  onOpenPlugins: () => void;
  onOpenSkydive?: () => void;
  activeExtensionsCount: number;
  todayCostLabel: string;
  phoneStatus: PhoneGatewayStatus;
  onOpenSettings: (tab?: SettingsTabId) => void;
}

function formatConvTag(conv: ConversationRecord, webAccounts: WebAccountProfile[]): string {
  if (conv.provider === 'auto') return 'Auto';
  if (conv.provider.startsWith('account:')) {
    const id = conv.provider.slice('account:'.length);
    const acc = webAccounts.find((a) => a.id === id);
    const base = acc?.label.replace(/\s*\(Аккаунт.*\)$/i, '') || 'Аккаунт';
    return conv.model ? `${base} · ${conv.model}` : base;
  }
  if (conv.model) {
    const shortModel = conv.model.includes('/') ? conv.model.split('/').pop() || conv.model : conv.model;
    return shortModel.length > 26 ? `${shortModel.slice(0, 26)}…` : shortModel;
  }
  return conv.provider;
}

export const Sidebar: React.FC<SidebarProps> = ({
  open,
  isDesktop,
  mode,
  onModeChange,
  config,
  conversations,
  activeConversationId,
  searchQuery,
  onSearchChange,
  onNewChat,
  onSelectChat,
  onRenameChat,
  onSetChatFolder,
  onTogglePinChat,
  onDeleteChat,
  workspacePath,
  workspaceTree,
  activeFilePath,
  onPickWorkspace,
  onRefreshWorkspace,
  onOpenFile,
  onAttachFile,
  webAccounts,
  mcpServers,
  activeProvider,
  onSelectProviderAndModel,
  onOpenAccountWindow,
  onOpenCatalog,
  onOpenArena,
  onOpenPlugins,
  onOpenSkydive,
  activeExtensionsCount,
  todayCostLabel,
  phoneStatus,
  onOpenSettings,
}) => {
  const [activeFolder, setActiveFolder] = useState<string>('ALL');
  const [renamingId, setRenamingId] = useState<string | null>(null);
  const [renameDraft, setRenameDraft] = useState('');
  const [folderEditId, setFolderEditId] = useState<string | null>(null);
  const [folderDraft, setFolderDraft] = useState('');
  const [toolsMenuOpen, setToolsMenuOpen] = useState(false);

  const folders = useMemo(() => {
    const set = new Set<string>();
    for (const c of conversations) {
      if (c.folder && c.folder.trim()) set.add(c.folder.trim());
    }
    return Array.from(set).sort();
  }, [conversations]);

  const visibleConvs = useMemo(() => {
    if (activeFolder === 'ALL') return conversations;
    return conversations.filter((c) => (c.folder || '').trim() === activeFolder);
  }, [conversations, activeFolder]);

  const pinnedConvs = visibleConvs.filter((c) => c.pinned);
  const regularConvs = visibleConvs.filter((c) => !c.pinned);
  const workspaceName = workspacePath ? workspacePath.split(/[\\/]/).filter(Boolean).pop() || workspacePath : '';
  const configuredApis: ProviderId[] = (config?.providerOrder || []).filter(
    (pid) => Boolean(config?.providers[pid]?.configured)
  );

  const commitRename = (id: string) => {
    const clean = renameDraft.trim();
    setRenamingId(null);
    if (clean) onRenameChat(id, clean);
  };

  const commitFolder = (id: string) => {
    const clean = folderDraft.trim();
    setFolderEditId(null);
    onSetChatFolder(id, clean);
  };

  const renderConvItem = (conv: ConversationRecord) => {
    const isActive = activeConversationId === conv.id;
    const isRenaming = renamingId === conv.id;
    const isEditingFolder = folderEditId === conv.id;

    return (
      <div
        key={conv.id}
        className={`conv-item ${isActive ? 'active' : ''}`}
        onClick={() => !isRenaming && !isEditingFolder && onSelectChat(conv.id)}
      >
        <div className="conv-item-main">
          {isRenaming ? (
            <div style={{ display: 'flex', gap: 4 }} onClick={(e) => e.stopPropagation()}>
              <input
                autoFocus
                value={renameDraft}
                onChange={(e) => setRenameDraft(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') commitRename(conv.id);
                  if (e.key === 'Escape') setRenamingId(null);
                }}
                onBlur={() => commitRename(conv.id)}
                style={{ flex: 1, padding: '2px 6px', fontSize: 12 }}
              />
            </div>
          ) : isEditingFolder ? (
            <div style={{ display: 'flex', gap: 4 }} onClick={(e) => e.stopPropagation()}>
              <input
                autoFocus
                placeholder="Папка (пусто = убрать)"
                value={folderDraft}
                onChange={(e) => setFolderDraft(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') commitFolder(conv.id);
                  if (e.key === 'Escape') setFolderEditId(null);
                }}
                style={{ flex: 1, padding: '2px 6px', fontSize: 11.5 }}
              />
              <button
                type="button"
                className="conv-action-btn"
                onClick={() => commitFolder(conv.id)}
              >
                <Check size={12} />
              </button>
            </div>
          ) : (
            <>
              <div
                className="conv-title-row"
                onDoubleClick={(e) => {
                  e.stopPropagation();
                  setRenamingId(conv.id);
                  setRenameDraft(conv.title);
                }}
              >
                {conv.agentMode && <Bot size={11} className="conv-agent-icon" />}
                <span className="conv-title" title={conv.title}>
                  {conv.title}
                </span>
              </div>
              <div className="conv-sub">
                {conv.folder ? `[${conv.folder}] · ` : ''}
                {formatConvTag(conv, webAccounts)}
              </div>
            </>
          )}
        </div>

        {!isRenaming && !isEditingFolder && (
          <div className="conv-actions">
            <button
              type="button"
              className="conv-action-btn"
              title="Переименовать"
              onClick={(e) => {
                e.stopPropagation();
                setRenamingId(conv.id);
                setRenameDraft(conv.title);
              }}
            >
              <Edit2 size={11} />
            </button>
            <button
              type="button"
              className="conv-action-btn"
              title="Назначить папку / проект"
              onClick={(e) => {
                e.stopPropagation();
                setFolderEditId(conv.id);
                setFolderDraft(conv.folder || '');
              }}
            >
              <Folder size={11} />
            </button>
            <button
              type="button"
              className={`conv-action-btn ${conv.pinned ? 'pinned' : ''}`}
              title={conv.pinned ? 'Открепить' : 'Закрепить'}
              onClick={(e) => {
                e.stopPropagation();
                onTogglePinChat(conv.id, !conv.pinned);
              }}
            >
              <Pin size={11} />
            </button>
            <button
              type="button"
              className="conv-action-btn danger"
              title="Удалить чат"
              onClick={(e) => {
                e.stopPropagation();
                onDeleteChat(conv.id);
              }}
            >
              <Trash2 size={11} />
            </button>
          </div>
        )}
      </div>
    );
  };

  return (
    <aside className={`aether-sidebar ${open ? 'open' : 'collapsed'}`}>
      {isDesktop && (
        <div className="sidebar-mode-tabs">
          <button type="button" className={mode === 'chats' ? 'active' : ''} onClick={() => onModeChange('chats')}>
            Чаты
          </button>
          <button type="button" className={mode === 'providers' ? 'active' : ''} onClick={() => onModeChange('providers')}>
            Аккаунты
          </button>
          <button type="button" className={mode === 'files' ? 'active' : ''} onClick={() => onModeChange('files')}>
            Файлы
          </button>
        </div>
      )}

      {mode === 'chats' && (
        <>
          <div className="aether-sidebar-actions">
            <button
              type="button"
              className="btn-new-chat"
              onClick={() => onNewChat(activeFolder === 'ALL' ? '' : activeFolder)}
            >
              <Plus size={14} />
              <span>Новый чат</span>
              <span className="kbd-chip">Ctrl+N</span>
            </button>

            <div className="search-wrap">
              <Search size={13} />
              <input
                className="search-input"
                placeholder="Поиск чатов..."
                value={searchQuery}
                onChange={(e) => onSearchChange(e.target.value)}
              />
            </div>

            {folders.length > 0 && (
              <div className="folder-filter-bar">
                <button
                  type="button"
                  className={`folder-pill ${activeFolder === 'ALL' ? 'active' : ''}`}
                  onClick={() => setActiveFolder('ALL')}
                >
                  Все
                </button>
                {folders.map((f) => (
                  <button
                    key={f}
                    type="button"
                    className={`folder-pill ${activeFolder === f ? 'active' : ''}`}
                    onClick={() => setActiveFolder(f)}
                  >
                    <Folder size={10} />
                    {f}
                  </button>
                ))}
              </div>
            )}
          </div>

          <div className="sidebar-scroll">
            {visibleConvs.length === 0 ? (
              <div className="sidebar-empty">
                Начните новый диалог или нажмите <code>Ctrl+K</code>
              </div>
            ) : (
              <>
                {pinnedConvs.length > 0 && (
                  <div className="sidebar-group">
                    <div className="sidebar-section-label">
                      <span>Закреплённые</span>
                      <span>{pinnedConvs.length}</span>
                    </div>
                    {pinnedConvs.map(renderConvItem)}
                  </div>
                )}
                <div className="sidebar-group">
                  <div className="sidebar-section-label">
                    <span>{pinnedConvs.length > 0 ? 'Недавние' : 'История'}</span>
                    <span>{regularConvs.length}</span>
                  </div>
                  {regularConvs.map(renderConvItem)}
                </div>
              </>
            )}
          </div>
        </>
      )}

      {mode === 'providers' && isDesktop && (
        <div className="sidebar-scroll" style={{ padding: '10px 10px 12px', gap: 12 }}>
          <button type="button" className="btn-primary" style={{ width: '100%' }} onClick={onOpenCatalog}>
            <Sparkles size={12} />
            Открыть каталог «Все модели»
          </button>

          <div>
            <div className="sidebar-section-label">
              <span>АККАУНТЫ (ПОДПИСКИ)</span>
              <button
                type="button"
                className="btn-icon-sm"
                title="Добавить аккаунт"
                onClick={() => onOpenSettings('accounts')}
              >
                <Plus size={12} />
              </button>
            </div>

            <div style={{ display: 'flex', flexDirection: 'column', gap: 6, marginTop: 4 }}>
              {webAccounts.map((acc) => {
                const isCurrent = activeProvider === `account:${acc.id}`;
                const presets = (acc.availableModels || ACCOUNT_MODEL_PRESETS[acc.service] || []).slice(1, 4);
                return (
                  <div
                    key={acc.id}
                    className={`provider-card-mini ${isCurrent ? 'active' : ''}`}
                    onClick={() => onSelectProviderAndModel(`account:${acc.id}`, '')}
                  >
                    <div className="provider-card-top">
                      <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, minWidth: 0 }}>
                        <span className={`status-dot ${acc.signedIn ? 'green' : ''}`} />
                        <strong className="provider-card-title">{acc.label}</strong>
                      </span>
                      <button
                        type="button"
                        className="mini-chip"
                        onClick={(e) => {
                          e.stopPropagation();
                          onOpenAccountWindow(acc.id);
                        }}
                      >
                        {acc.signedIn ? 'Окно' : 'Войти'}
                      </button>
                    </div>
                    {presets.length > 0 && (
                      <div className="provider-card-models">{presets.join(' · ')}</div>
                    )}
                    <div className="provider-card-foot">
                      <Globe size={10} />
                      <span>{acc.signedIn ? 'Сессия подтверждена' : 'Не выполнен вход'}</span>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>

          <div>
            <div className="sidebar-section-label">
              <span>ПОДКЛЮЧЁННЫЕ API</span>
              <button
                type="button"
                className="btn-icon-sm"
                title="Добавить API-провайдер"
                onClick={() => onOpenSettings('keys')}
              >
                <Plus size={12} />
              </button>
            </div>
            {configuredApis.length === 0 ? (
              <button
                type="button"
                className="btn-ghost"
                style={{ width: '100%', marginTop: 6, fontSize: 11.5 }}
                onClick={() => onOpenSettings('keys')}
              >
                <Plus size={12} />
                Добавить API-ключ / Ollama
              </button>
            ) : (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 5, marginTop: 4 }}>
                {configuredApis.map((pid) => {
                  const info = config?.providers[pid];
                  if (!info) return null;
                  const isCurrent = activeProvider === pid;
                  return (
                    <button
                      key={pid}
                      type="button"
                      className={`provider-api-row ${isCurrent ? 'active' : ''}`}
                      onClick={() => onSelectProviderAndModel(pid, info.defaultModel)}
                    >
                      <span className="status-dot green" style={{ width: 6, height: 6 }} />
                      <span style={{ flex: 1, textAlign: 'left', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                        {info.name}
                      </span>
                      <span className="mono" style={{ fontSize: 10.5, color: 'var(--text-muted)' }}>
                        {info.maskedKey || 'local'}
                      </span>
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          <div>
            <div className="sidebar-section-label">
              <span>MCP-СЕРВЕРЫ ({mcpServers.filter((s) => s.connected).length})</span>
              <button
                type="button"
                className="btn-icon-sm"
                title="Настроить MCP"
                onClick={() => onOpenSettings('mcp')}
              >
                <Settings size={11} />
              </button>
            </div>
            {mcpServers.length === 0 ? (
              <div style={{ fontSize: 11.5, color: 'var(--text-muted)', padding: '4px 6px' }}>
                Не подключены — настройте в MCP
              </div>
            ) : (
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5, marginTop: 4 }}>
                {mcpServers.map((s) => (
                  <span key={s.name} className={`mini-chip ${s.connected ? 'green' : ''}`}>
                    {s.name} ({s.toolCount})
                  </span>
                ))}
              </div>
            )}
          </div>
        </div>
      )}

      {mode === 'files' && isDesktop && (
        <>
          <div className="sidebar-pane-head">
            <span className="sidebar-pane-title">ПРОВОДНИК</span>
            <div style={{ display: 'flex', gap: 2 }}>
              {workspacePath && (
                <button type="button" className="btn-icon-sm" title="Обновить дерево" onClick={onRefreshWorkspace}>
                  <RefreshCw size={12} />
                </button>
              )}
              <button type="button" className="btn-icon-sm" title="Открыть папку" onClick={onPickWorkspace}>
                <FolderOpen size={12} />
              </button>
            </div>
          </div>

          {workspacePath ? (
            <>
              <div className="workspace-banner" title={workspacePath}>
                <FolderOpen size={13} />
                <span className="workspace-banner-name">{workspaceName}</span>
              </div>
              <div className="sidebar-scroll" style={{ padding: '4px 6px 12px' }}>
                <WorkspaceTree
                  nodes={workspaceTree}
                  activeFile={activeFilePath}
                  onOpenFile={onOpenFile}
                  onAttachFile={onAttachFile}
                />
              </div>
            </>
          ) : (
            <div className="sidebar-empty-box">
              <FolderOpen size={20} color="var(--text-muted)" />
              <div style={{ fontSize: 12.5, color: 'var(--text-secondary)', fontWeight: 600 }}>
                Проект не открыт
              </div>
              <p style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                Откройте рабочую папку для контекста <code>@file</code>, правил <code>.aetherrules</code> и Agent Mode.
              </p>
              <button type="button" className="btn-primary" style={{ width: '100%', fontSize: 12 }} onClick={onPickWorkspace}>
                Открыть папку
              </button>
            </div>
          )}
        </>
      )}

      <div className="sidebar-footer">
        {isDesktop && phoneStatus.enabled && (
          <button
            type="button"
            className={`phone-pill ${phoneStatus.connected ? 'connected' : ''}`}
            onClick={() => onOpenSettings('system')}
            style={{ width: '100%', textAlign: 'left' }}
          >
            <div style={{ display: 'flex', alignItems: 'center', gap: 7, minWidth: 0 }}>
              <span className={`status-dot ${phoneStatus.connected ? 'green' : 'amber'}`} />
              <Smartphone size={13} />
              <span style={{ fontSize: 11.5, fontWeight: 600 }}>
                iPhone Sync: {phoneStatus.connected ? 'онлайн' : 'ожидание'}
              </span>
            </div>
          </button>
        )}

        {toolsMenuOpen && (
          <div className="sidebar-tools-popover">
            <button
              type="button"
              className="sidebar-nav-item"
              onClick={() => {
                setToolsMenuOpen(false);
                onOpenCatalog();
              }}
            >
              <Sparkles size={13} />
              <span>Все модели</span>
              <span className="kbd-chip">Ctrl+M</span>
            </button>
            <button
              type="button"
              className="sidebar-nav-item"
              onClick={() => {
                setToolsMenuOpen(false);
                onOpenPlugins();
              }}
            >
              <Layers size={13} />
              <span>Плагины и Скиллы</span>
              {activeExtensionsCount > 0 && <span className="mini-chip green">{activeExtensionsCount}</span>}
            </button>
            <button
              type="button"
              className="sidebar-nav-item"
              onClick={() => {
                setToolsMenuOpen(false);
                onOpenArena();
              }}
            >
              <Bot size={13} />
              <span>Арена моделей</span>
            </button>
            {isDesktop && onOpenSkydive && (
              <button
                type="button"
                className="sidebar-nav-item"
                onClick={() => {
                  setToolsMenuOpen(false);
                  onOpenSkydive();
                }}
              >
                <Zap size={13} />
                <span>Skydive (поверх экрана)</span>
              </button>
            )}
          </div>
        )}

        <div className="sidebar-usage-strip" title="Примерный расход в этом чате">
          <span>Расход</span>
          <strong className="mono">{todayCostLabel}</strong>
        </div>

        <div className="sidebar-footer-row">
          <button
            type="button"
            className={`sidebar-foot-btn ${toolsMenuOpen ? 'active' : ''}`}
            onClick={() => setToolsMenuOpen((v) => !v)}
          >
            <Layers size={13} />
            <span>Меню</span>
          </button>
          <button
            type="button"
            className="sidebar-foot-btn"
            onClick={() => onOpenSettings(isDesktop ? 'accounts' : 'keys')}
          >
            <Settings size={13} />
            <span>Настройки</span>
          </button>
        </div>
      </div>
    </aside>
  );
};
