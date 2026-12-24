import { BrowserWindow, clipboard, nativeImage, session } from 'electron';
import {
  ACCOUNT_MODEL_PRESETS,
  type ChatMessageRecord,
  type ImageAttachment,
  type WebAccountProfile,
} from '@aether/ai-core';
import type { PhoneBridge } from './phoneBridge';

export interface AccountTurnCallbacks {
  onMeta: (provider: string, model: string) => void;
  onToken: (delta: string) => void;
}

const SERVICE_META: Record<
  WebAccountProfile['service'],
  {
    inputSelectors: string[];
    sendSelectors: string[];
    responseSelectors: string[];
    stopSelectors: string[];
    modelButtonSelectors: string[];
    authHostPatterns: string[];
  }
> = {
  gemini: {
    inputSelectors: ['rich-textarea div[contenteditable="true"]', 'div.ql-editor[contenteditable="true"]', 'div[contenteditable="true"]'],
    sendSelectors: ['button.send-button', 'button[aria-label*="Send"]', 'button[aria-label*="Отправить"]', 'button[mattooltip*="Send"]'],
    responseSelectors: ['model-response .markdown', 'message-content .markdown', 'model-response'],
    stopSelectors: ['button[aria-label*="Stop"]', 'button[aria-label*="Остановить"]', 'button.stop-button'],
    modelButtonSelectors: ['button[data-test-id="bard-mode-menu-button"]', 'button.gds-mode-switch-button', 'bard-mode-switcher button'],
    authHostPatterns: ['accounts.google.com'],
  },
  chatgpt: {
    inputSelectors: ['#prompt-textarea', 'div.ProseMirror[contenteditable="true"]', 'textarea'],
    sendSelectors: ['button[data-testid="send-button"]', 'button[aria-label*="Send"]', 'button[aria-label*="Отправить"]'],
    responseSelectors: ['[data-message-author-role="assistant"] .markdown', '[data-message-author-role="assistant"]'],
    stopSelectors: ['button[data-testid="stop-button"]', 'button[aria-label*="Stop"]'],
    modelButtonSelectors: ['button[data-testid="model-switcher-dropdown-button"]', 'button[aria-label*="Model"]'],
    authHostPatterns: ['auth.openai.com', 'auth0.openai.com', '/auth/login'],
  },
  claude: {
    inputSelectors: ['div.ProseMirror[contenteditable="true"]', 'div[contenteditable="true"]'],
    sendSelectors: ['button[aria-label*="Send"]', 'button[type="submit"]'],
    responseSelectors: ['.font-claude-message', '[data-testid="chat-message-content"]'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: ['button[data-testid="model-selector-dropdown"]', 'button[aria-haspopup="menu"]'],
    authHostPatterns: ['/login', 'accounts.google.com'],
  },
  deepseek: {
    inputSelectors: ['textarea#chat-input', 'textarea'],
    sendSelectors: ['div[role="button"][aria-disabled="false"]', 'button[type="submit"]'],
    responseSelectors: ['.ds-markdown', '.markdown-body'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: ['div[role="button"]'],
    authHostPatterns: ['/sign_in', '/login'],
  },
  mistral: {
    inputSelectors: ['textarea', 'div[contenteditable="true"]'],
    sendSelectors: ['button[type="submit"]', 'button[aria-label*="Send"]'],
    responseSelectors: ['.prose', 'article'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    authHostPatterns: ['auth.mistral.ai', '/login'],
  },
  qwen: {
    inputSelectors: ['textarea', 'div[contenteditable="true"]'],
    sendSelectors: ['button[type="submit"]', 'button[aria-label*="Send"]'],
    responseSelectors: ['.markdown-body', '.prose'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    authHostPatterns: ['/login'],
  },
  perplexity: {
    inputSelectors: ['textarea', 'div[contenteditable="true"]'],
    sendSelectors: ['button[aria-label*="Submit"]', 'button[type="submit"]'],
    responseSelectors: ['.prose', 'article'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    authHostPatterns: ['/login'],
  },
  custom: {
    inputSelectors: ['textarea', 'div[contenteditable="true"]'],
    sendSelectors: ['button[type="submit"]', 'button[aria-label*="Send"]'],
    responseSelectors: ['.markdown', '.prose', 'article'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    authHostPatterns: ['/login'],
  },
};

function cleanUserAgent(raw: string): string {
  return raw.replace(/Electron\/[^\s]+\s?/g, '').replace(/Aether\/[^\s]+\s?/g, '');
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export class AccountSessionManager {
  private windows = new Map<string, BrowserWindow>();
  private lastConversationByAccount = new Map<string, string>();
  private discoveredModelsCache = new Map<string, string[]>();

  constructor(private readonly phoneBridge: PhoneBridge) {}

  async openAccountWindow(profile: WebAccountProfile): Promise<void> {
    const win = await this.ensureWindow(profile, true);
    if (win.isMinimized()) win.restore();
    win.show();
    win.focus();
  }

  async checkAccountSignedIn(profile: WebAccountProfile): Promise<boolean> {
    try {
      const ses = session.fromPartition(profile.partition);
      const cookies = await ses.cookies.get({});
      return cookies.length > 2;
    } catch {
      return false;
    }
  }

  getAccountModels(profile: WebAccountProfile): string[] {
    const base = ACCOUNT_MODEL_PRESETS[profile.service] || ACCOUNT_MODEL_PRESETS.custom;
    const extra = this.discoveredModelsCache.get(profile.id) || [];
    const merged = [...base];
    for (const m of extra) {
      if (m && !merged.some((x) => x.toLowerCase() === m.toLowerCase())) {
        merged.push(m);
      }
    }
    return merged;
  }

  async clearAccountSession(profile: WebAccountProfile): Promise<void> {
    const existing = this.windows.get(profile.id);
    if (existing && !existing.isDestroyed()) {
      existing.destroy();
    }
    this.windows.delete(profile.id);
    this.lastConversationByAccount.delete(profile.id);
    this.discoveredModelsCache.delete(profile.id);

    const ses = session.fromPartition(profile.partition);
    await ses.clearStorageData();
  }

  destroyAll(): void {
    for (const win of this.windows.values()) {
      if (!win.isDestroyed()) win.destroy();
    }
    this.windows.clear();
  }

  private async ensureWindow(profile: WebAccountProfile, show: boolean): Promise<BrowserWindow> {
    const phoneEnabled = this.phoneBridge.getStatus().enabled;
    await this.phoneBridge.applyPartitionProxy(profile.partition, phoneEnabled && profile.usePhoneProxy);

    let win = this.windows.get(profile.id);
    if (win && !win.isDestroyed()) {
      if (show) {
        win.show();
        win.focus();
      }
      return win;
    }

    win = new BrowserWindow({
      width: 1120,
      height: 780,
      show,
      title: `Aether — ${profile.label}`,
      backgroundColor: '#09090b',
      autoHideMenuBar: true,
      webPreferences: {
        partition: profile.partition,
        contextIsolation: true,
        nodeIntegration: false,
      },
    });

    win.webContents.setUserAgent(cleanUserAgent(win.webContents.getUserAgent()));

    // Keep warm in background if user closes visible window
    win.on('close', (e) => {
      if (!win?.isDestroyed() && this.windows.has(profile.id)) {
        e.preventDefault();
        win.hide();
      }
    });

    this.windows.set(profile.id, win);
    await win.loadURL(profile.url);
    return win;
  }

  private async trySelectAccountModel(
    wc: Electron.WebContents,
    meta: (typeof SERVICE_META)[WebAccountProfile['service']],
    selectedModel?: string
  ): Promise<void> {
    const clean = selectedModel?.trim();
    if (!clean || clean.toLowerCase().startsWith('auto') || meta.modelButtonSelectors.length === 0) {
      return;
    }
    try {
      await wc.executeJavaScript(`(async () => {
        const target = ${JSON.stringify(clean.toLowerCase())};
        const btnSels = ${JSON.stringify(meta.modelButtonSelectors)};
        let trigger = null;
        for (const s of btnSels) {
          const el = document.querySelector(s);
          if (el && el.offsetParent !== null) { trigger = el; break; }
        }
        if (!trigger) return false;
        const curText = (trigger.innerText || '').toLowerCase();
        if (curText.includes(target)) return true;
        trigger.click();
        await new Promise(r => setTimeout(r, 260));
        const items = Array.from(document.querySelectorAll('[role="menuitem"], [role="option"], button, li'));
        const match = items.find(el => {
          if (el === trigger || el.offsetParent === null) return false;
          const t = (el.innerText || '').trim().toLowerCase();
          return t.length > 1 && t.length < 90 && t.includes(target);
        });
        if (match) {
          match.click();
          await new Promise(r => setTimeout(r, 180));
          return true;
        }
        document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
        return false;
      })()`);
    } catch {
      // Non-fatal: continue with active model in the account session
    }
  }

  async runAccountTurn(params: {
    profile: WebAccountProfile;
    selectedModel?: string;
    conversationId: string;
    history: ChatMessageRecord[];
    prompt: string;
    images: ImageAttachment[];
    skipContextHandoff?: boolean;
    signal: AbortSignal;
    callbacks: AccountTurnCallbacks;
  }): Promise<{ content: string; provider: string; model: string }> {
    const {
      profile,
      selectedModel,
      conversationId,
      history,
      prompt,
      images,
      skipContextHandoff,
      signal,
      callbacks,
    } = params;
    const meta = SERVICE_META[profile.service] || SERVICE_META.custom;
    const displayModel =
      selectedModel && !selectedModel.toLowerCase().startsWith('auto')
        ? selectedModel
        : 'Подписка (Аккаунт)';

    callbacks.onMeta(profile.label, displayModel);

    const win = await this.ensureWindow(profile, false);
    const wc = win.webContents;

    // Wait briefly if page is still navigating
    for (let i = 0; i < 30; i++) {
      if (signal.aborted) throw new Error('Генерация остановлена.');
      if (!wc.isLoading()) break;
      await sleep(250);
    }

    // Check for login or human verification (NEVER attempt to bypass CAPTCHA/login!)
    const checkResult = (await wc.executeJavaScript(`(() => {
      const href = location.href.toLowerCase();
      const authPatterns = ${JSON.stringify(meta.authHostPatterns)};
      const needsAuth = authPatterns.some(p => href.includes(p));
      const bodyText = (document.body?.innerText || '').toLowerCase();
      const hasCaptcha = Boolean(
        document.querySelector('iframe[src*="turnstile"], iframe[src*="recaptcha"], iframe[src*="hcaptcha"], #cf-turnstile') ||
        bodyText.includes('verify you are human') ||
        bodyText.includes('подтвердите, что вы человек')
      );
      const inputSels = ${JSON.stringify(meta.inputSelectors)};
      let hasInput = false;
      for (const s of inputSels) {
        if (document.querySelector(s)) { hasInput = true; break; }
      }
      return { href, needsAuth, hasCaptcha, hasInput };
    })()`)) as { href: string; needsAuth: boolean; hasCaptcha: boolean; hasInput: boolean };

    if (checkResult.needsAuth || checkResult.hasCaptcha || !checkResult.hasInput) {
      const reason = checkResult.hasCaptcha
        ? 'сайт запросил проверку безопасности (CAPTCHA)'
        : checkResult.needsAuth
          ? 'требуется вход в аккаунт'
          : 'поле ввода чата не найдено (возможно, сессия истекла)';
      throw new Error(
        `ACCOUNT_ATTENTION:${profile.id}:Аккаунт «${profile.label}»: ${reason}. Нажмите «Открыть окно аккаунта» выше, войдите или пройдите проверку вручную и повторите отправку.`
      );
    }

    // Attempt to switch to the user's chosen sub-model inside their account
    await this.trySelectAccountModel(wc, meta, selectedModel);

    // Build prompt with context handoff if switching from another model/conversation
    const prevConv = this.lastConversationByAccount.get(profile.id);
    const prevMessages = history.slice(0, -1);
    const lastAssistant = [...prevMessages].reverse().find((m) => m.role === 'assistant');
    const switchedMidChat =
      !skipContextHandoff &&
      prevMessages.length > 0 &&
      (prevConv !== conversationId || (lastAssistant && lastAssistant.provider !== profile.label));

    let effectivePrompt = prompt.trim();
    if (switchedMidChat) {
      const snippet = prevMessages
        .slice(-6)
        .map((m) => `${m.role === 'user' ? 'Пользователь' : 'Ассистент'}: ${m.content.slice(0, 1200)}`)
        .join('\n\n');
      effectivePrompt = `Контекст предыдущих сообщений нашего диалога:\n${snippet}\n\nНовый запрос:\n${effectivePrompt || 'Посмотри изображение и помоги решить задачу.'}`;
    }

    // Count existing responses BEFORE sending
    const beforeState = (await wc.executeJavaScript(`(() => {
      const sels = ${JSON.stringify(meta.responseSelectors)};
      for (const s of sels) {
        const nodes = document.querySelectorAll(s);
        if (nodes.length > 0) {
          const last = nodes[nodes.length - 1];
          return { count: nodes.length, lastText: (last.innerText || '').trim() };
        }
      }
      return { count: 0, lastText: '' };
    })()`)) as { count: number; lastText: string };

    // Focus composer
    await wc.executeJavaScript(`(() => {
      const sels = ${JSON.stringify(meta.inputSelectors)};
      for (const s of sels) {
        const el = document.querySelector(s);
        if (el) { el.focus(); return true; }
      }
      return false;
    })()`);

    // Paste image via Electron clipboard if attached
    if (images.length > 0 && images[0].base64) {
      const raw = images[0].base64.includes('base64,')
        ? images[0].base64.slice(images[0].base64.indexOf('base64,') + 7)
        : images[0].base64;
      const img = nativeImage.createFromBuffer(Buffer.from(raw, 'base64'));
      if (!img.isEmpty()) {
        clipboard.writeImage(img);
        wc.paste();
        await sleep(500);
      }
    }

    // Inject text and click send
    const sent = (await wc.executeJavaScript(`(() => {
      const text = ${JSON.stringify(effectivePrompt || 'Реши задачу на изображении.')};
      const inputSels = ${JSON.stringify(meta.inputSelectors)};
      const sendSels = ${JSON.stringify(meta.sendSelectors)};
      let el = null;
      for (const s of inputSels) {
        const found = document.querySelector(s);
        if (found) { el = found; break; }
      }
      if (!el) return false;
      el.focus();
      if (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
        const desc = Object.getOwnPropertyDescriptor(window.HTMLTextAreaElement.prototype, 'value');
        if (desc && desc.set) desc.set.call(el, text);
        else el.value = text;
        el.dispatchEvent(new Event('input', { bubbles: true }));
      } else {
        document.execCommand('selectAll', false);
        document.execCommand('insertText', false, text);
        el.dispatchEvent(new InputEvent('input', { bubbles: true, data: text }));
      }

      setTimeout(() => {
        for (const s of sendSels) {
          const btn = document.querySelector(s);
          if (btn && !btn.disabled && btn.getAttribute('aria-disabled') !== 'true') {
            btn.click();
            return;
          }
        }
        el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, bubbles: true }));
      }, 180);
      return true;
    })()`)) as boolean;

    if (!sent) {
      throw new Error(`ACCOUNT_ATTENTION:${profile.id}:Не удалось вставить текст в «${profile.label}». Откройте окно аккаунта вручную.`);
    }

    this.lastConversationByAccount.set(profile.id, conversationId);

    // Stream deltas as the assistant block grows
    let emitted = '';
    let stableTicks = 0;
    const startedAt = Date.now();
    const maxWaitMs = 150_000;

    while (Date.now() - startedAt < maxWaitMs) {
      if (signal.aborted) throw new Error('Генерация остановлена.');
      await sleep(300);

      const snap = (await wc.executeJavaScript(`(() => {
        const sels = ${JSON.stringify(meta.responseSelectors)};
        const stopSels = ${JSON.stringify(meta.stopSelectors)};
        let generating = false;
        for (const st of stopSels) {
          const b = document.querySelector(st);
          if (b && b.offsetParent !== null) { generating = true; break; }
        }
        for (const s of sels) {
          const nodes = document.querySelectorAll(s);
          if (nodes.length > 0) {
            const last = nodes[nodes.length - 1];
            return { count: nodes.length, text: (last.innerText || '').trim(), generating };
          }
        }
        return { count: 0, text: '', generating };
      })()`)) as { count: number; text: string; generating: boolean };

      const isNewResponse = snap.count > beforeState.count || (snap.text && snap.text !== beforeState.lastText);
      if (isNewResponse && snap.text) {
        if (snap.text.length > emitted.length && snap.text.startsWith(emitted)) {
          const delta = snap.text.slice(emitted.length);
          emitted = snap.text;
          callbacks.onToken(delta);
          stableTicks = 0;
        } else if (snap.text !== emitted) {
          if (snap.text.length > emitted.length) {
            const delta = snap.text.slice(emitted.length);
            emitted = snap.text;
            callbacks.onToken(delta);
          } else {
            emitted = snap.text;
          }
          stableTicks = 0;
        } else if (!snap.generating) {
          stableTicks += 1;
          if (stableTicks >= 7) {
            break;
          }
        }
      }
    }

    if (!emitted.trim()) {
      throw new Error(
        `ACCOUNT_ATTENTION:${profile.id}:Ответ от «${profile.label}» не получен вовремя. Откройте окно аккаунта, чтобы проверить статус.`
      );
    }

    return { content: emitted, provider: profile.label, model: displayModel };
  }
}
