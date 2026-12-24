import React, { useEffect, useMemo, useState } from 'react';
import {
  Bot,
  FolderOpen,
  Globe,
  Plus,
  Search,
  Settings,
  Sparkles,
  Terminal,
} from 'lucide-react';
import type { ConversationRecord, SelectableProvider, WebAccountProfile } from '@aether/ai-core';

export interface PaletteAction {
  id: string;
  group: string;
  label: string;
  hint?: string;
  icon: React.ReactNode;
  run: () => void;
}

interface CommandPaletteProps {
  open: boolean;
  isDesktop: boolean;
  conversations: ConversationRecord[];
  webAccounts: WebAccountProfile[];
  onClose: () => void;
  onNewChat: () => void;
  onSelectChat: (id: string) => void;
  onSelectProvider: (p: SelectableProvider, model?: string) => void;
  onPickWorkspace: () => void;
  onToggleAgentMode: () => void;
  onToggleInspector: () => void;
  onOpenSettings: (tab: 'accounts' | 'keys' | 'mcp' | 'phone') => void;
}

export const CommandPalette: React.FC<CommandPaletteProps> = ({
  open,
  isDesktop,
  conversations,
  webAccounts,
  onClose,
  onNewChat,
  onSelectChat,
  onSelectProvider,
  onPickWorkspace,
  onToggleAgentMode,
  onToggleInspector,
  onOpenSettings,
}) => {
  const [query, setQuery] = useState('');
  const [activeIdx, setActiveIdx] = useState(0);

  useEffect(() => {
    if (open) {
      setQuery('');
      setActiveIdx(0);
    }
  }, [open]);

  const actions = useMemo<PaletteAction[]>(() => {
    const base: PaletteAction[] = [
      {
        id: 'new_chat',
        group: 'Команды',
        label: 'Новый чат',
        hint: 'Ctrl+N',
        icon: <Plus size={14} />,
        run: onNewChat,
      },
      {
        id: 'open_settings_keys',
        group: 'Настройки',
        label: 'Настройки: Ключи API',
        icon: <Settings size={14} />,
        run: () => onOpenSettings('keys'),
      },
    ];

    if (isDesktop) {
      base.push(
        {
          id: 'open_settings_accounts',
          group: 'Настройки',
          label: 'Настройки: Аккаунты (ChatGPT / Gemini / Claude)',
          icon: <Globe size={14} />,
          run: () => onOpenSettings('accounts'),
        },
        {
          id: 'pick_folder',
          group: 'Workspace',
          label: 'Открыть папку проекта (Workspace)',
          icon: <FolderOpen size={14} />,
          run: onPickWorkspace,
        },
        {
          id: 'toggle_agent',
          group: 'Workspace',
          label: 'Переключить Agent Mode (файлы + терминал + MCP)',
          icon: <Bot size={14} />,
          run: onToggleAgentMode,
        },
        {
          id: 'toggle_inspector',
          group: 'Workspace',
          label: 'Показать / скрыть панель кода и терминала',
          hint: 'Ctrl+J',
          icon: <Terminal size={14} />,
          run: onToggleInspector,
        },
        {
          id: 'open_settings_mcp',
          group: 'Настройки',
          label: 'Настройки: MCP-серверы',
          icon: <Settings size={14} />,
          run: () => onOpenSettings('mcp'),
        }
      );

      for (const acc of webAccounts) {
        base.push({
          id: `acc_${acc.id}`,
          group: 'Переключить на аккаунт',
          label: acc.label,
          hint: acc.signedIn ? 'В сети' : 'Войти',
          icon: <Globe size={14} color={acc.signedIn ? 'var(--green)' : undefined} />,
          run: () => onSelectProvider(`account:${acc.id}`, ''),
        });
      }
    }

    for (const conv of conversations.slice(0, 12)) {
      base.push({
        id: `conv_${conv.id}`,
        group: 'Чаты',
        label: conv.title,
        hint: conv.model || conv.provider,
        icon: <Sparkles size={13} />,
        run: () => onSelectChat(conv.id),
      });
    }

    const q = query.trim().toLowerCase();
    if (!q) return base;
    return base.filter(
      (a) =>
        a.label.toLowerCase().includes(q) ||
        a.group.toLowerCase().includes(q) ||
        (a.hint || '').toLowerCase().includes(q)
    );
  }, [
    isDesktop,
    conversations,
    webAccounts,
    query,
    onNewChat,
    onSelectChat,
    onSelectProvider,
    onPickWorkspace,
    onToggleAgentMode,
    onToggleInspector,
    onOpenSettings,
  ]);

  if (!open) return null;

  return (
    <div className="modal-backdrop" style={{ alignItems: 'flex-start', paddingTop: '11vh' }} onClick={onClose}>
      <div className="palette-card" onClick={(e) => e.stopPropagation()}>
        <div className="palette-input-row">
          <Search size={15} color="var(--text-muted)" />
          <input
            autoFocus
            placeholder="Введите команду, имя чата или модель..."
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setActiveIdx(0);
            }}
            onKeyDown={(e) => {
              if (e.key === 'Escape') onClose();
              else if (e.key === 'ArrowDown') {
                e.preventDefault();
                setActiveIdx((i) => Math.min(actions.length - 1, i + 1));
              } else if (e.key === 'ArrowUp') {
                e.preventDefault();
                setActiveIdx((i) => Math.max(0, i - 1));
              } else if (e.key === 'Enter' && actions[activeIdx]) {
                e.preventDefault();
                actions[activeIdx].run();
                onClose();
              }
            }}
          />
          <span className="kbd-chip">ESC</span>
        </div>

        <div className="palette-list">
          {actions.length === 0 ? (
            <div style={{ padding: 20, textAlign: 'center', fontSize: 12.5, color: 'var(--text-muted)' }}>
              Ничего не найдено
            </div>
          ) : (
            actions.map((item, idx) => (
              <button
                key={item.id}
                type="button"
                className={`palette-item ${idx === activeIdx ? 'active' : ''}`}
                onMouseEnter={() => setActiveIdx(idx)}
                onClick={() => {
                  item.run();
                  onClose();
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: 9, minWidth: 0 }}>
                  {item.icon}
                  <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                    {item.label}
                  </span>
                </div>
                <span style={{ fontSize: 11, color: 'var(--text-muted)', flexShrink: 0 }}>
                  {item.hint || item.group}
                </span>
              </button>
            ))
          )}
        </div>
      </div>
    </div>
  );
};
