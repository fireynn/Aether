import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  Bot,
  Check,
  Globe,
  Lock,
  PanelLeft,
  Settings,
  Sparkles,
  X,
} from 'lucide-react';
import type {
  AIModelInfo,
  ChatMessageRecord,
  ConversationRecord,
  GatewayConfigPayload,
  ImageAttachment,
  ProviderId,
  SelectableProvider,
  WebAccountProfile,
} from '@aether/ai-core';
import { createDesktopBridge } from './adapters/desktopBridge.js';
import { createWebBridge } from './adapters/webBridge.js';
import type { AgentApprovalRequest, PhoneGatewayStatus } from './desktopTypes.js';
import { Sidebar } from './components/Sidebar.js';
import { MessageBubble } from './components/MessageBubble.js';
import { Composer } from './components/Composer.js';
import { SettingsModal } from './components/SettingsModal.js';

export const App: React.FC = () => {
  const bridge = useMemo(
    () => (window.aetherDesktop ? createDesktopBridge(window.aetherDesktop) : createWebBridge()),
    []
  );

  const [sidebarOpen, setSidebarOpen] = useState(false);
  const [pinLocked, setPinLocked] = useState(false);
  const [pinAttempt, setPinAttempt] = useState('');

  const [config, setConfig] = useState<GatewayConfigPayload | null>(null);
  const [modelsByProvider, setModelsByProvider] = useState<Record<string, AIModelInfo[]>>({});
  const [loadingModels, setLoadingModels] = useState(false);

  const [conversations, setConversations] = useState<ConversationRecord[]>([]);
  const [searchQuery, setSearchQuery] = useState('');
  const [activeConversationId, setActiveConversationId] = useState<string | null>(null);
  const [messages, setMessages] = useState<ChatMessageRecord[]>([]);
  const [streamingMessageId, setStreamingMessageId] = useState<string | null>(null);

  const [provider, setProvider] = useState<SelectableProvider>('auto');
  const [model, setModel] = useState<string>('');
  const [agentMode, setAgentMode] = useState(false);
  const [workspacePath, setWorkspacePath] = useState('');
  const [approvalPolicy, setApprovalPolicy] = useState<'ask' | 'safe' | 'auto'>('safe');
  const [pendingApproval, setPendingApproval] = useState<AgentApprovalRequest | null>(null);
  const [accountAttention, setAccountAttention] = useState<{ accountId: string; message: string } | null>(null);

  const [webAccounts, setWebAccounts] = useState<WebAccountProfile[]>([]);
  const [phoneStatus, setPhoneStatus] = useState<PhoneGatewayStatus>({
    enabled: false,
    connected: false,
    host: '172.20.10.1',
    apiPort: 8080,
    proxyPort: 8081,
    discoveredDevices: [],
  });

  const [settingsOpen, setSettingsOpen] = useState(false);
  const [settingsTab, setSettingsTab] = useState<'accounts' | 'keys' | 'mcp' | 'phone'>('accounts');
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

  const bootstrap = useCallback(async () => {
    try {
      const cfg = await bridge.getConfig();
      setPinLocked(false);
      hydrateConfig(cfg);

      const [convs, accs, phone] = await Promise.all([
        bridge.listConversations(),
        bridge.listWebAccounts(),
        bridge.getPhoneStatus(),
      ]);
      setConversations(convs);
      setWebAccounts(accs);
      setPhoneStatus(phone);

      const signedAccount = bridge.isDesktop ? accs.find((a) => a.signedIn) : undefined;
      if (convs[0]) {
        setActiveConversationId(convs[0].id);
        setProvider(convs[0].provider);
        setModel(convs[0].model);
        setAgentMode(Boolean(convs[0].agentMode));
        setWorkspacePath(convs[0].workspacePath || '');
      } else if (signedAccount) {
        setProvider(`account:${signedAccount.id}`);
        setModel('');
      } else {
        setProvider(cfg.defaultProvider || 'auto');
        if (cfg.defaultProvider !== 'auto' && !cfg.defaultProvider.startsWith('account:')) {
          const defModel = cfg.providers[cfg.defaultProvider as ProviderId]?.defaultModel || '';
          setModel(defModel);
        }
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
          prev.map((m) => (m.id === ev.messageId ? { ...m, reasoning: (m.reasoning || '') + ev.delta } : m))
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
              prev.map((m) => (m.id === ev.messageId && !m.content ? { ...m, content: `Ошибка: ${ev.error}` } : m))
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
  }, [bridge, activeConversationId, searchQuery]);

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

  const handleProviderChange = (next: SelectableProvider) => {
    setAccountAttention(null);
    setProvider(next);
    if (next === 'auto' || next.startsWith('account:')) {
      setModel('');
      if (activeConversationId) {
        void bridge.updateConversation(activeConversationId, { provider: next, model: '' });
      }
      return;
    }

    const pid = next as ProviderId;
    const list = modelsByProvider[pid] ?? config?.providers[pid]?.models ?? [];
    const nextModel = list[0]?.id || config?.providers[pid]?.defaultModel || '';
    setModel(nextModel);
    void refreshModelsFor(pid);
    if (activeConversationId) {
      void bridge.updateConversation(activeConversationId, { provider: pid, model: nextModel });
    }
  };

  const handleModelChange = (nextModel: string) => {
    setModel(nextModel);
    if (activeConversationId) {
      void bridge.updateConversation(activeConversationId, { provider, model: nextModel });
    }
  };

  const handleNewChat = async () => {
    const conv = await bridge.createConversation({
      title: 'Новый чат',
      provider,
      model,
      agentMode,
      workspacePath,
    });
    setConversations((prev) => [conv, ...prev]);
    setActiveConversationId(conv.id);
    setMessages([]);
    setAccountAttention(null);
    setSidebarOpen(false);
  };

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
    setSidebarOpen(false);
  };

  const handleDeleteChat = async (id: string) => {
    await bridge.deleteConversation(id);
    const next = conversations.filter((c) => c.id !== id);
    setConversations(next);
    if (activeConversationId === id) {
      setActiveConversationId(next[0]?.id ?? null);
    }
  };

  const handleSend = async (text: string, images: ImageAttachment[]) => {
    setAccountAttention(null);
    let convId: string;
    if (activeConversationId) {
      convId = activeConversationId;
    } else {
      const conv = await bridge.createConversation({
        title: text.slice(0, 46) || 'Скриншот задачи',
        provider,
        model,
        agentMode,
        workspacePath,
      });
      convId = conv.id;
      setConversations((prev) => [conv, ...prev]);
      setActiveConversationId(conv.id);
    }

    const res = await bridge.sendMessage({
      conversationId: convId,
      content: text,
      images,
      provider,
      model,
      agentMode: provider.startsWith('account:') ? false : agentMode,
      approvalPolicy,
    });

    setStreamingMessageId(res.assistantMessageId);
    const freshMessages = await bridge.listMessages(convId);
    setMessages(freshMessages);
  };

  const currentModels =
    provider === 'auto' || provider.startsWith('account:')
      ? []
      : modelsByProvider[provider] ?? config?.providers[provider as ProviderId]?.models ?? [];

  if (pinLocked) {
    return (
      <div className="modal-backdrop">
        <div className="modal-card" style={{ maxWidth: 380, padding: 20, gap: 14 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <Lock size={18} color="var(--accent)" />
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
    <div className="aether-shell">
      <Sidebar
        open={sidebarOpen}
        isDesktop={bridge.isDesktop}
        conversations={conversations}
        activeConversationId={activeConversationId}
        searchQuery={searchQuery}
        onSearchChange={setSearchQuery}
        onNewChat={() => void handleNewChat()}
        onSelectChat={handleSelectChat}
        onDeleteChat={(id) => void handleDeleteChat(id)}
        phoneStatus={phoneStatus}
        onOpenSettings={(tab = 'accounts') => {
          setSettingsTab(tab);
          setSettingsOpen(true);
        }}
      />

      <main className="aether-main">
        <header className="aether-topbar">
          <div className="topbar-left">
            <button type="button" className="btn-icon" onClick={() => setSidebarOpen((v) => !v)} title="Сайдбар">
              <PanelLeft size={16} />
            </button>
            <strong style={{ fontSize: 13.5, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {conversations.find((c) => c.id === activeConversationId)?.title || 'Новый чат'}
            </strong>
            {agentMode && !provider.startsWith('account:') && (
              <span className="pill-badge accent">
                <Bot size={12} />
                Agent
              </span>
            )}
          </div>

          <div className="topbar-right">
            <button
              type="button"
              className="btn-ghost"
              onClick={() => {
                setSettingsTab(bridge.isDesktop ? 'accounts' : 'keys');
                setSettingsOpen(true);
              }}
            >
              <Settings size={13} />
              Настройки
            </button>
          </div>
        </header>

        <div className="chat-scroll">
          <div className="chat-container">
            {messages.length === 0 ? (
              <div className="empty-state">
                <div className="empty-orb">
                  <Sparkles size={26} />
                </div>
                <h1>Чем помочь?</h1>
                <p>
                  Выбирайте любую модель прямо в поле ввода ниже — ваши подключённые аккаунты ChatGPT / Gemini / Claude или API-провайдеры.
                </p>
                <div className="quick-cards">
                  {bridge.isDesktop && (
                    <button
                      type="button"
                      className="quick-card"
                      onClick={() => {
                        setSettingsTab('accounts');
                        setSettingsOpen(true);
                      }}
                    >
                      <strong>✦ Подключить аккаунт (ChatGPT / Gemini)</strong>
                      <span>Войдите в свой аккаунт один раз и выбирайте его прямо в чате</span>
                    </button>
                  )}
                  <button
                    type="button"
                    className="quick-card"
                    onClick={() => {
                      setSettingsTab('keys');
                      setSettingsOpen(true);
                    }}
                  >
                    <strong>🔑 Добавить API-ключи</strong>
                    <span>OpenRouter, Groq, Mistral, CloudCompute, GitHub Models, Gemini API и др.</span>
                  </button>
                </div>
              </div>
            ) : (
              messages.map((m) => (
                <MessageBubble key={m.id} message={m} isStreaming={m.id === streamingMessageId} />
              ))
            )}
            <div ref={chatEndRef} />
          </div>
        </div>

        {accountAttention && (
          <div style={{ padding: '0 18px' }}>
            <div className="approval-banner">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
                <span style={{ fontSize: 12.5, color: 'var(--amber)' }}>{accountAttention.message}</span>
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
                  <button type="button" className="btn-icon" onClick={() => setAccountAttention(null)}>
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
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
                <strong style={{ fontSize: 13, color: 'var(--amber)' }}>
                  Подтверждение агента: {pendingApproval.toolName}
                </strong>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button
                    type="button"
                    className="btn-primary"
                    style={{ padding: '5px 12px', fontSize: 12 }}
                    onClick={() => {
                      const req = pendingApproval;
                      setPendingApproval(null);
                      void bridge.resolveToolApproval(req.requestId, true);
                    }}
                  >
                    <Check size={13} />
                    Разрешить
                  </button>
                  <button
                    type="button"
                    className="btn-ghost"
                    style={{ padding: '5px 12px', fontSize: 12, color: 'var(--red)', borderColor: 'var(--red)' }}
                    onClick={() => {
                      const req = pendingApproval;
                      setPendingApproval(null);
                      void bridge.resolveToolApproval(req.requestId, false);
                    }}
                  >
                    <X size={13} />
                    Отклонить
                  </button>
                </div>
              </div>
              <div style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{pendingApproval.summary}</div>
              {pendingApproval.previewDiff && (
                <pre className="tool-card-body" style={{ borderRadius: 8, background: '#090d13' }}>
                  {pendingApproval.previewDiff}
                </pre>
              )}
            </div>
          </div>
        )}

        <Composer
          isDesktop={bridge.isDesktop}
          config={config}
          webAccounts={webAccounts}
          provider={provider}
          model={model}
          models={currentModels}
          loadingModels={loadingModels}
          isStreaming={Boolean(streamingMessageId)}
          agentMode={agentMode}
          workspacePath={workspacePath}
          approvalPolicy={approvalPolicy}
          onProviderChange={handleProviderChange}
          onModelChange={handleModelChange}
          onRefreshModels={() => {
            if (provider !== 'auto' && !provider.startsWith('account:')) {
              void refreshModelsFor(provider as ProviderId);
            }
          }}
          onOpenAccountWindow={(id) => {
            void bridge.openAccountWindow(id).then(async () => {
              const refreshed = await bridge.listWebAccounts();
              setWebAccounts(refreshed);
            });
          }}
          onOpenAccountsSettings={() => {
            setSettingsTab('accounts');
            setSettingsOpen(true);
          }}
          onToggleAgentMode={() => {
            const next = !agentMode;
            setAgentMode(next);
            if (activeConversationId) {
              void bridge.updateConversation(activeConversationId, { agentMode: next });
            }
          }}
          onPickWorkspace={async () => {
            const folder = await bridge.pickWorkspaceFolder();
            if (folder) {
              setWorkspacePath(folder);
              if (activeConversationId) {
                void bridge.updateConversation(activeConversationId, { workspacePath: folder });
              }
            }
          }}
          onApprovalPolicyChange={setApprovalPolicy}
          onSend={(t, imgs) => void handleSend(t, imgs)}
          onAbort={() => {
            if (activeConversationId) void bridge.abortGeneration(activeConversationId);
          }}
        />
      </main>

      <SettingsModal
        open={settingsOpen}
        initialTab={settingsTab}
        bridge={bridge}
        config={config}
        webAccounts={webAccounts}
        phoneStatus={phoneStatus}
        onClose={() => setSettingsOpen(false)}
        onConfigUpdated={hydrateConfig}
        onAccountsUpdated={setWebAccounts}
        onPhoneStatusUpdated={setPhoneStatus}
      />
    </div>
  );
};
