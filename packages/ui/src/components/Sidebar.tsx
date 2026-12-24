import React from 'react';
import {
  Bot,
  FolderOpen,
  Globe,
  Pin,
  Plus,
  RefreshCw,
  Search,
  Settings,
  Smartphone,
  Trash2,
} from 'lucide-react';
import type {
  ConversationRecord,
  SelectableProvider,
  WebAccountProfile,
} from '@aether/ai-core';
import type { PhoneGatewayStatus, WorkspaceTreeNode } from '../desktopTypes.js';
import { WorkspaceTree } from './WorkspaceTree.js';

export type SidebarMode = 'chats' | 'files' | 'accounts';

interface SidebarProps {
  open: boolean;
  isDesktop: boolean;
  mode: SidebarMode;
  conversations: ConversationRecord[];
  activeConversationId: string | null;
  searchQuery: string;
  onSearchChange: (q: string) => void;
  onNewChat: () => void;
  onSelectChat: (id: string) => void;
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
  activeProvider: SelectableProvider;
  onSelectAccountForChat: (accountId: string) => void;
  onOpenAccountWindow: (accountId: string) => void;
  phoneStatus: PhoneGatewayStatus;
  onOpenSettings: (tab?: 'accounts' | 'keys' | 'mcp' | 'phone') => void;
}

function formatConvTag(conv: ConversationRecord, webAccounts: WebAccountProfile[]): string {
  if (conv.provider === 'auto') return 'Auto';
  if (conv.provider.startsWith('account:')) {
    const id = conv.provider.slice('account:'.length);
    const acc = webAccounts.find((a) => a.id === id);
    return acc?.label || 'Аккаунт';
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
  conversations,
  activeConversationId,
  searchQuery,
  onSearchChange,
  onNewChat,
  onSelectChat,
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
  activeProvider,
  onSelectAccountForChat,
  onOpenAccountWindow,
  phoneStatus,
  onOpenSettings,
}) => {
  const pinnedConvs = conversations.filter((c) => c.pinned);
  const regularConvs = conversations.filter((c) => !c.pinned);
  const workspaceName = workspacePath ? workspacePath.split(/[\\/]/).filter(Boolean).pop() || workspacePath : '';

  const renderConvItem = (conv: ConversationRecord) => {
    const isActive = activeConversationId === conv.id;
    return (
      <div
        key={conv.id}
        className={`conv-item ${isActive ? 'active' : ''}`}
        onClick={() => onSelectChat(conv.id)}
      >
        <div className="conv-item-main">
          <div className="conv-title-row">
            {conv.agentMode && <Bot size={12} className="conv-agent-icon" />}
            <span className="conv-title" title={conv.title}>
              {conv.title}
            </span>
          </div>
          <div className="conv-sub">{formatConvTag(conv, webAccounts)}</div>
        </div>
        <div className="conv-actions">
          <button
            type="button"
            className={`conv-action-btn ${conv.pinned ? 'pinned' : ''}`}
            title={conv.pinned ? 'Открепить' : 'Закрепить'}
            onClick={(e) => {
              e.stopPropagation();
              onTogglePinChat(conv.id, !conv.pinned);
            }}
          >
            <Pin size={12} />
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
            <Trash2 size={12} />
          </button>
        </div>
      </div>
    );
  };

  return (
    <aside className={`aether-sidebar ${open ? 'open' : 'collapsed'}`}>
      {mode === 'chats' && (
        <>
          <div className="sidebar-pane-head">
            <span className="sidebar-pane-title">ЧАТЫ</span>
            <button type="button" className="btn-icon-sm" title="Новый чат (Ctrl+N)" onClick={onNewChat}>
              <Plus size={14} />
            </button>
          </div>

          <div className="aether-sidebar-actions">
            <button type="button" className="btn-new-chat" onClick={onNewChat}>
              <Plus size={14} />
              <span>Новый чат</span>
              <span className="kbd-chip">Ctrl+N</span>
            </button>
            <div className="search-wrap">
              <Search size={13} />
              <input
                className="search-input"
                placeholder="Поиск по чатам..."
                value={searchQuery}
                onChange={(e) => onSearchChange(e.target.value)}
              />
            </div>
          </div>

          <div className="sidebar-scroll">
            {conversations.length === 0 ? (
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

      {mode === 'files' && isDesktop && (
        <>
          <div className="sidebar-pane-head">
            <span className="sidebar-pane-title">ПРОВОДНИК</span>
            <div style={{ display: 'flex', gap: 2 }}>
              {workspacePath && (
                <button type="button" className="btn-icon-sm" title="Обновить дерево файлов" onClick={onRefreshWorkspace}>
                  <RefreshCw size={13} />
                </button>
              )}
              <button type="button" className="btn-icon-sm" title="Открыть папку проекта" onClick={onPickWorkspace}>
                <FolderOpen size={13} />
              </button>
            </div>
          </div>

          {workspacePath ? (
            <>
              <div className="workspace-banner" title={workspacePath}>
                <FolderOpen size={13} color="var(--cyan)" />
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
              <FolderOpen size={22} color="var(--text-muted)" />
              <div style={{ fontSize: 12.5, color: 'var(--text-secondary)', fontWeight: 600 }}>
                Проект не открыт
              </div>
              <p style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                Откройте папку, чтобы смотреть файлы, прикреплять <code>@file</code> в чат и работать с Agent Mode.
              </p>
              <button type="button" className="btn-primary" style={{ width: '100%', fontSize: 12 }} onClick={onPickWorkspace}>
                <FolderOpen size={13} />
                Открыть папку
              </button>
            </div>
          )}
        </>
      )}

      {mode === 'accounts' && isDesktop && (
        <>
          <div className="sidebar-pane-head">
            <span className="sidebar-pane-title">АККАУНТЫ</span>
            <button
              type="button"
              className="btn-icon-sm"
              title="Добавить или настроить аккаунт"
              onClick={() => onOpenSettings('accounts')}
            >
              <Plus size={14} />
            </button>
          </div>

          <div className="sidebar-scroll" style={{ padding: '8px 10px 12px', gap: 8 }}>
            <div style={{ fontSize: 11.5, color: 'var(--text-muted)', padding: '0 2px 2px' }}>
              Выберите подписку, чтобы общаться через неё прямо в чате Aether.
            </div>
            {webAccounts.map((acc) => {
              const isCurrent = activeProvider === `account:${acc.id}`;
              return (
                <div key={acc.id} className={`account-mini-card ${isCurrent ? 'active' : ''}`}>
                  <div className="account-mini-top">
                    <div style={{ display: 'flex', alignItems: 'center', gap: 7, minWidth: 0 }}>
                      <span className={`status-dot ${acc.signedIn ? 'green' : ''}`} />
                      <span className="account-mini-name" title={acc.label}>
                        {acc.label}
                      </span>
                    </div>
                    <span className={`mini-chip ${acc.signedIn ? 'green' : ''}`}>
                      {acc.signedIn ? 'В сети' : 'Войти'}
                    </span>
                  </div>
                  <div className="account-mini-actions">
                    <button
                      type="button"
                      className={isCurrent ? 'btn-primary' : 'btn-ghost'}
                      style={{ flex: 1, padding: '4px 8px', fontSize: 11.5 }}
                      onClick={() => onSelectAccountForChat(acc.id)}
                    >
                      {isCurrent ? 'Активен в чате' : 'Выбрать в чат'}
                    </button>
                    <button
                      type="button"
                      className="btn-ghost"
                      style={{ padding: '4px 8px', fontSize: 11.5 }}
                      onClick={() => onOpenAccountWindow(acc.id)}
                      title="Открыть окно браузера для входа"
                    >
                      <Globe size={12} />
                      {acc.signedIn ? 'Окно' : 'Войти'}
                    </button>
                  </div>
                </div>
              );
            })}
            <button
              type="button"
              className="btn-ghost"
              style={{ width: '100%', padding: '7px 10px', fontSize: 12 }}
              onClick={() => onOpenSettings('accounts')}
            >
              <Plus size={13} />
              Добавить аккаунт
            </button>
          </div>
        </>
      )}

      <div className="sidebar-footer">
        {isDesktop && phoneStatus.enabled && (
          <button
            type="button"
            className={`phone-pill ${phoneStatus.connected ? 'connected' : ''}`}
            onClick={() => onOpenSettings('phone')}
            style={{ width: '100%', textAlign: 'left' }}
          >
            <div style={{ display: 'flex', alignItems: 'center', gap: 7, minWidth: 0 }}>
              <span className={`status-dot ${phoneStatus.connected ? 'green' : 'amber'}`} />
              <Smartphone size={13} />
              <span style={{ fontSize: 11.5, fontWeight: 600 }}>
                Телефон VPN: {phoneStatus.connected ? 'подключён' : 'ожидание'}
              </span>
            </div>
          </button>
        )}

        {!isDesktop && (
          <button
            type="button"
            className="btn-ghost"
            style={{ width: '100%', justifyContent: 'flex-start', padding: '7px 10px' }}
            onClick={() => onOpenSettings('keys')}
          >
            <Settings size={14} />
            Настройки API
          </button>
        )}
      </div>
    </aside>
  );
};
