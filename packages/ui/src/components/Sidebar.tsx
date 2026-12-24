import React, { useMemo, useRef, useState } from 'react';
import {
  Bot,
  Check,
  Edit2,
  Folder,
  Layers,
  Pin,
  Plus,
  RotateCcw,
  Search,
  Settings,
  Smartphone,
  Sparkles,
  Trash2,
} from 'lucide-react';
import type { ConversationRecord, WebAccountProfile } from '@aether/ai-core';
import type { PhoneGatewayStatus } from '../desktopTypes.js';
import type { SettingsTabId } from './SettingsModal.js';

export type SidebarMode = 'chats';

interface SidebarProps {
  open: boolean;
  isDesktop: boolean;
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
  webAccounts: WebAccountProfile[];
  onOpenCatalog: () => void;
  onOpenArena: () => void;
  onOpenPlugins: () => void;
  activeExtensionsCount: number;
  todayCostLabel: string;
  onResetCost: () => void;
  phoneStatus: PhoneGatewayStatus;
  onOpenSettings: (tab?: SettingsTabId) => void;
}

function formatConvTag(conv: ConversationRecord, webAccounts: WebAccountProfile[]): string {
  if (conv.provider === 'auto') return 'Auto';
  if (conv.provider.startsWith('account:')) {
    const id = conv.provider.slice('account:'.length);
    const acc = webAccounts.find((a) => a.id === id);
    const base = acc?.service === 'gemini' ? 'Google' : acc?.label.replace(/\s*\(.*\)$/, '') || 'Аккаунт';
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
  webAccounts,
  onOpenCatalog,
  onOpenArena,
  onOpenPlugins,
  activeExtensionsCount,
  todayCostLabel,
  onResetCost,
  phoneStatus,
  onOpenSettings,
}) => {
  const [activeFolder, setActiveFolder] = useState<string>('ALL');
  const [searchOpen, setSearchOpen] = useState(false);
  const [renamingId, setRenamingId] = useState<string | null>(null);
  const [renameDraft, setRenameDraft] = useState('');
  const [folderEditId, setFolderEditId] = useState<string | null>(null);
  const [folderDraft, setFolderDraft] = useState('');
  const searchInputRef = useRef<HTMLInputElement>(null);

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
              title="Папка"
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
      <div className="aether-sidebar-actions">
        <div className="sidebar-nav-list">
          <button
            type="button"
            className="sidebar-nav-item"
            onClick={() => onNewChat(activeFolder === 'ALL' ? '' : activeFolder)}
          >
            <Plus size={14} />
            <span>Новый чат</span>
            <span className="kbd-chip">Ctrl+N</span>
          </button>
          <button
            type="button"
            className="sidebar-nav-item"
            onClick={() => {
              setSearchOpen((v) => !v);
              setTimeout(() => searchInputRef.current?.focus(), 40);
            }}
          >
            <Search size={14} />
            <span>Поиск чатов</span>
          </button>
          <button type="button" className="sidebar-nav-item" onClick={onOpenPlugins}>
            <Layers size={14} />
            <span>Плагины и скиллы</span>
            {activeExtensionsCount > 0 && <span className="mini-chip green">{activeExtensionsCount}</span>}
          </button>
          <button type="button" className="sidebar-nav-item" onClick={onOpenCatalog}>
            <Sparkles size={14} />
            <span>Все модели</span>
          </button>
          <button type="button" className="sidebar-nav-item" onClick={onOpenArena}>
            <Bot size={14} />
            <span>Арена</span>
          </button>
        </div>

        {(searchOpen || searchQuery) && (
          <div className="search-wrap" style={{ marginTop: 4 }}>
            <Search size={13} />
            <input
              ref={searchInputRef}
              className="search-input"
              placeholder="Найти чат..."
              value={searchQuery}
              onChange={(e) => onSearchChange(e.target.value)}
            />
          </div>
        )}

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
            Нет чатов — нажмите <strong>Новый чат</strong>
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
                <span>Чаты</span>
                <span>{regularConvs.length}</span>
              </div>
              {regularConvs.map(renderConvItem)}
            </div>
          </>
        )}
      </div>

      <div className="sidebar-footer">
        {isDesktop && phoneStatus.enabled && (
          <button
            type="button"
            className={`phone-pill ${phoneStatus.connected ? 'connected' : ''}`}
            onClick={() => onOpenSettings('system')}
            style={{ width: '100%', textAlign: 'left', marginBottom: 6 }}
          >
            <div style={{ display: 'flex', alignItems: 'center', gap: 7 }}>
              <span className={`status-dot ${phoneStatus.connected ? 'green' : 'amber'}`} />
              <Smartphone size={13} />
              <span style={{ fontSize: 11.5, fontWeight: 600 }}>
                iPhone Sync: {phoneStatus.connected ? 'онлайн' : 'ожидание'}
              </span>
            </div>
          </button>
        )}

        <div className="sidebar-usage-strip">
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <span>Расход</span>
            <strong className="mono">{todayCostLabel}</strong>
          </div>
          <button
            type="button"
            className="btn-icon-sm"
            title="Сбросить счётчик расходов в 0"
            onClick={onResetCost}
          >
            <RotateCcw size={11} />
          </button>
        </div>

        <button
          type="button"
          className="sidebar-foot-btn"
          style={{ width: '100%' }}
          onClick={() => onOpenSettings(isDesktop ? 'accounts' : 'keys')}
        >
          <Settings size={13} />
          <span>Настройки и Аккаунты</span>
        </button>
      </div>
    </aside>
  );
};
