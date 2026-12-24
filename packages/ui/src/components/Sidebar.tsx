import React from 'react';
import {
  Globe,
  Plus,
  Search,
  Settings,
  Smartphone,
  Sparkles,
  Trash2,
} from 'lucide-react';
import type { ConversationRecord, WebAccountProfile } from '@aether/ai-core';
import type { PhoneGatewayStatus } from '../desktopTypes.js';

interface SidebarProps {
  open: boolean;
  isDesktop: boolean;
  conversations: ConversationRecord[];
  activeView: { kind: 'chat'; id: string | null } | { kind: 'account'; id: string };
  searchQuery: string;
  onSearchChange: (q: string) => void;
  onNewChat: () => void;
  onSelectChat: (id: string) => void;
  onDeleteChat: (id: string) => void;
  webAccounts: WebAccountProfile[];
  onSelectAccount: (id: string) => void;
  onAddAccount: () => void;
  phoneStatus: PhoneGatewayStatus;
  onTogglePhoneGateway: () => void;
  onOpenSettings: (tab?: 'keys' | 'phone' | 'mcp') => void;
}

export const Sidebar: React.FC<SidebarProps> = ({
  open,
  isDesktop,
  conversations,
  activeView,
  searchQuery,
  onSearchChange,
  onNewChat,
  onSelectChat,
  onDeleteChat,
  webAccounts,
  onSelectAccount,
  onAddAccount,
  phoneStatus,
  onTogglePhoneGateway,
  onOpenSettings,
}) => {
  return (
    <aside className={`aether-sidebar ${open ? 'open' : ''}`}>
      <div className="aether-brand">
        <div className="aether-brand-left">
          <div className="aether-logo">
            <Sparkles size={16} />
          </div>
          <div>
            <div className="aether-brand-title">Aether</div>
            <div className="aether-brand-sub">{isDesktop ? 'Desktop AI Hub' : 'iPhone Gateway UI'}</div>
          </div>
        </div>
        <button type="button" className="btn-icon" title="Настройки" onClick={() => onOpenSettings('keys')}>
          <Settings size={16} />
        </button>
      </div>

      <div className="aether-sidebar-actions">
        <button type="button" className="btn-primary" onClick={onNewChat}>
          <Plus size={15} />
          Новый чат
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
        <div>
          <div className="sidebar-section-label">
            <span>API-чаты</span>
            <span>{conversations.length}</span>
          </div>
          {conversations.length === 0 ? (
            <div style={{ padding: '6px 8px', fontSize: 12, color: 'var(--text-muted)' }}>
              Нет диалогов
            </div>
          ) : (
            conversations.map((conv) => {
              const isActive = activeView.kind === 'chat' && activeView.id === conv.id;
              return (
                <div
                  key={conv.id}
                  className={`conv-item ${isActive ? 'active' : ''}`}
                  onClick={() => onSelectChat(conv.id)}
                >
                  <span className="conv-title" title={conv.title}>
                    {conv.agentMode ? '🤖 ' : ''}
                    {conv.title}
                  </span>
                  <button
                    type="button"
                    className="conv-del"
                    title="Удалить чат"
                    onClick={(e) => {
                      e.stopPropagation();
                      onDeleteChat(conv.id);
                    }}
                  >
                    <Trash2 size={13} />
                  </button>
                </div>
              );
            })
          )}
        </div>

        <div>
          <div className="sidebar-section-label">
            <span>Подписки / Аккаунты</span>
            {isDesktop && (
              <button type="button" className="btn-icon" style={{ width: 22, height: 22 }} title="Добавить аккаунт" onClick={onAddAccount}>
                <Plus size={13} />
              </button>
            )}
          </div>
          {webAccounts.map((acc) => {
            const isActive = activeView.kind === 'account' && activeView.id === acc.id;
            return (
              <div
                key={acc.id}
                className={`conv-item ${isActive ? 'active' : ''}`}
                onClick={() => onSelectAccount(acc.id)}
              >
                <Globe size={13} style={{ flexShrink: 0, color: 'var(--cyan)' }} />
                <span className="conv-title">{acc.label}</span>
              </div>
            );
          })}
        </div>
      </div>

      <div className="sidebar-footer">
        <div className={`phone-pill ${phoneStatus.connected && phoneStatus.enabled ? 'connected' : ''}`}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 7, minWidth: 0 }}>
            <span className={`status-dot ${phoneStatus.connected && phoneStatus.enabled ? 'green' : phoneStatus.enabled ? 'amber' : ''}`} />
            <Smartphone size={14} style={{ flexShrink: 0 }} />
            <div style={{ minWidth: 0 }}>
              <div style={{ fontWeight: 600, fontSize: 12, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                {isDesktop ? 'Через телефон' : 'iPhone шлюз'}
              </div>
              <div style={{ fontSize: 10.5, color: 'var(--text-muted)' }}>
                {phoneStatus.host}:{phoneStatus.proxyPort}
              </div>
            </div>
          </div>
          {isDesktop ? (
            <button
              type="button"
              className="btn-ghost"
              style={{ padding: '4px 8px', fontSize: 11 }}
              onClick={onTogglePhoneGateway}
            >
              {phoneStatus.enabled ? 'Вкл' : 'Выкл'}
            </button>
          ) : (
            <button
              type="button"
              className="btn-ghost"
              style={{ padding: '4px 8px', fontSize: 11 }}
              onClick={() => onOpenSettings('keys')}
            >
              Ключи
            </button>
          )}
        </div>
      </div>
    </aside>
  );
};
