import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  Bot,
  Check,
  Key,
  Lock,
  PanelLeft,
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
import { AccountWebWorkspace } from './components/AccountWebWorkspace.js';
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
  const [activeView, setActiveView] = useState<{ kind: 'chat'; id: string | null } | { kind: 'account'; id: string }>({
    kind: 'chat',
    id: null,
  });
  const [messages, setMessages] = useState<ChatMessageRecord[]>([]);
  const [streamingMessageId, setStreamingMessageId] = useState<string | null>(null);

  const [provider, setProvider] = useState<SelectableProvider>('auto');
  const [model, setModel] = useState<string>('');
  const [agentMode, setAgentMode] = useState(false);
  const [workspacePath, setWorkspacePath] = useState('');
  const [approvalPolicy, setApprovalPolicy] = useState<'ask' | 'safe' | 'auto'>('safe');
  const [pendingApproval, setPendingApproval] = useState<AgentApprovalRequest | null>(null);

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
  const [settingsTab, setSettingsTab] = useState<'keys' | 'phone' | 'mcp'>('keys');
  const chatEndRef = useRef<HTMLDivElement>(null);

  const activeConversationId = activeView.kind === 'chat' ? activeView.id : null;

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
      setProvider(cfg.defaultProvider || 'auto');
      if (cfg.defaultProvider !== 'auto') {
        const defModel = cfg.providers[cfg.defaultProvider]?.defaultModel || '';
        setModel(defModel);
      }
      const [convs, accs, phone] = await Promise.all([
        bridge.listConversations(),
        bridge.listWebAccounts(),
        bridge.getPhoneStatus(),
      ]);
      setConversations(convs);
      setWebAccounts(accs);
      setPhoneStatus(phone);
      if (convs[0]) {
        setActiveView({ kind: 'chat', id: convs[0].id });
        setProvider(convs[0].provider);
        setModel(convs[0].model);
        setAgentMode(Boolean(convs[0].agentMode));
        setWorkspacePath(convs[0].workspacePath || '');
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
          setMessages((prev) =>
            prev.map((m) =>
              m.id === ev.messageId && !m.content
                ? { ...m, content: `Ошибка: ${ev.error}` }
                : m
            )
          );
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
    setProvider(next);
    if (next !== 'auto') {
      const list = modelsByProvider[next] ?? config?.providers[next]?.models ?? [];
      const nextModel = list[0]?.id || config?.providers[next]?.defaultModel || '';
      setModel(nextModel);
      void refreshModelsFor(next);
      if (activeConversationId) {
        void bridge.updateConversation(activeConversationId, { provider: next, model: nextModel });
      }
    } else if (activeConversationId) {
      void bridge.updateConversation(activeConversationId, { provider: 'auto', model: '' });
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
    setActiveView({ kind: 'chat', id: conv.id });
    setMessages([]);
    setSidebarOpen(false);
  };

  const handleSelectChat = (id: string) => {
    const conv = conversations.find((c) => c.id === id);
    setActiveView({ kind: 'chat', id });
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
      setActiveView({ kind: 'chat', id: next[0]?.id ?? null });
    }
  };

  const handleSend = async (text: string, images: ImageAttachment[]) => {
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
      setActiveView({ kind: 'chat', id: conv.id });
    }

    const res = await bridge.sendMessage({
      conversationId: convId,
      content: text,
      images,
      provider,
      model,
      agentMode,
      approvalPolicy,
    });

    setStreamingMessageId(res.assistantMessageId);
    const freshMessages = await bridge.listMessages(convId);
    setMessages(freshMessages);
  };

  const handleAddWebAccount = async () => {
    const presets: Array<{ service: WebAccountProfile['service']; name: string; url: string }> = [
      { service: 'gemini', name: 'Gemini Pro', url: 'https://gemini.google.com' },
      { service: 'chatgpt', name: 'ChatGPT', url: 'https://chatgpt.com' },
      { service: 'claude', name: 'Claude', url: 'https://claude.ai' },
      { service: 'deepseek', name: 'DeepSeek', url: 'https://chat.deepseek.com' },
    ];
    const nextIndex = webAccounts.length + 1;
    const base = presets[webAccounts.length % presets.length];
    const profile: WebAccountProfile = {
      id: `acc_${Date.now().toString(36)}`,
      service: base.service,
      label: `${base.name} #${nextIndex}`,
      url: base.url,
      partition: `persist:aether_${base.service}_${nextIndex}`,
      usePhoneProxy: phoneStatus.enabled,
      domBridgeEnabled: true,
    };
    const updated = await bridge.saveWebAccount(profile);
    setWebAccounts(updated);
    setActiveView({ kind: 'account', id: profile.id });
  };

  const currentModels = provider === 'auto' ? [] : modelsByProvider[provider] ?? config?.providers[provider]?.models ?? [];
  const activeAccount = activeView.kind === 'account' ? webAccounts.find((a) => a.id === activeView.id) ?? null : null;

  if (pinLocked) {
    return (
      <div className="modal-backdrop">
        <div className="modal-card" style={{ maxWidth: 380, padding: 20, gap: 14 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <Lock size={18} color="var(--accent)" />
            <strong>Вход в Aether (iPhone PIN)</strong>
          </div>
          <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>
            На iPhone включена защита локального сервера PIN-кодом.
          </p>
          <input
            type="password"
            placeholder="Введите PIN-код..."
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
        activeView={activeView}
        searchQuery={searchQuery}
        onSearchChange={setSearchQuery}
        onNewChat={() => void handleNewChat()}
        onSelectChat={handleSelectChat}
        onDeleteChat={(id) => void handleDeleteChat(id)}
        webAccounts={webAccounts}
        onSelectAccount={(id) => {
          setActiveView({ kind: 'account', id });
          setSidebarOpen(false);
        }}
        onAddAccount={() => void handleAddWebAccount()}
        phoneStatus={phoneStatus}
        onTogglePhoneGateway={async () => {
          const st = await bridge.setPhoneGateway({ enabled: !phoneStatus.enabled });
          setPhoneStatus(st);
        }}
        onOpenSettings={(tab = 'keys') => {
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
              {activeAccount
                ? activeAccount.label
                : conversations.find((c) => c.id === activeConversationId)?.title || 'Aether Workspace'}
            </strong>
            {activeView.kind === 'chat' && agentMode && (
              <span className="pill-badge accent">
                <Bot size={12} />
                Agent Mode
              </span>
            )}
          </div>

          <div className="topbar-right">
            {phoneStatus.enabled && phoneStatus.connected && (
              <span className="pill-badge green">📱 iPhone VPN :8081</span>
            )}
            <button
              type="button"
              className="btn-ghost"
              onClick={() => {
                setSettingsTab('keys');
                setSettingsOpen(true);
              }}
            >
              <Key size={13} />
              Ключи API
            </button>
          </div>
        </header>

        {activeAccount ? (
          <AccountWebWorkspace
            bridge={bridge}
            account={activeAccount}
            phoneConnected={phoneStatus.connected && phoneStatus.enabled}
            onUpdateAccount={async (prof) => {
              const list = await bridge.saveWebAccount(prof);
              setWebAccounts(list);
            }}
            onDeleteAccount={async (id) => {
              const list = await bridge.deleteWebAccount(id);
              setWebAccounts(list);
              setActiveView({ kind: 'chat', id: conversations[0]?.id ?? null });
            }}
            onGetActiveChatTranscript={() =>
              messages
                .slice(-10)
                .map((m) => `${m.role === 'user' ? 'Пользователь' : 'Ассистент'}: ${m.content}`)
                .join('\n\n')
            }
            onImportAnswerToChat={async (sourceLabel, text) => {
              let convId = activeConversationId ?? conversations[0]?.id ?? null;
              if (!convId) {
                const created = await bridge.createConversation({
                  title: `Из ${sourceLabel}`,
                  provider,
                  model,
                });
                convId = created.id;
                setConversations((prev) => [created, ...prev]);
              }
              await bridge.addManualMessage({
                conversationId: convId,
                role: 'assistant',
                content: text,
                provider: sourceLabel,
                model: 'Web Subscription',
              });
              if (convId === activeConversationId) {
                setMessages(await bridge.listMessages(convId));
              }
            }}
          />
        ) : (
          <>
            <div className="chat-scroll">
              <div className="chat-container">
                {messages.length === 0 ? (
                  <div className="empty-state">
                    <div className="empty-orb">
                      <Sparkles size={26} />
                    </div>
                    <h1>Aether</h1>
                    <p>
                      Единое рабочее пространство: 11+ AI API с бесшовным переключением моделей посреди чата, веб-подписки Gemini Pro / ChatGPT / Claude, Agent Mode + MCP и VPN-шлюз через iPhone.
                    </p>
                    <div className="quick-cards">
                      <button
                        type="button"
                        className="quick-card"
                        onClick={() => {
                          setSettingsTab('keys');
                          setSettingsOpen(true);
                        }}
                      >
                        <strong>🔑 Добавить бесплатные ключи</strong>
                        <span>OpenRouter, Groq, Mistral, CloudCompute, GitHub Models и др.</span>
                      </button>
                      <button
                        type="button"
                        className="quick-card"
                        onClick={() => {
                          if (webAccounts[0]) setActiveView({ kind: 'account', id: webAccounts[0].id });
                        }}
                      >
                        <strong>🌐 Открыть подписку (Gemini Pro / ChatGPT)</strong>
                        <span>Работает с вашим аккаунтом + прокси через iPhone (:8081)</span>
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

            {pendingApproval && (
              <div style={{ padding: '0 18px' }}>
                <div className="approval-banner">
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
                    <strong style={{ fontSize: 13, color: 'var(--amber)' }}>
                      Требуется подтверждение агента: {pendingApproval.toolName}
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
                if (provider !== 'auto') void refreshModelsFor(provider);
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
          </>
        )}
      </main>

      <SettingsModal
        open={settingsOpen}
        initialTab={settingsTab}
        bridge={bridge}
        config={config}
        phoneStatus={phoneStatus}
        onClose={() => setSettingsOpen(false)}
        onConfigUpdated={hydrateConfig}
        onPhoneStatusUpdated={setPhoneStatus}
      />
    </div>
  );
};
