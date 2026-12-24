import React from 'react';
import {
  Plus,
  Search,
  Settings,
  Smartphone,
  Sparkles,
  Trash2,
} from 'lucide-react';
import type { ConversationRecord } from '@aether/ai-core';
import type { PhoneGatewayStatus } from '../desktopTypes.js';

interface SidebarProps {
  open: boolean;
  isDesktop: boolean;
  conversations: ConversationRecord[];
  activeConversationId: string | null;
  searchQuery: string;
  onSearchChange: (q: string) => void;
  onNewChat: () => void;
  onSelectChat: (id: string) => void;
  onDeleteChat: (id: string) => void;
  phoneStatus: PhoneGatewayStatus;
  onOpenSettings: (tab?: 'accounts' | 'keys' | 'mcp' | 'phone') => void;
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
  onDeleteChat,
  phoneStatus,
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
            <div className="aether-brand-sub">{isDesktop ? 'Universal AI' : 'Web UI'}</div>
          </div>
        </div>
        <button type="button" className="btn-icon" title="Настройки" onClick={() => onOpenSettings(isDesktop ? 'accounts' : 'keys')}>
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
            <span>Чаты</span>
            <span>{conversations.length}</span>
          </div>
          {conversations.length === 0 ? (
            <div style={{ padding: '8px', fontSize: 12, color: 'var(--text-muted)' }}>
              Начните новый диалог
            </div>
          ) : (
            conversations.map((conv) => {
              const isActive = activeConversationId === conv.id;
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
      </div>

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
              <span style={{ fontSize: 12, fontWeight: 600 }}>
                Телефон: {phoneStatus.connected ? 'подключён' : 'ожидание'}
              </span>
            </div>
          </button>
        )}

        <button
          type="button"
          className="btn-ghost"
          style={{ width: '100%', justifyContent: 'flex-start', padding: '8px 10px' }}
          onClick={() => onOpenSettings(isDesktop ? 'accounts' : 'keys')}
        >
          <Settings size={14} />
          Настройки: Аккаунты и API
        </button>
      </div>
    </aside>
  );
};
