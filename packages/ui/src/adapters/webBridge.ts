import {
  DEFAULT_APP_PREFERENCES,
  SYSTEM_PROMPT_PRESETS,
  type AIModelInfo,
  type AppPreferences,
  type ChatMessageRecord,
  type ConversationRecord,
  type GatewayConfigPayload,
  type ProviderId,
  type WebAccountProfile,
} from '@aether/ai-core';
import type { StreamEvent } from '../desktopTypes.js';
import type { AetherBridge } from './bridge.js';

const CONVS_KEY = 'aether_web_conversations_v1';
const MSGS_PREFIX = 'aether_web_messages_v1_';
const PIN_KEY = 'aether_web_pin_v1';
const PREFS_KEY = 'aether_web_prefs_v1';

function safeGet(key: string): string | null {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
}

function safeSet(key: string, value: string): void {
  try {
    localStorage.setItem(key, value);
  } catch {
    // ignore quota errors
  }
}

function uid(): string {
  return `${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 9)}`;
}

function loadConversations(): ConversationRecord[] {
  const raw = safeGet(CONVS_KEY);
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function saveConversations(list: ConversationRecord[]): void {
  safeSet(CONVS_KEY, JSON.stringify(list));
}

function loadMessages(convId: string): ChatMessageRecord[] {
  const raw = safeGet(MSGS_PREFIX + convId);
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function saveMessages(convId: string, list: ChatMessageRecord[]): void {
  // Store lightweight copies (avoid huge base64 blowing up localStorage quota)
  const slim = list.map((m) => ({
    ...m,
    images: m.images?.map((img) => ({
      id: img.id,
      mimeType: img.mimeType,
      name: img.name,
      sizeBytes: img.sizeBytes,
      base64: img.base64.length > 200_000 ? '' : img.base64,
    })),
  }));
  safeSet(MSGS_PREFIX + convId, JSON.stringify(slim));
}

export function createWebBridge(): AetherBridge {
  const streamListeners = new Set<(event: StreamEvent) => void>();
  const activeControllers = new Map<string, AbortController>();
  let pin = safeGet(PIN_KEY) || '';

  const authHeaders = (): Record<string, string> => {
    const h: Record<string, string> = {};
    if (pin) h['X-Aether-Pin'] = pin;
    return h;
  };

  const emit = (ev: StreamEvent): void => {
    for (const fn of streamListeners) fn(ev);
  };

  return {
    isDesktop: false,

    setPin(nextPin: string) {
      pin = nextPin.trim();
      safeSet(PIN_KEY, pin);
    },

    getPin() {
      return pin;
    },

    async getConfig(): Promise<GatewayConfigPayload> {
      const res = await fetch('/config', { headers: authHeaders() });
      if (res.status === 401) throw new Error('PIN_REQUIRED');
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      return (await res.json()) as GatewayConfigPayload;
    },

    async saveSettings(payload) {
      const res = await fetch('/settings', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...authHeaders() },
        body: JSON.stringify(payload),
      });
      if (!res.ok) throw new Error(await res.text());
      return (await res.json()) as GatewayConfigPayload;
    },

    async fetchModels(provider: ProviderId): Promise<{ source: string; models: AIModelInfo[]; warning?: string }> {
      const res = await fetch(`/models?provider=${encodeURIComponent(provider)}`, { headers: authHeaders() });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      return (await res.json()) as { source: string; models: AIModelInfo[]; warning?: string };
    },

    async listConversations(search?: string): Promise<ConversationRecord[]> {
      let list = loadConversations().sort((a, b) => Number(Boolean(b.pinned)) - Number(Boolean(a.pinned)) || b.updatedAt - a.updatedAt);
      if (search?.trim()) {
        const q = search.trim().toLowerCase();
        list = list.filter((c) => {
          if (c.title.toLowerCase().includes(q)) return true;
          const msgs = loadMessages(c.id);
          return msgs.some((m) => m.content.toLowerCase().includes(q));
        });
      }
      return list;
    },

    async createConversation(input): Promise<ConversationRecord> {
      const now = Date.now();
      const conv: ConversationRecord = {
        id: uid(),
        title: input.title || 'Новый чат',
        folder: input.folder,
        pinned: Boolean(input.pinned),
        systemPrompt: input.systemPrompt || '',
        provider: input.provider || 'auto',
        model: input.model || '',
        agentMode: false,
        createdAt: now,
        updatedAt: now,
      };
      const all = [conv, ...loadConversations()];
      saveConversations(all);
      return conv;
    },

    async updateConversation(id, patch): Promise<ConversationRecord> {
      const all = loadConversations();
      const idx = all.findIndex((c) => c.id === id);
      if (idx === -1) throw new Error('Conversation not found');
      const updated: ConversationRecord = { ...all[idx], ...patch, updatedAt: Date.now() };
      all[idx] = updated;
      saveConversations(all);
      return updated;
    },

    async deleteConversation(id): Promise<void> {
      saveConversations(loadConversations().filter((c) => c.id !== id));
      try {
        localStorage.removeItem(MSGS_PREFIX + id);
      } catch {
        // ignore
      }
    },

    async listMessages(conversationId: string): Promise<ChatMessageRecord[]> {
      return loadMessages(conversationId);
    },

    async deleteMessage(id: string): Promise<void> {
      for (const conv of loadConversations()) {
        const msgs = loadMessages(conv.id);
        const filtered = msgs.filter((m) => m.id !== id);
        if (filtered.length !== msgs.length) {
          saveMessages(conv.id, filtered);
        }
      }
    },

    async deleteMessagesFrom(conversationId: string, createdAt: number): Promise<void> {
      const msgs = loadMessages(conversationId);
      saveMessages(
        conversationId,
        msgs.filter((m) => m.createdAt < createdAt)
      );
    },

    async addManualMessage(message): Promise<ChatMessageRecord> {
      const record: ChatMessageRecord = {
        ...message,
        id: uid(),
        createdAt: Date.now(),
      };
      const msgs = [...loadMessages(message.conversationId), record];
      saveMessages(message.conversationId, msgs);
      return record;
    },

    async sendMessage(params): Promise<{ userMessageId: string; assistantMessageId: string }> {
      const history = loadMessages(params.conversationId);
      const userMsg: ChatMessageRecord = {
        id: uid(),
        conversationId: params.conversationId,
        role: 'user',
        content: params.content,
        images: params.images,
        createdAt: Date.now(),
      };
      const assistantMsg: ChatMessageRecord = {
        id: uid(),
        conversationId: params.conversationId,
        role: 'assistant',
        content: '',
        reasoning: '',
        provider: params.provider,
        model: params.model,
        createdAt: Date.now() + 1,
      };

      const nextMessages = [...history, userMsg, assistantMsg];
      saveMessages(params.conversationId, nextMessages);

      // Update conversation title if first message
      const allConvs = loadConversations();
      const convIdx = allConvs.findIndex((c) => c.id === params.conversationId);
      if (convIdx !== -1) {
        const cur = allConvs[convIdx];
        const autoTitle =
          history.length === 0
            ? (params.content.trim().slice(0, 46) || 'Скриншот задачи')
            : cur.title;
        allConvs[convIdx] = {
          ...cur,
          title: autoTitle,
          provider: params.provider,
          model: params.model,
          updatedAt: Date.now(),
        };
        saveConversations(allConvs);
      }

      const controller = new AbortController();
      activeControllers.set(params.conversationId, controller);

      // Build multi-turn message list for mid-chat provider/model switching
      const wireMessages = [...history, userMsg].map((m) => ({
        role: m.role,
        content: m.content,
        images: (m.images ?? []).filter((img) => img.base64).map((img) => ({
          base64: img.base64,
          mimeType: img.mimeType,
        })),
      }));

      const conv = convIdx !== -1 ? allConvs[convIdx] : undefined;
      const prefs = await this.getPreferences();
      const baseSys = conv?.systemPrompt?.trim()
        ? conv.systemPrompt.trim()
        : prefs.systemPromptPreset === 'custom'
          ? prefs.customSystemPrompt.trim()
          : SYSTEM_PROMPT_PRESETS[prefs.systemPromptPreset]?.prompt || '';
      const resolvedSystemPrompt = [baseSys, prefs.userMemory?.trim() ? `[Память]\n${prefs.userMemory.trim()}` : '']
        .filter(Boolean)
        .join('\n\n');

      void (async () => {
        let accContent = '';
        let accReasoning = '';
        let usedProvider: string = params.provider;
        let usedModel: string = params.model;

        try {
          const res = await fetch('/solve/stream', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', ...authHeaders() },
            body: JSON.stringify({
              provider: params.provider,
              model: params.model,
              systemPrompt: resolvedSystemPrompt,
              temperature: prefs.temperature,
              maxTokens: prefs.maxTokens,
              messages: wireMessages,
              text: params.content,
              image: params.images[0]?.base64,
              mimeType: params.images[0]?.mimeType,
            }),
            signal: controller.signal,
          });

          if (!res.ok) {
            const errTxt = await res.text().catch(() => `HTTP ${res.status}`);
            throw new Error(errTxt || `HTTP ${res.status}`);
          }

          const contentType = res.headers.get('content-type') || '';
          if (contentType.includes('text/event-stream') && res.body) {
            const reader = res.body.getReader();
            const decoder = new TextDecoder('utf-8');
            let buf = '';

            while (true) {
              const { value, done } = await reader.read();
              if (done) break;
              buf += decoder.decode(value, { stream: true });
              const lines = buf.split(/\r?\n/);
              buf = lines.pop() ?? '';

              for (const raw of lines) {
                const line = raw.trim();
                if (!line.startsWith('data:')) continue;
                const payloadStr = line.slice(5).trim();
                if (!payloadStr || payloadStr === '[DONE]') continue;
                try {
                  const ev = JSON.parse(payloadStr) as {
                    type?: string;
                    delta?: string;
                    provider?: string;
                    model?: string;
                    error?: string;
                  };
                  if (ev.type === 'meta') {
                    if (ev.provider) usedProvider = ev.provider;
                    if (ev.model) usedModel = ev.model;
                    emit({
                      conversationId: params.conversationId,
                      messageId: assistantMsg.id,
                      type: 'meta',
                      provider: usedProvider,
                      model: usedModel,
                    });
                  } else if (ev.type === 'reasoning' && ev.delta) {
                    accReasoning += ev.delta;
                    emit({
                      conversationId: params.conversationId,
                      messageId: assistantMsg.id,
                      type: 'reasoning',
                      delta: ev.delta,
                    });
                  } else if (ev.type === 'token' && ev.delta) {
                    accContent += ev.delta;
                    emit({
                      conversationId: params.conversationId,
                      messageId: assistantMsg.id,
                      type: 'token',
                      delta: ev.delta,
                    });
                  } else if (ev.type === 'error' && ev.error) {
                    throw new Error(ev.error);
                  }
                } catch (innerErr) {
                  if (innerErr instanceof Error && innerErr.message && !innerErr.message.includes('JSON')) {
                    throw innerErr;
                  }
                }
              }
            }
          } else {
            const txt = await res.text();
            usedProvider = res.headers.get('X-Aether-Provider') || res.headers.get('X-Solver-Provider') || params.provider;
            usedModel = res.headers.get('X-Aether-Model') || res.headers.get('X-Solver-Model') || params.model;
            accContent = txt;
            emit({
              conversationId: params.conversationId,
              messageId: assistantMsg.id,
              type: 'meta',
              provider: usedProvider,
              model: usedModel,
            });
            emit({
              conversationId: params.conversationId,
              messageId: assistantMsg.id,
              type: 'token',
              delta: txt,
            });
          }

          const latest = loadMessages(params.conversationId);
          const idx = latest.findIndex((m) => m.id === assistantMsg.id);
          if (idx !== -1) {
            latest[idx] = {
              ...latest[idx],
              content: accContent || '(Пустой ответ)',
              reasoning: accReasoning || undefined,
              provider: usedProvider,
              model: usedModel,
            };
            saveMessages(params.conversationId, latest);
          }

          emit({
            conversationId: params.conversationId,
            messageId: assistantMsg.id,
            type: 'done',
            provider: usedProvider,
            model: usedModel,
          });
        } catch (err) {
          const isAbort = controller.signal.aborted;
          const errMsg = isAbort ? 'Генерация остановлена.' : (err instanceof Error ? err.message : String(err));
          const latest = loadMessages(params.conversationId);
          const idx = latest.findIndex((m) => m.id === assistantMsg.id);
          if (idx !== -1) {
            latest[idx] = {
              ...latest[idx],
              content: accContent ? `${accContent}\n\n_${errMsg}_` : `Ошибка: ${errMsg}`,
              reasoning: accReasoning || undefined,
              provider: usedProvider,
              model: usedModel,
            };
            saveMessages(params.conversationId, latest);
          }
          emit({
            conversationId: params.conversationId,
            messageId: assistantMsg.id,
            type: isAbort ? 'done' : 'error',
            error: isAbort ? undefined : errMsg,
          });
        } finally {
          activeControllers.delete(params.conversationId);
        }
      })();

      return { userMessageId: userMsg.id, assistantMessageId: assistantMsg.id };
    },

    async abortGeneration(conversationId: string): Promise<void> {
      const ctrl = activeControllers.get(conversationId);
      if (ctrl) ctrl.abort();
    },

    async resolveToolApproval(): Promise<void> {},
    async rollbackFile() {
      return { ok: false, message: 'Откат доступен в десктоп-версии Aether.' };
    },
    async pickWorkspaceFolder(): Promise<null> {
      return null;
    },
    async readWorkspaceTree() {
      return [];
    },
    async readWorkspaceFile() {
      return '';
    },
    async writeWorkspaceFile() {
      return { ok: false };
    },
    async runTerminalCommand() {
      return { exitCode: 1, stdout: '', stderr: 'Терминал доступен в десктоп-версии Aether.', durationMs: 0 };
    },
    async spawnTerminalCommand() {
      return { started: false };
    },
    async killTerminalCommand() {},
    async runArenaCompare(prompt, targets) {
      return await Promise.all(
        targets.map(async (t) => {
          const t0 = Date.now();
          try {
            const res = await fetch('/solve', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json', ...authHeaders() },
              body: JSON.stringify({ provider: t.provider, model: t.model, text: prompt }),
            });
            const txt = await res.text();
            return {
              label: t.label,
              provider: t.provider,
              model: t.model,
              content: res.ok ? txt : '',
              durationMs: Date.now() - t0,
              error: res.ok ? undefined : txt,
            };
          } catch (err) {
            return {
              label: t.label,
              provider: t.provider,
              model: t.model,
              content: '',
              durationMs: Date.now() - t0,
              error: err instanceof Error ? err.message : String(err),
            };
          }
        })
      );
    },

    async getPhoneStatus() {
      return {
        enabled: true,
        connected: true,
        host: window.location.hostname || '172.20.10.1',
        apiPort: Number(window.location.port || 8080),
        proxyPort: 8081,
        discoveredDevices: [],
      };
    },

    async setPhoneGateway() {
      return this.getPhoneStatus();
    },

    async scanPhoneDevices() {
      return this.getPhoneStatus();
    },

    async syncWithPhone() {
      return { ok: true, message: 'Вы уже работаете напрямую с сервером iPhone.' };
    },

    async listWebAccounts(): Promise<WebAccountProfile[]> {
      return [
        { id: 'gemini', service: 'gemini', label: 'Gemini Pro', url: 'https://gemini.google.com', partition: 'web', usePhoneProxy: true, domBridgeEnabled: false },
        { id: 'chatgpt', service: 'chatgpt', label: 'ChatGPT', url: 'https://chatgpt.com', partition: 'web', usePhoneProxy: true, domBridgeEnabled: false },
        { id: 'claude', service: 'claude', label: 'Claude', url: 'https://claude.ai', partition: 'web', usePhoneProxy: true, domBridgeEnabled: false },
        { id: 'deepseek', service: 'deepseek', label: 'DeepSeek', url: 'https://chat.deepseek.com', partition: 'web', usePhoneProxy: true, domBridgeEnabled: false },
      ];
    },

    async saveWebAccount() {
      return this.listWebAccounts();
    },
    async deleteWebAccount() {
      return this.listWebAccounts();
    },
    async openAccountWindow() {},
    async refreshAccountModels() {
      return this.listWebAccounts();
    },
    async clearAccountSession() {
      return this.listWebAccounts();
    },
    async configureAccountProxy() {},
    async getDomBridgeScript() {
      return '';
    },
    async getDomCaptureScript() {
      return '';
    },
    async getMcpConfig() {
      return { rawJson: '{\n  "mcpServers": {}\n}', servers: [] };
    },
    async saveMcpConfig() {
      return { ok: false, servers: [], error: 'MCP доступен в десктоп-версии Aether (Windows/macOS/Linux).' };
    },

    async getPreferences(): Promise<AppPreferences> {
      const raw = safeGet(PREFS_KEY);
      if (!raw) return { ...DEFAULT_APP_PREFERENCES };
      try {
        return { ...DEFAULT_APP_PREFERENCES, ...(JSON.parse(raw) as Partial<AppPreferences>) };
      } catch {
        return { ...DEFAULT_APP_PREFERENCES };
      }
    },

    async savePreferences(prefs: AppPreferences): Promise<AppPreferences> {
      const merged = { ...DEFAULT_APP_PREFERENCES, ...prefs };
      safeSet(PREFS_KEY, JSON.stringify(merged));
      return merged;
    },

    async testProviderConnection(provider: ProviderId) {
      const t0 = Date.now();
      try {
        const res = await this.fetchModels(provider);
        return { ok: !res.warning, latencyMs: Date.now() - t0, message: res.warning || `OK (${res.models.length} моделей)` };
      } catch (err) {
        return { ok: false, latencyMs: Date.now() - t0, message: err instanceof Error ? err.message : String(err) };
      }
    },

    async exportAllData(): Promise<string> {
      const convs = loadConversations();
      const msgs = convs.flatMap((c) => loadMessages(c.id));
      return JSON.stringify({ exportedAt: new Date().toISOString(), conversations: convs, messages: msgs }, null, 2);
    },

    async clearAllConversations(): Promise<void> {
      for (const c of loadConversations()) {
        try {
          localStorage.removeItem(MSGS_PREFIX + c.id);
        } catch {
          // ignore
        }
      }
      saveConversations([]);
    },

    onStreamEvent(handler) {
      streamListeners.add(handler);
      return () => streamListeners.delete(handler);
    },
    onToolApprovalRequest() {
      return () => {};
    },
    onPhoneStatusChange() {
      return () => {};
    },
    onTerminalChunk() {
      return () => {};
    },
    onAccountsChanged() {
      return () => {};
    },
    async skydiveOpenWidget() {
      return { ok: false };
    },
    async skydiveCloseWidget() {
      return { ok: true };
    },
    async skydiveStart() {
      return { ok: false, message: 'Skydive доступен только в Aether Desktop (Windows).' };
    },
    async skydiveStop() {
      return { ok: true };
    },
    onSkydiveEvent() {
      return () => {};
    },
    async openLocalFile() {
      return { ok: false, error: 'Доступно в Desktop-версии' };
    },
    async revealLocalFile() {
      return { ok: false };
    },
    async saveLocalFileAs() {
      return { ok: false };
    },
    async exportHtmlToPdf(html: string, suggestedName?: string) {
      const w = window.open('', '_blank');
      if (w) {
        w.document.open();
        w.document.write(html);
        w.document.close();
        setTimeout(() => w.print(), 300);
      }
      return { ok: true, name: suggestedName || 'document.pdf', path: '', sizeBytes: html.length };
    },
    async shellStart() {
      return { ok: false };
    },
    async shellWrite() {
      return { ok: false };
    },
    async shellRestart() {
      return { ok: false };
    },
    onShellOutput() {
      return () => {};
    },
  };
}
