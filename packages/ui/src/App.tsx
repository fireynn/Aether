import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  Bot,
  Check,
  FolderOpen,
  Globe,
  Lock,
  MessageSquare,
  PanelLeft,
  PanelRight,
  Plus,
  Search,
  Settings,
  Smartphone,
  Sparkles,
  Terminal,
  X,
  Zap,
} from 'lucide-react';
import {
  DEFAULT_APP_PREFERENCES,
  type AIModelInfo,
  type AppPreferences,
  type ChatMessageRecord,
  type ConversationRecord,
  type GatewayConfigPayload,
  type ImageAttachment,
  type ProviderId,
  type SelectableProvider,
  type ToolCallRecord,
  type WebAccountProfile,
} from '@aether/ai-core';
import { createDesktopBridge } from './adapters/desktopBridge.js';
import { createWebBridge } from './adapters/webBridge.js';
import type {
  AgentApprovalRequest,
  McpServerStatus,
  PhoneGatewayStatus,
  WorkspaceTreeNode,
} from './desktopTypes.js';
import { Sidebar, type SidebarMode } from './components/Sidebar.js';
import { MessageBubble } from './components/MessageBubble.js';
import { Composer } from './components/Composer.js';
import { SettingsModal, type SettingsTabId } from './components/SettingsModal.js';
import { CommandPalette } from './components/CommandPalette.js';
import { InspectorPanel } from './components/InspectorPanel.js';
import { ModelPickerPopover } from './components/ModelPickerPopover.js';

const AetherGlyph: React.FC<{ size?: number }> = ({ size = 18 }) => (
  <svg width={size} height={size} viewBox="0 0 64 64" fill="none" aria-hidden="true">
    <rect x="3" y="3" width="58" height="58" rx="14" fill="#141418" stroke="rgba(255,255,255,0.22)" strokeWidth="2.5" />
    <circle cx="32" cy="32" r="14" stroke="#e4e4e7" strokeWidth="2.4" />
    <circle cx="32" cy="32" r="5" fill="#fafafa" />
  </svg>
);

const APPROVAL_LABELS: Record<'ask' | 'safe' | 'auto', string> = {
  ask: 'Спрашивать',
  safe: 'Авто-чтение',
  auto: 'Полный авто',
};

const APPROVAL_NEXT: Record<'ask' | 'safe' | 'auto', 'ask' | 'safe' | 'auto'> = {
  ask: 'safe',
  safe: 'auto',
  auto: 'ask',
};

export const App: React.FC = () => {
  const bridge = useMemo(
    () => (window.aetherDesktop ? createDesktopBridge(window.aetherDesktop) : createWebBridge()),
    []
  );

  const [sidebarOpen, setSidebarOpen] = useState<boolean>(() =>
    typeof window !== 'undefined' ? window.innerWidth > 860 : true
  );
  const [sidebarMode, setSidebarMode] = useState<SidebarMode>('chats');
  const [inspectorOpen, setInspectorOpen] = useState<boolean>(() =>
    typeof window !== 'undefined' ? Boolean(window.aetherDesktop) && window.innerWidth >= 1180 : false
  );
  const [inspectorTab, setInspectorTab] = useState<'inspector' | 'code' | 'terminal'>('inspector');
  const [paletteOpen, setPaletteOpen] = useState(false);

  const [pinLocked, setPinLocked] = useState(false);
  const [pinAttempt, setPinAttempt] = useState('');

  const [config, setConfig] = useState<GatewayConfigPayload | null>(null);
  const [preferences, setPreferences] = useState<AppPreferences>(DEFAULT_APP_PREFERENCES);
  const [modelsByProvider, setModelsByProvider] = useState<Record<string, AIModelInfo[]>>({});
  const [loadingModels, setLoadingModels] = useState(false);

  const [conversations, setConversations] = useState<ConversationRecord[]>([]);
  const [searchQuery, setSearchQuery] = useState('');
  const [activeConversationId, setActiveConversationId] = useState<string | null>(null);
  const [messages, setMessages] = useState<ChatMessageRecord[]>([]);
  const [streamingMessageId, setStreamingMessageId] = useState<string | null>(null);

  const [provider, setProvider] = useState<SelectableProvider>('auto');
  const [model, setModel] = useState<string>('');
  const [agentMode, setAgentMode] = useState(true);
  const [workspacePath, setWorkspacePath] = useState('');
  const [workspaceTree, setWorkspaceTree] = useState<WorkspaceTreeNode[]>([]);
  const [openFilePath, setOpenFilePath] = useState<string | null>(null);
  const [openFileContent, setOpenFileContent] = useState('');
  const [openFileDirty, setOpenFileDirty] = useState(false);
  const [attachedFiles, setAttachedFiles] = useState<string[]>([]);

  const [approvalPolicy, setApprovalPolicy] = useState<'ask' | 'safe' | 'auto'>('safe');
  const [pendingApproval, setPendingApproval] = useState<AgentApprovalRequest | null>(null);
  const [accountAttention, setAccountAttention] = useState<{ accountId: string; message: string } | null>(null);

  const [webAccounts, setWebAccounts] = useState<WebAccountProfile[]>([]);
  const [mcpServers, setMcpServers] = useState<McpServerStatus[]>([]);
  const [phoneStatus, setPhoneStatus] = useState<PhoneGatewayStatus>({
    enabled: false,
    connected: false,
    host: '172.20.10.1',
    apiPort: 8080,
    proxyPort: 8081,
    discoveredDevices: [],
  });

  const [settingsOpen, setSettingsOpen] = useState(false);
  const [settingsTab, setSettingsTab] = useState<SettingsTabId>('accounts');
  const chatEndRef = useRef<HTMLDivElement>(null);

  const hydrateConfig = useCallback((cfg: GatewayConfigPayload) => {
    setConfig(cfg);
    setModelsByProvider((prev) => {
      const next = { ...prev };
      for (const pid of cfg.providerOrder) {
        if (!next[pid] || next[pid].length === 0) {
          next[pid] = cfg.providers[pid]?.models ?? [];
        }
      }
      return next;
    });
  }, []);

  const loadWorkspaceTree = useCallback(
    async (root: string) => {
      if (!bridge.isDesktop || !root) {
        setWorkspaceTree([]);
        return;
      }
      try {
        const tree = await bridge.readWorkspaceTree(root);
        setWorkspaceTree(tree);
      } catch {
        setWorkspaceTree([]);
      }
    },
    [bridge]
  );

  const bootstrap = useCallback(async () => {
    try {
      const cfg = await bridge.getConfig();
      setPinLocked(false);
      hydrateConfig(cfg);

      const [convs, accs, phone, prefs] = await Promise.all([
        bridge.listConversations(),
        bridge.listWebAccounts(),
        bridge.getPhoneStatus(),
        bridge.getPreferences(),
      ]);
      setConversations(convs);
      setWebAccounts(accs);
      setPhoneStatus(phone);
      setPreferences(prefs);

      if (bridge.isDesktop) {
        void bridge
          .getMcpConfig()
          .then((res) => setMcpServers(res.servers))
          .catch(() => {});
      }

      const signedAccount = bridge.isDesktop ? accs.find((a) => a.signedIn) : undefined;
      const configuredApis = cfg.providerOrder.filter((p) => Boolean(cfg.providers[p]?.configured));

      if (convs[0]) {
        setActiveConversationId(convs[0].id);
        setProvider(convs[0].provider);
        setModel(convs[0].model);
        setAgentMode(Boolean(convs[0].agentMode));
        setWorkspacePath(convs[0].workspacePath || '');
      } else if (signedAccount) {
        setProvider(`account:${signedAccount.id}`);
        setModel('');
      } else if (configuredApis.length === 1) {
        const only = configuredApis[0];
        setProvider(only);
        setModel(cfg.providers[only]?.defaultModel || '');
      } else if (configuredApis.length >= 2) {
        setProvider('auto');
        setModel('');
      } else if (bridge.isDesktop && accs[0]) {
        setProvider(`account:${accs[0].id}`);
        setModel('');
      } else {
        setProvider('auto');
        setModel('');
      }
    } catch (err) {
      if (err instanceof Error && err.message === 'PIN_REQUIRED') {
        setPinLocked(true);
      }
    }
  }, [bridge, hydrateConfig]);

  useEffect(() => {
    void bootstrap();
  }, [bootstrap]);

  useEffect(() => {
    void loadWorkspaceTree(workspacePath);
  }, [workspacePath, loadWorkspaceTree]);

  useEffect(() => {
    const timer = setTimeout(() => {
      void bridge.listConversations(searchQuery).then(setConversations).catch(() => {});
    }, 150);
    return () => clearTimeout(timer);
  }, [bridge, searchQuery]);

  useEffect(() => {
    if (!activeConversationId) {
      setMessages([]);
      return;
    }
    void bridge.listMessages(activeConversationId).then(setMessages).catch(() => {});
  }, [bridge, activeConversationId]);

  useEffect(() => {
    const offStream = bridge.onStreamEvent((ev) => {
      if (ev.conversationId !== activeConversationId) return;
      if (ev.type === 'token' && ev.delta) {
        setMessages((prev) =>
          prev.map((m) => (m.id === ev.messageId ? { ...m, content: m.content + ev.delta } : m))
        );
      } else if (ev.type === 'reasoning' && ev.delta) {
        setMessages((prev) =>
          prev.map((m) =>
            m.id === ev.messageId ? { ...m, reasoning: (m.reasoning || '') + ev.delta } : m
          )
        );
      } else if (ev.type === 'meta') {
        setMessages((prev) =>
          prev.map((m) =>
            m.id === ev.messageId
              ? { ...m, provider: ev.provider || m.provider, model: ev.model || m.model }
              : m
          )
        );
      } else if ((ev.type === 'tool_call' || ev.type === 'tool_update') && ev.toolCall) {
        const incoming = ev.toolCall;
        setMessages((prev) =>
          prev.map((m) => {
            if (m.id !== ev.messageId) return m;
            const list = [...(m.toolCalls || [])];
            const idx = list.findIndex((t) => t.id === incoming.id);
            if (idx === -1) list.push(incoming);
            else list[idx] = incoming;
            return { ...m, toolCalls: list };
          })
        );
      } else if (ev.type === 'done' || ev.type === 'error') {
        setStreamingMessageId(null);
        void bridge.listConversations(searchQuery).then(setConversations).catch(() => {});
        if (workspacePath && bridge.isDesktop) {
          void loadWorkspaceTree(workspacePath);
        }
        if (ev.type === 'error' && ev.error) {
          if (ev.error.startsWith('ACCOUNT_ATTENTION:')) {
            const parts = ev.error.split(':');
            const accountId = parts[1] || '';
            const cleanMessage = parts.slice(2).join(':') || ev.error;
            setAccountAttention({ accountId, message: cleanMessage });
            setMessages((prev) =>
              prev.map((m) => (m.id === ev.messageId && !m.content ? { ...m, content: cleanMessage } : m))
            );
          } else {
            setMessages((prev) =>
              prev.map((m) =>
                m.id === ev.messageId && !m.content ? { ...m, content: `Ошибка: ${ev.error}` } : m
              )
            );
          }
        }
      }
    });

    const offApproval = bridge.onToolApprovalRequest((req) => {
      setPendingApproval(req);
    });

    const offPhone = bridge.onPhoneStatusChange((st) => {
      setPhoneStatus(st);
    });

    return () => {
      offStream();
      offApproval();
      offPhone();
    };
  }, [bridge, activeConversationId, searchQuery, workspacePath, loadWorkspaceTree]);

  useEffect(() => {
    chatEndRef.current?.scrollIntoView({ behavior: 'smooth', block: 'end' });
  }, [messages.length, streamingMessageId]);

  const refreshModelsFor = useCallback(
    async (pid: ProviderId) => {
      setLoadingModels(true);
      try {
        const res = await bridge.fetchModels(pid);
        if (res.models.length > 0) {
          setModelsByProvider((prev) => ({ ...prev, [pid]: res.models }));
        }
      } catch {
        // fallback already loaded
      } finally {
        setLoadingModels(false);
      }
    },
    [bridge]
  );

  const handleSelectProviderAndModel = useCallback(
    (nextProvider: SelectableProvider, nextModel: string) => {
      setAccountAttention(null);
      setProvider(nextProvider);

      if (nextProvider === 'auto') {
        setModel('');
        if (activeConversationId) {
          void bridge.updateConversation(activeConversationId, { provider: 'auto', model: '' });
        }
        return;
      }

      if (nextProvider.startsWith('account:')) {
        setModel(nextModel);
        if (activeConversationId) {
          void bridge.updateConversation(activeConversationId, { provider: nextProvider, model: nextModel });
        }
        return;
      }

      const pid = nextProvider as ProviderId;
      const resolvedModel =
        nextModel ||
        modelsByProvider[pid]?.[0]?.id ||
        config?.providers[pid]?.defaultModel ||
        '';
      setModel(resolvedModel);
      if (activeConversationId) {
        void bridge.updateConversation(activeConversationId, {
          provider: pid,
          model: resolvedModel,
        });
      }
    },
    [activeConversationId, bridge, config, modelsByProvider]
  );

  const handleNewChat = useCallback(async () => {
    const conv = await bridge.createConversation({
      title: 'Новый чат',
      provider,
      model,
      agentMode: bridge.isDesktop ? agentMode : false,
      workspacePath,
    });
    setConversations((prev) => [conv, ...prev]);
    setActiveConversationId(conv.id);
    setMessages([]);
    setAccountAttention(null);
    setAttachedFiles([]);
    if (typeof window !== 'undefined' && window.innerWidth <= 860) {
      setSidebarOpen(false);
    }
  }, [bridge, provider, model, agentMode, workspacePath]);

  const handlePickWorkspace = useCallback(async () => {
    const folder = await bridge.pickWorkspaceFolder();
    if (!folder) return;
    setWorkspacePath(folder);
    setOpenFilePath(null);
    setOpenFileContent('');
    setOpenFileDirty(false);
    setAttachedFiles([]);
    setSidebarMode('files');
    setSidebarOpen(true);
    if (activeConversationId) {
      void bridge.updateConversation(activeConversationId, { workspacePath: folder });
    }
  }, [bridge, activeConversationId]);

  const handleToggleAgentMode = useCallback(() => {
    setAgentMode((prev) => {
      const next = !prev;
      if (activeConversationId) {
        void bridge.updateConversation(activeConversationId, { agentMode: next });
      }
      return next;
    });
  }, [bridge, activeConversationId]);

  const handleToggleTool = useCallback(
    async (toolName: string, enabled: boolean) => {
      const nextPrefs: AppPreferences = {
        ...preferences,
        enabledTools: { ...preferences.enabledTools, [toolName]: enabled },
      };
      setPreferences(nextPrefs);
      const saved = await bridge.savePreferences(nextPrefs);
      setPreferences(saved);
    },
    [bridge, preferences]
  );

  // Global IDE keyboard shortcuts
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (!(e.ctrlKey || e.metaKey)) return;
      const key = e.key.toLowerCase();
      if (key === 'k') {
        e.preventDefault();
        setPaletteOpen((v) => !v);
      } else if (key === 'b') {
        e.preventDefault();
        setSidebarOpen((v) => !v);
      } else if (key === 'j' && bridge.isDesktop) {
        e.preventDefault();
        setInspectorOpen((v) => !v);
      } else if (key === 'n') {
        e.preventDefault();
        void handleNewChat();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [bridge.isDesktop, handleNewChat]);

  const handleSelectChat = (id: string) => {
    const conv = conversations.find((c) => c.id === id);
    setActiveConversationId(id);
    setAccountAttention(null);
    if (conv) {
      setProvider(conv.provider);
      setModel(conv.model);
      setAgentMode(Boolean(conv.agentMode));
      setWorkspacePath(conv.workspacePath || '');
    }
    if (typeof window !== 'undefined' && window.innerWidth <= 860) {
      setSidebarOpen(false);
    }
  };

  const handleTogglePinChat = async (id: string, pinned: boolean) => {
    await bridge.updateConversation(id, { pinned });
    const refreshed = await bridge.listConversations(searchQuery);
    setConversations(refreshed);
  };

  const handleDeleteChat = async (id: string) => {
    await bridge.deleteConversation(id);
    const next = conversations.filter((c) => c.id !== id);
    setConversations(next);
    if (activeConversationId === id) {
      setActiveConversationId(next[0]?.id ?? null);
    }
  };

  const handleOpenFile = async (relativePath: string) => {
    if (!workspacePath) return;
    try {
      const content = await bridge.readWorkspaceFile(workspacePath, relativePath);
      setOpenFilePath(relativePath);
      setOpenFileContent(content);
      setOpenFileDirty(false);
      setInspectorTab('code');
      setInspectorOpen(true);
    } catch {
      // ignore unreadable binary files
    }
  };

  const handleSaveOpenFile = async () => {
    if (!workspacePath || !openFilePath) return;
    const res = await bridge.writeWorkspaceFile(workspacePath, openFilePath, openFileContent);
    if (res.ok) setOpenFileDirty(false);
  };

  const handleAttachFile = (relativePath: string) => {
    setAttachedFiles((prev) => (prev.includes(relativePath) ? prev : [...prev, relativePath]));
  };

  const handleSend = async (text: string, images: ImageAttachment[]) => {
    setAccountAttention(null);

    let fullContent = text;
    if (attachedFiles.length > 0 && workspacePath && bridge.isDesktop) {
      const fileSections: string[] = [];
      for (const rel of attachedFiles) {
        try {
          const raw = await bridge.readWorkspaceFile(workspacePath, rel);
          const clipped = raw.length > 32_000 ? `${raw.slice(0, 32_000)}\n... (обрезано)` : raw;
          fileSections.push(`\n\n---\n[Контекст файла: ${rel}]\n\`\`\`\n${clipped}\n\`\`\``);
        } catch {
          fileSections.push(`\n\n---\n[Контекст файла: ${rel}]\n(не удалось прочитать файл)`);
        }
      }
      fullContent = `${text || 'Проанализируй прикреплённые файлы.'}${fileSections.join('')}`;
      setAttachedFiles([]);
    }

    let convId: string;
    if (activeConversationId) {
      convId = activeConversationId;
    } else {
      const conv = await bridge.createConversation({
        title: (text || attachedFiles[0] || 'Скриншот задачи').slice(0, 48),
        provider,
        model,
        agentMode: bridge.isDesktop ? agentMode : false,
        workspacePath,
      });
      convId = conv.id;
      setConversations((prev) => [conv, ...prev]);
      setActiveConversationId(conv.id);
    }

    const effectiveAgent = bridge.isDesktop && agentMode;
    const res = await bridge.sendMessage({
      conversationId: convId,
      content: fullContent,
      images,
      provider,
      model,
      agentMode: effectiveAgent,
      approvalPolicy,
    });

    setStreamingMessageId(res.assistantMessageId);
    const freshMessages = await bridge.listMessages(convId);
    setMessages(freshMessages);
  };

  const handleRegenerate = async () => {
    if (!activeConversationId || streamingMessageId || messages.length < 2) return;
    const lastMsg = messages[messages.length - 1];
    if (lastMsg.role !== 'assistant') return;
    let lastUser: ChatMessageRecord | null = null;
    for (let i = messages.length - 2; i >= 0; i--) {
      if (messages[i].role === 'user') {
        lastUser = messages[i];
        break;
      }
    }
    if (!lastUser) return;

    await bridge.deleteMessage(lastMsg.id);
    await bridge.deleteMessage(lastUser.id);
    const res = await bridge.sendMessage({
      conversationId: activeConversationId,
      content: lastUser.content,
      images: lastUser.images || [],
      provider,
      model,
      agentMode: bridge.isDesktop && agentMode,
      approvalPolicy,
    });
    setStreamingMessageId(res.assistantMessageId);
    const freshMessages = await bridge.listMessages(activeConversationId);
    setMessages(freshMessages);
  };

  const handleActivitySelect = (nextMode: SidebarMode) => {
    if (sidebarOpen && sidebarMode === nextMode) {
      setSidebarOpen(false);
    } else {
      setSidebarMode(nextMode);
      setSidebarOpen(true);
    }
  };

  const allToolCalls = useMemo<ToolCallRecord[]>(() => {
    const out: ToolCallRecord[] = [];
    for (const msg of messages) {
      if (msg.toolCalls?.length) out.push(...msg.toolCalls);
    }
    return out;
  }, [messages]);

  const estimatedTokens = useMemo(() => {
    const chars = messages.reduce((sum, m) => sum + (m.content?.length || 0) + (m.reasoning?.length || 0), 0);
    return Math.round(chars / 3.6);
  }, [messages]);

  const activeConversation = useMemo(
    () => conversations.find((c) => c.id === activeConversationId) || null,
    [conversations, activeConversationId]
  );

  const activeModelSummary = useMemo(() => {
    if (provider === 'auto') return 'Auto API';
    if (provider.startsWith('account:')) {
      const id = provider.slice('account:'.length);
      const base = webAccounts.find((a) => a.id === id)?.label || 'Аккаунт';
      return model ? `${base} · ${model}` : base;
    }
    const info = config?.providers[provider as ProviderId];
    if (!info?.configured) return 'Нет модели';
    const shortM = model ? (model.includes('/') ? model.split('/').pop() : model) : info.defaultModel;
    return `${info.name} · ${shortM}`;
  }, [provider, model, webAccounts, config]);

  // Quick-switch pills ONLY for actually ready accounts & configured APIs (zero clutter!)
  const quickSwitchItems = useMemo(() => {
    const list: Array<{ key: string; label: string; provider: SelectableProvider; model: string }> = [];
    if (bridge.isDesktop) {
      for (const acc of webAccounts.filter((a) => a.signedIn)) {
        list.push({
          key: `acc:${acc.id}`,
          label: acc.label.replace(/\s*\(Аккаунт.*\)$/i, ''),
          provider: `account:${acc.id}`,
          model: '',
        });
      }
    }
    if (config) {
      for (const pid of config.providerOrder) {
        const info = config.providers[pid];
        if (!info?.configured) continue;
        list.push({
          key: `api:${pid}`,
          label: info.name,
          provider: pid,
          model: info.defaultModel,
        });
      }
    }
    return list.slice(0, 5);
  }, [bridge.isDesktop, webAccounts, config]);

  const workspaceShort = workspacePath ? workspacePath.split(/[\\/]/).filter(Boolean).pop() || workspacePath : '';
  const connectedMcpTools = mcpServers.reduce((acc, s) => acc + (s.connected ? s.toolCount : 0), 0);
  const activeAccountObj = provider.startsWith('account:')
    ? webAccounts.find((a) => a.id === provider.slice('account:'.length)) || null
    : null;

  if (pinLocked) {
    return (
      <div className="modal-backdrop">
        <div className="modal-card" style={{ maxWidth: 380, padding: 20, gap: 14 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <Lock size={17} />
            <strong>Вход в Aether</strong>
          </div>
          <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>
            Введите PIN-код для доступа к серверу.
          </p>
          <input
            type="password"
            placeholder="PIN-код..."
            value={pinAttempt}
            onChange={(e) => setPinAttempt(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                bridge.setPin(pinAttempt);
                void bootstrap();
              }
            }}
            style={{ padding: '9px 12px' }}
          />
          <button
            type="button"
            className="btn-primary"
            onClick={() => {
              bridge.setPin(pinAttempt);
              void bootstrap();
            }}
          >
            Разблокировать
          </button>
        </div>
      </div>
    );
  }

  return (
    <div className={`ide-root font-${preferences.fontSize} ${bridge.isDesktop ? 'desktop-shell' : 'web-shell'}`}>
      {/* Custom Frameless Monochrome Titlebar */}
      <header className="ide-titlebar">
        <div className="titlebar-left">
          {!bridge.isDesktop && (
            <button
              type="button"
              className="titlebar-icon-btn"
              onClick={() => setSidebarOpen((v) => !v)}
              title="Меню чатов"
            >
              <PanelLeft size={15} />
            </button>
          )}

          <div className="titlebar-brand">
            <AetherGlyph size={18} />
            <span className="titlebar-brand-name">Aether</span>
          </div>

          {bridge.isDesktop && (
            <>
              <button
                type="button"
                className="titlebar-pill-btn"
                onClick={() => void handlePickWorkspace()}
                title={workspacePath || 'Выбрать рабочую папку проекта'}
              >
                <FolderOpen size={11} />
                <span>{workspaceShort ? `Workspace: ${workspaceShort}` : 'Workspace: Выбрать папку'}</span>
              </button>

              <button
                type="button"
                className="titlebar-pill-btn"
                onClick={() => void handleNewChat()}
                title="Новый чат / агент (Ctrl+N)"
              >
                <Plus size={11} />
                <span>Новый поток</span>
              </button>
            </>
          )}
        </div>

        <button
          type="button"
          className="titlebar-cmd-bar"
          onClick={() => setPaletteOpen(true)}
          title="Палитра команд (Ctrl+K)"
        >
          <Search size={12} />
          <span className="titlebar-cmd-text">
            {activeConversation ? activeConversation.title : 'Выполнить, переключить или найти...'}
          </span>
          <span className="kbd-chip">Ctrl+K</span>
        </button>

        <div className="titlebar-right">
          {bridge.isDesktop && (
            <>
              <button
                type="button"
                className={`titlebar-icon-btn ${sidebarOpen ? 'active' : ''}`}
                onClick={() => setSidebarOpen((v) => !v)}
                title="Левая панель (Ctrl+B)"
              >
                <PanelLeft size={14} />
              </button>
              <button
                type="button"
                className={`titlebar-icon-btn ${inspectorOpen ? 'active' : ''}`}
                onClick={() => setInspectorOpen((v) => !v)}
                title="Agent Inspector / Код / Терминал (Ctrl+J)"
              >
                <PanelRight size={14} />
              </button>
            </>
          )}
          <button
            type="button"
            className="titlebar-icon-btn"
            onClick={() => {
              setSettingsTab(bridge.isDesktop ? 'accounts' : 'keys');
              setSettingsOpen(true);
            }}
            title="Настройки Aether"
          >
            <Settings size={14} />
          </button>
        </div>
      </header>

      {/* Main 3-Column Workbench */}
      <div className="ide-workbench">
        {bridge.isDesktop && (
          <nav className="activity-bar" aria-label="Навигация">
            <div className="activity-bar-top">
              <button
                type="button"
                className={`activity-btn ${sidebarOpen && sidebarMode === 'chats' ? 'active' : ''}`}
                onClick={() => handleActivitySelect('chats')}
                title="Чаты и потоки"
              >
                <MessageSquare size={17} />
              </button>
              <button
                type="button"
                className={`activity-btn ${sidebarOpen && sidebarMode === 'providers' ? 'active' : ''}`}
                onClick={() => handleActivitySelect('providers')}
                title="Аккаунты, API и MCP"
              >
                <Globe size={17} />
              </button>
              <button
                type="button"
                className={`activity-btn ${sidebarOpen && sidebarMode === 'files' ? 'active' : ''}`}
                onClick={() => handleActivitySelect('files')}
                title="Проводник проекта"
              >
                <FolderOpen size={17} />
              </button>
              <button
                type="button"
                className={`activity-btn ${inspectorOpen && inspectorTab === 'terminal' ? 'active' : ''}`}
                onClick={() => {
                  if (inspectorOpen && inspectorTab === 'terminal') {
                    setInspectorOpen(false);
                  } else {
                    setInspectorTab('terminal');
                    setInspectorOpen(true);
                  }
                }}
                title="Терминал (Ctrl+J)"
              >
                <Terminal size={17} />
              </button>
            </div>

            <div className="activity-bar-bottom">
              <button
                type="button"
                className="activity-btn"
                onClick={() => {
                  setSettingsTab('accounts');
                  setSettingsOpen(true);
                }}
                title="Настройки"
              >
                <Settings size={17} />
              </button>
            </div>
          </nav>
        )}

        <Sidebar
          open={sidebarOpen}
          isDesktop={bridge.isDesktop}
          mode={bridge.isDesktop ? sidebarMode : 'chats'}
          onModeChange={setSidebarMode}
          config={config}
          conversations={conversations}
          activeConversationId={activeConversationId}
          searchQuery={searchQuery}
          onSearchChange={setSearchQuery}
          onNewChat={() => void handleNewChat()}
          onSelectChat={handleSelectChat}
          onTogglePinChat={(id, pinned) => void handleTogglePinChat(id, pinned)}
          onDeleteChat={(id) => void handleDeleteChat(id)}
          workspacePath={workspacePath}
          workspaceTree={workspaceTree}
          activeFilePath={openFilePath}
          onPickWorkspace={() => void handlePickWorkspace()}
          onRefreshWorkspace={() => void loadWorkspaceTree(workspacePath)}
          onOpenFile={(rel) => void handleOpenFile(rel)}
          onAttachFile={handleAttachFile}
          webAccounts={webAccounts}
          mcpServers={mcpServers}
          activeProvider={provider}
          onSelectProviderAndModel={handleSelectProviderAndModel}
          onOpenAccountWindow={(accId) => {
            void bridge.openAccountWindow(accId).then(async () => {
              const refreshed = await bridge.listWebAccounts();
              setWebAccounts(refreshed);
            });
          }}
          phoneStatus={phoneStatus}
          onOpenSettings={(tab = 'accounts') => {
            setSettingsTab(tab);
            setSettingsOpen(true);
          }}
        />

        {/* Center Chat & Hardcore Agent Workspace */}
        <main className="aether-main">
          {/* Top Model & Autonomous Agent Control Strip */}
          <div className="workspace-control-strip">
            <div className="control-strip-row">
              <div className="control-strip-left">
                <ModelPickerPopover
                  isDesktop={bridge.isDesktop}
                  placement="down"
                  config={config}
                  webAccounts={webAccounts}
                  modelsByProvider={modelsByProvider}
                  provider={provider}
                  model={model}
                  loadingModels={loadingModels}
                  onSelect={handleSelectProviderAndModel}
                  onRefreshProvider={(pid) => void refreshModelsFor(pid)}
                  onOpenSettings={(t) => {
                    setSettingsTab(t);
                    setSettingsOpen(true);
                  }}
                />

                {activeAccountObj && (
                  <button
                    type="button"
                    className="strip-mini-btn"
                    onClick={() => {
                      void bridge.openAccountWindow(activeAccountObj.id).then(async () => {
                        const refreshed = await bridge.listWebAccounts();
                        setWebAccounts(refreshed);
                      });
                    }}
                    title="Открыть окно браузера аккаунта для входа или просмотра"
                  >
                    <Globe size={11} />
                    <span>{activeAccountObj.signedIn ? 'Окно' : 'Войти'}</span>
                  </button>
                )}
              </div>

              {bridge.isDesktop && (
                <div className="control-strip-right">
                  <button
                    type="button"
                    className={`agent-mode-pill ${agentMode ? 'on' : ''}`}
                    onClick={handleToggleAgentMode}
                    title="Переключить автономный Agent Mode (файлы, терминал, MCP)"
                  >
                    <Zap size={11} />
                    <span>AGENT MODE: {agentMode ? 'AUTONOMOUS (ON)' : 'CHAT ONLY (OFF)'}</span>
                  </button>

                  {agentMode && (
                    <button
                      type="button"
                      className="strip-mini-btn mono"
                      onClick={() => setApprovalPolicy(APPROVAL_NEXT[approvalPolicy])}
                      title="Политика подтверждения действий агента"
                    >
                      {APPROVAL_LABELS[approvalPolicy]}
                    </button>
                  )}
                </div>
              )}
            </div>

            {(quickSwitchItems.length > 0 || bridge.isDesktop) && (
              <div className="control-strip-subrow">
                <div className="quick-switch-pills">
                  {quickSwitchItems.map((item) => {
                    const active = provider === item.provider;
                    return (
                      <button
                        key={item.key}
                        type="button"
                        className={`quick-model-pill ${active ? 'active' : ''}`}
                        onClick={() => handleSelectProviderAndModel(item.provider, item.model)}
                      >
                        <span className="status-dot green" style={{ width: 5, height: 5 }} />
                        <span>{item.label}</span>
                      </button>
                    );
                  })}
                  <button
                    type="button"
                    className="quick-model-pill add"
                    onClick={() => {
                      setSettingsTab(bridge.isDesktop ? 'accounts' : 'keys');
                      setSettingsOpen(true);
                    }}
                  >
                    <Plus size={10} />
                    <span>Подключить</span>
                  </button>
                </div>

                {bridge.isDesktop && (
                  <div className="telemetry-badges mono">
                    <span>[MCP Tools: {connectedMcpTools}]</span>
                    <span>[Max Steps: {preferences.maxAgentSteps}]</span>
                  </div>
                )}
              </div>
            )}
          </div>

          <div className="chat-scroll">
            <div className="chat-container">
              {messages.length === 0 ? (
                <div className="empty-state">
                  <div className="empty-emblem">
                    <AetherGlyph size={44} />
                  </div>
                  <h1>Aether Agent &amp; Chat</h1>
                  <p>
                    Универсальный чат-бот и автономный агент: выбирайте только подключённые модели из ваших аккаунтов Google / ChatGPT / Claude или API.
                  </p>
                  <div className="quick-cards">
                    {bridge.isDesktop ? (
                      <>
                        <button
                          type="button"
                          className="quick-card"
                          onClick={() => {
                            setSettingsTab('accounts');
                            setSettingsOpen(true);
                          }}
                        >
                          <div className="quick-card-head">
                            <Globe size={13} />
                            <strong>Войти в Google / ChatGPT / Claude</strong>
                          </div>
                          <span>Используйте модели своих подписок прямо в чате и Agent Mode</span>
                        </button>
                        <button
                          type="button"
                          className="quick-card"
                          onClick={() => void handlePickWorkspace()}
                        >
                          <div className="quick-card-head">
                            <FolderOpen size={13} />
                            <strong>Открыть папку проекта</strong>
                          </div>
                          <span>Проводник, контекст @файл, правки diff, терминал и MCP</span>
                        </button>
                        <button
                          type="button"
                          className="quick-card"
                          onClick={() => {
                            setSettingsTab('keys');
                            setSettingsOpen(true);
                          }}
                        >
                          <div className="quick-card-head">
                            <Sparkles size={13} />
                            <strong>Подключить API или Local Ollama</strong>
                          </div>
                          <span>Добавьте только нужные ключи — без лишних списков</span>
                        </button>
                        <button
                          type="button"
                          className="quick-card"
                          onClick={() => {
                            setSettingsTab('agent');
                            setSettingsOpen(true);
                          }}
                        >
                          <div className="quick-card-head">
                            <Bot size={13} />
                            <strong>Настроить автономного агента</strong>
                          </div>
                          <span>Лимит шагов, инструменты, персона, температура и MCP</span>
                        </button>
                      </>
                    ) : (
                      <>
                        <button
                          type="button"
                          className="quick-card"
                          onClick={() => {
                            setSettingsTab('keys');
                            setSettingsOpen(true);
                          }}
                        >
                          <div className="quick-card-head">
                            <Sparkles size={13} />
                            <strong>Подключить API-ключи</strong>
                          </div>
                          <span>В выборе моделей появятся только подключённые провайдеры</span>
                        </button>
                        <button
                          type="button"
                          className="quick-card"
                          onClick={() => setPaletteOpen(true)}
                        >
                          <div className="quick-card-head">
                            <Search size={13} />
                            <strong>Палитра команд (Ctrl+K)</strong>
                          </div>
                          <span>Быстрый переход по чатам, вставка скриншотов Ctrl+V</span>
                        </button>
                      </>
                    )}
                  </div>
                </div>
              ) : (
                messages.map((m, idx) => {
                  const isLastAssistant =
                    m.role === 'assistant' && idx === messages.length - 1 && !streamingMessageId;
                  return (
                    <MessageBubble
                      key={m.id}
                      message={m}
                      isStreaming={m.id === streamingMessageId}
                      thinkingDefaultOpen={preferences.thinkingDefaultOpen}
                      canRegenerate={isLastAssistant}
                      onRegenerate={() => void handleRegenerate()}
                    />
                  );
                })
              )}
              <div ref={chatEndRef} />
            </div>
          </div>

          {accountAttention && (
            <div style={{ padding: '0 18px' }}>
              <div className="approval-banner">
                <div
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    gap: 10,
                    flexWrap: 'wrap',
                  }}
                >
                  <span style={{ fontSize: 12.5 }}>{accountAttention.message}</span>
                  <div style={{ display: 'flex', gap: 8 }}>
                    <button
                      type="button"
                      className="btn-primary"
                      style={{ padding: '5px 12px', fontSize: 12 }}
                      onClick={async () => {
                        await bridge.openAccountWindow(accountAttention.accountId);
                        setAccountAttention(null);
                        const refreshed = await bridge.listWebAccounts();
                        setWebAccounts(refreshed);
                      }}
                    >
                      <Globe size={12} />
                      Открыть окно аккаунта
                    </button>
                    <button
                      type="button"
                      className="btn-icon"
                      onClick={() => setAccountAttention(null)}
                    >
                      <X size={14} />
                    </button>
                  </div>
                </div>
              </div>
            </div>
          )}

          {pendingApproval && (
            <div style={{ padding: '0 18px' }}>
              <div className="approval-banner">
                <div
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    gap: 10,
                  }}
                >
                  <strong className="mono" style={{ fontSize: 12.5 }}>
                    APPROVAL REQUIRED · {pendingApproval.toolName}
                  </strong>
                  <div style={{ display: 'flex', gap: 8 }}>
                    <button
                      type="button"
                      className="btn-primary"
                      style={{ padding: '4px 11px', fontSize: 12 }}
                      onClick={() => {
                        const req = pendingApproval;
                        setPendingApproval(null);
                        void bridge.resolveToolApproval(req.requestId, true);
                      }}
                    >
                      <Check size={12} />
                      Разрешить
                    </button>
                    <button
                      type="button"
                      className="btn-ghost"
                      style={{
                        padding: '4px 11px',
                        fontSize: 12,
                        color: 'var(--red)',
                        borderColor: 'rgba(248,113,113,0.4)',
                      }}
                      onClick={() => {
                        const req = pendingApproval;
                        setPendingApproval(null);
                        void bridge.resolveToolApproval(req.requestId, false);
                      }}
                    >
                      <X size={12} />
                      Отклонить
                    </button>
                  </div>
                </div>
                <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                  {pendingApproval.summary}
                </div>
                {pendingApproval.previewDiff && (
                  <pre className="tool-card-body" style={{ borderRadius: 7, background: '#09090b' }}>
                    {pendingApproval.previewDiff}
                  </pre>
                )}
              </div>
            </div>
          )}

          <Composer
            isDesktop={bridge.isDesktop}
            isStreaming={Boolean(streamingMessageId)}
            agentMode={bridge.isDesktop && agentMode}
            enterToSend={preferences.enterToSend}
            workspacePath={workspacePath}
            activeLabel={activeModelSummary}
            mcpToolCount={connectedMcpTools}
            attachedFiles={attachedFiles}
            onRemoveAttachedFile={(rel) =>
              setAttachedFiles((prev) => prev.filter((item) => item !== rel))
            }
            onOpenFilesSidebar={() => {
              if (!workspacePath) {
                void handlePickWorkspace();
              } else {
                setSidebarMode('files');
                setSidebarOpen(true);
              }
            }}
            onOpenMcpSettings={() => {
              setSettingsTab('mcp');
              setSettingsOpen(true);
            }}
            onOpenSettings={() => {
              setSettingsTab(bridge.isDesktop ? 'accounts' : 'keys');
              setSettingsOpen(true);
            }}
            onToggleAgentMode={handleToggleAgentMode}
            onNewChat={() => void handleNewChat()}
            onSend={(t, imgs) => void handleSend(t, imgs)}
            onAbort={() => {
              if (activeConversationId) void bridge.abortGeneration(activeConversationId);
            }}
          />
        </main>

        {/* Right AGENT INSPECTOR / Code / Terminal Panel */}
        {bridge.isDesktop && inspectorOpen && (
          <InspectorPanel
            bridge={bridge}
            activeTab={inspectorTab}
            onTabChange={setInspectorTab}
            agentMode={agentMode}
            isStreaming={Boolean(streamingMessageId)}
            activeModelSummary={activeModelSummary}
            isAccountMode={provider.startsWith('account:')}
            preferences={preferences}
            onToggleTool={(name, en) => void handleToggleTool(name, en)}
            mcpServers={mcpServers}
            messageCount={messages.length}
            estimatedTokens={estimatedTokens}
            workspacePath={workspacePath}
            openFilePath={openFilePath}
            openFileContent={openFileContent}
            openFileDirty={openFileDirty}
            onChangeFileContent={(next) => {
              setOpenFileContent(next);
              setOpenFileDirty(true);
            }}
            onSaveFile={handleSaveOpenFile}
            onAttachFileToChat={handleAttachFile}
            onAskAiToFix={(cmd, out) => {
              const prompt = `Команда \`${cmd}\` завершилась с ошибкой. Объясни причину и исправь:\n\n\`\`\`\n${out.slice(0, 6000)}\n\`\`\``;
              void handleSend(prompt, []);
            }}
            toolCalls={allToolCalls}
            onClose={() => setInspectorOpen(false)}
          />
        )}
      </div>

      {/* Monochrome Bottom Status Bar */}
      <footer className="ide-statusbar">
        <div className="statusbar-left">
          <span className="statusbar-item">
            <span className={`status-dot ${streamingMessageId ? 'amber' : 'green'}`} style={{ width: 6, height: 6 }} />
            <span>{streamingMessageId ? 'Выполняется...' : 'Активен'}</span>
          </span>

          {bridge.isDesktop && (
            <>
              <button
                type="button"
                className="statusbar-item clickable"
                onClick={() => void handlePickWorkspace()}
                title={workspacePath || 'Выбрать папку проекта'}
              >
                <FolderOpen size={11} />
                <span>{workspaceShort || 'Без папки'}</span>
              </button>

              <button
                type="button"
                className={`statusbar-item clickable ${agentMode ? 'highlight' : ''}`}
                onClick={handleToggleAgentMode}
                title="Переключить Agent Mode"
              >
                <Bot size={11} />
                <span>{agentMode ? 'Autonomous Agent' : 'Chat Mode'}</span>
              </button>

              <button
                type="button"
                className="statusbar-item clickable"
                onClick={() => {
                  setSettingsTab('mcp');
                  setSettingsOpen(true);
                }}
                title="MCP-серверы"
              >
                <span className="mono">MCP:{connectedMcpTools}</span>
              </button>
            </>
          )}
        </div>

        <div className="statusbar-right">
          {bridge.isDesktop && phoneStatus.enabled && (
            <button
              type="button"
              className="statusbar-item clickable"
              onClick={() => {
                setSettingsTab('system');
                setSettingsOpen(true);
              }}
            >
              <Smartphone size={11} />
              <span>{phoneStatus.connected ? 'iPhone онлайн' : 'iPhone офлайн'}</span>
            </button>
          )}

          <span className="statusbar-item mono" title="Текущая модель">
            <span>{activeModelSummary}</span>
          </span>

          <button
            type="button"
            className="statusbar-item clickable mono"
            onClick={() => setPaletteOpen(true)}
            title="Палитра команд"
          >
            <span>Ctrl+K</span>
          </button>
        </div>
      </footer>

      <CommandPalette
        open={paletteOpen}
        isDesktop={bridge.isDesktop}
        conversations={conversations}
        webAccounts={webAccounts}
        onClose={() => setPaletteOpen(false)}
        onNewChat={() => void handleNewChat()}
        onSelectChat={handleSelectChat}
        onSelectProvider={(p, m) => handleSelectProviderAndModel(p, m || '')}
        onPickWorkspace={() => void handlePickWorkspace()}
        onToggleAgentMode={handleToggleAgentMode}
        onToggleInspector={() => setInspectorOpen((v) => !v)}
        onOpenSettings={(tab) => {
          setSettingsTab(tab);
          setSettingsOpen(true);
        }}
      />

      <SettingsModal
        open={settingsOpen}
        initialTab={settingsTab}
        bridge={bridge}
        config={config}
        webAccounts={webAccounts}
        preferences={preferences}
        phoneStatus={phoneStatus}
        onClose={() => {
          setSettingsOpen(false);
          if (bridge.isDesktop) {
            void bridge
              .getMcpConfig()
              .then((res) => setMcpServers(res.servers))
              .catch(() => {});
          }
        }}
        onConfigUpdated={hydrateConfig}
        onAccountsUpdated={setWebAccounts}
        onPreferencesUpdated={setPreferences}
        onPhoneStatusUpdated={setPhoneStatus}
        onConversationsCleared={() => {
          setConversations([]);
          setActiveConversationId(null);
          setMessages([]);
        }}
      />
    </div>
  );
};
