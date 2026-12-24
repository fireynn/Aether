import { BrowserWindow, clipboard, nativeImage, net, session } from 'electron';
import {
  ACCOUNT_MODEL_PRESETS,
  type ChatMessageRecord,
  type ImageAttachment,
  type WebAccountProfile,
} from '@aether/ai-core';
import type { PhoneBridge } from './phoneBridge';
import {
  clearAuthBrowserProfile,
  killAllExternalAuthBrowsers,
  launchIsolatedBrowserLogin,
} from './externalBrowserAuth';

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
    newChatUrl?: string;
    authHostPatterns: string[];
    authCookieNames: string[];
  }
> = {
  gemini: {
    inputSelectors: ['rich-textarea div[contenteditable="true"]', 'div.ql-editor[contenteditable="true"]', 'div[contenteditable="true"]'],
    sendSelectors: ['button.send-button', 'button[aria-label*="Send"]', 'button[aria-label*="Отправить"]', 'button[mattooltip*="Send"]'],
    responseSelectors: ['model-response .markdown', 'message-content .markdown', 'model-response'],
    stopSelectors: ['button[aria-label*="Stop"]', 'button[aria-label*="Остановить"]', 'button.stop-button'],
    modelButtonSelectors: ['button[data-test-id="bard-mode-menu-button"]', 'button.gds-mode-switch-button', 'bard-mode-switcher button'],
    newChatUrl: 'https://gemini.google.com/app',
    authHostPatterns: ['accounts.google.com'],
    authCookieNames: ['SID', '__Secure-1PSID', '__Secure-3PSID', 'SAPISID', 'SSID'],
  },
  chatgpt: {
    inputSelectors: ['#prompt-textarea', 'div.ProseMirror[contenteditable="true"]', 'textarea'],
    sendSelectors: ['button[data-testid="send-button"]', 'button[aria-label*="Send"]', 'button[aria-label*="Отправить"]'],
    responseSelectors: ['[data-message-author-role="assistant"] .markdown', '[data-message-author-role="assistant"]'],
    stopSelectors: ['button[data-testid="stop-button"]', 'button[aria-label*="Stop"]'],
    modelButtonSelectors: ['button[data-testid="model-switcher-dropdown-button"]', 'button[aria-label*="Model"]'],
    newChatUrl: 'https://chatgpt.com/',
    authHostPatterns: ['auth.openai.com', 'auth0.openai.com', '/auth/login'],
    authCookieNames: ['__Secure-next-auth.session-token', '__Secure-next-auth.session-token.0', '_puid'],
  },
  claude: {
    inputSelectors: ['div.ProseMirror[contenteditable="true"]', 'div[contenteditable="true"]'],
    sendSelectors: ['button[aria-label*="Send"]', 'button[type="submit"]'],
    responseSelectors: ['.font-claude-message', '[data-testid="chat-message-content"]'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: ['button[data-testid="model-selector-dropdown"]', 'button[aria-haspopup="menu"]'],
    newChatUrl: 'https://claude.ai/new',
    authHostPatterns: ['/login', 'accounts.google.com'],
    authCookieNames: ['sessionKey', 'lastActiveOrg'],
  },
  deepseek: {
    inputSelectors: ['textarea#chat-input', 'textarea'],
    sendSelectors: ['div[role="button"][aria-disabled="false"]', 'button[type="submit"]'],
    responseSelectors: ['.ds-markdown', '.markdown-body'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: ['div[role="button"]'],
    newChatUrl: 'https://chat.deepseek.com/',
    authHostPatterns: ['/sign_in', '/login'],
    authCookieNames: ['ds_session_id', 'userToken', 'HWSID'],
  },
  mistral: {
    inputSelectors: ['textarea', 'div[contenteditable="true"]'],
    sendSelectors: ['button[type="submit"]', 'button[aria-label*="Send"]'],
    responseSelectors: ['.prose', 'article'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    authHostPatterns: ['auth.mistral.ai', '/login'],
    authCookieNames: ['ory_kratos_session', 'session'],
  },
  qwen: {
    inputSelectors: ['textarea', 'div[contenteditable="true"]'],
    sendSelectors: ['button[type="submit"]', 'button[aria-label*="Send"]'],
    responseSelectors: ['.markdown-body', '.prose'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    authHostPatterns: ['/login'],
    authCookieNames: ['token', 'ssxmod_itna'],
  },
  perplexity: {
    inputSelectors: ['textarea', 'div[contenteditable="true"]'],
    sendSelectors: ['button[aria-label*="Submit"]', 'button[type="submit"]'],
    responseSelectors: ['.prose', 'article'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    authHostPatterns: ['/login'],
    authCookieNames: ['__Secure-next-auth.session-token', 'pplx.session-id'],
  },
  custom: {
    inputSelectors: ['textarea', 'div[contenteditable="true"]'],
    sendSelectors: ['button[type="submit"]', 'button[aria-label*="Send"]'],
    responseSelectors: ['.markdown', '.prose', 'article'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    authHostPatterns: ['/login'],
    authCookieNames: [],
  },
};

function cleanNativeElectronUA(raw: string): string {
  return raw
    .replace(/Electron\/[^\s]+\s?/g, '')
    .replace(/Aether\/[^\s]+\s?/g, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

function getDirectLoginUrl(profile: WebAccountProfile): string {
  switch (profile.service) {
    case 'gemini':
      return 'https://accounts.google.com/ServiceLogin?hl=ru&continue=https%3A%2F%2Fgemini.google.com%2Fapp';
    case 'chatgpt':
      return 'https://chatgpt.com/auth/login';
    case 'claude':
      return 'https://claude.ai/login';
    case 'deepseek':
      return 'https://chat.deepseek.com/sign_in';
    default:
      return profile.url;
  }
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export class AccountSessionManager {
  private windows = new Map<string, BrowserWindow>();
  private configuredPartitions = new Set<string>();
  private lastConversationByAccount = new Map<string, string>();
  private discoveredModelsCache = new Map<string, string[]>();
  private gstaticMirrorNeeded: boolean | null = null;
  private gstaticLastProbeAt = 0;
  private onAccountsChanged?: () => void;

  constructor(private readonly phoneBridge: PhoneBridge) {}

  private async probeGstaticMirrorNeeded(): Promise<boolean> {
    const now = Date.now();
    if (this.gstaticMirrorNeeded !== null && now - this.gstaticLastProbeAt < 60_000) {
      return this.gstaticMirrorNeeded;
    }
    const checkUrl = async (url: string): Promise<boolean> => {
      try {
        const ctrl = new AbortController();
        const t = setTimeout(() => ctrl.abort(), 2500);
        const res = await net.fetch(url, { method: 'GET', signal: ctrl.signal });
        clearTimeout(t);
        return res.status >= 200 && res.status < 500;
      } catch {
        return false;
      }
    };
    const wwwOk = await checkUrl('https://www.gstatic.com/generate_204');
    if (wwwOk) {
      this.gstaticMirrorNeeded = false;
    } else {
      const sslOk = await checkUrl('https://ssl.gstatic.com/generate_204');
      this.gstaticMirrorNeeded = sslOk;
    }
    this.gstaticLastProbeAt = Date.now();
    return this.gstaticMirrorNeeded;
  }

  private configureSessionForGoogleAuth(partition: string): void {
    if (this.configuredPartitions.has(partition)) return;
    this.configuredPartitions.add(partition);
    const ses = session.fromPartition(partition);
    // Keep JS navigator.userAgent and HTTP User-Agent 100% identical (native Chromium engine version, no Electron token)
    const nativeCleanUA = cleanNativeElectronUA(ses.getUserAgent());
    ses.setUserAgent(nativeCleanUA);

    // If www.gstatic.com is blocked/unreachable on the user's network (e.g. TLS reset/FakeIP timeout),
    // mirror static Google Sign-In/Gemini JS & CSS to ssl.gstatic.com so Google's "Next" button loads cleanly.
    ses.webRequest.onBeforeRequest({ urls: ['https://www.gstatic.com/*'] }, (details, callback) => {
      if (this.gstaticMirrorNeeded) {
        callback({
          redirectURL: details.url.replace('https://www.gstatic.com/', 'https://ssl.gstatic.com/'),
        });
        return;
      }
      callback({});
    });

    ses.webRequest.onErrorOccurred({ urls: ['https://www.gstatic.com/*'] }, () => {
      this.gstaticMirrorNeeded = true;
      this.gstaticLastProbeAt = Date.now();
    });

    // When mirroring www.gstatic.com -> ssl.gstatic.com, ensure Google's CSP allows ssl.gstatic.com everywhere
    ses.webRequest.onHeadersReceived({ urls: ['https://*.google.com/*'] }, (details, callback) => {
      if (!this.gstaticMirrorNeeded || !details.responseHeaders) {
        callback({ responseHeaders: details.responseHeaders });
        return;
      }
      const nextHeaders: Record<string, string[]> = {};
      for (const [k, vals] of Object.entries(details.responseHeaders)) {
        if (k.toLowerCase() === 'content-security-policy' && Array.isArray(vals)) {
          nextHeaders[k] = vals.map((v) =>
            v.includes('www.gstatic.com') && !v.includes('ssl.gstatic.com')
              ? v.replace(/https:\/\/www\.gstatic\.com/g, 'https://www.gstatic.com https://ssl.gstatic.com')
              : v
          );
        } else {
          nextHeaders[k] = vals;
        }
      }
      callback({ responseHeaders: nextHeaders });
    });
  }

  setOnAccountsChanged(cb: () => void): void {
    this.onAccountsChanged = cb;
  }

  async openAccountWindow(profile: WebAccountProfile): Promise<void> {
    const signed = await this.checkAccountSignedIn(profile);
    const meta = SERVICE_META[profile.service] || SERVICE_META.custom;
    const targetUrl = !signed ? getDirectLoginUrl(profile) : profile.url;

    // When NOT signed in, launch an isolated real Chrome/Edge window so Google "Next", 2FA, Passkeys & VPN work 100% natively!
    if (!signed) {
      let targetHost = 'gemini.google.com';
      try {
        targetHost = new URL(meta.newChatUrl || profile.url).hostname;
      } catch {
        targetHost = 'gemini.google.com';
      }

      const ext = await launchIsolatedBrowserLogin({
        accountId: profile.id,
        partition: profile.partition,
        loginUrl: targetUrl,
        targetHostHint: targetHost,
        authCookieNames: meta.authCookieNames,
        onCookiesSynced: (nowSigned) => {
          this.onAccountsChanged?.();
          if (nowSigned) {
            // Destroy stale pre-auth Electron window if any so next turn loads fresh with imported cookies
            const stale = this.windows.get(profile.id);
            if (stale && !stale.isDestroyed()) {
              stale.destroy();
              this.windows.delete(profile.id);
            }
          }
        },
      });
      if (ext.launched) {
        return;
      }
    }

    // Already signed in (or no Chrome/Edge installed): open Electron BrowserWindow with the synced session cookies
    const win = await this.ensureWindow(profile, true, targetUrl);
    if (!signed && profile.service === 'gemini') {
      const current = win.webContents.getURL();
      if (!current.includes('accounts.google.com') && !current.includes('gemini.google.com/app')) {
        void win.loadURL(targetUrl);
      }
    }
    if (win.isMinimized()) win.restore();
    win.show();
    win.focus();
  }

  // Honest service-specific auth cookie check (avoids false positives from Cloudflare / consent cookies)
  async checkAccountSignedIn(profile: WebAccountProfile): Promise<boolean> {
    try {
      const ses = session.fromPartition(profile.partition);
      const cookies = await ses.cookies.get({});
      if (cookies.length === 0) return false;

      const meta = SERVICE_META[profile.service] || SERVICE_META.custom;
      if (meta.authCookieNames.length > 0) {
        const cookieNames = new Set(cookies.map((c) => c.name));
        return meta.authCookieNames.some((expected) =>
          cookieNames.has(expected) || Array.from(cookieNames).some((n) => n.startsWith(expected))
        );
      }

      // Fallback for custom services: require at least one non-CF session/auth-like cookie
      return cookies.some((c) => /sess|token|auth|sid|uid|login/i.test(c.name));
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

  // Actively probe the loaded account page's model switcher to discover live models (e.g. Gemini 2.5, o3, Harbon, etc.)
  async discoverAccountModels(profile: WebAccountProfile): Promise<string[]> {
    const meta = SERVICE_META[profile.service] || SERVICE_META.custom;
    if (meta.modelButtonSelectors.length === 0) {
      return this.getAccountModels(profile);
    }

    try {
      const signed = await this.checkAccountSignedIn(profile);
      if (!signed) return this.getAccountModels(profile);

      const win = await this.ensureWindow(profile, false);
      const wc = win.webContents;
      for (let i = 0; i < 20; i++) {
        if (!wc.isLoading()) break;
        await sleep(250);
      }

      const found = (await wc.executeJavaScript(`(async () => {
        const btnSels = ${JSON.stringify(meta.modelButtonSelectors)};
        let trigger = null;
        for (const s of btnSels) {
          const el = document.querySelector(s);
          if (el && el.offsetParent !== null) { trigger = el; break; }
        }
        if (!trigger) return [];
        const names = [];
        const curLabel = (trigger.innerText || '').split('\\n')[0].trim();
        if (curLabel && curLabel.length >= 2 && curLabel.length <= 42) names.push(curLabel);

        trigger.click();
        await new Promise(r => setTimeout(r, 320));
        const items = Array.from(document.querySelectorAll('[role="menuitem"], [role="option"], [role="menuitemradio"]'));
        for (const item of items) {
          if (item.offsetParent === null) continue;
          const firstLine = (item.innerText || '').split('\\n').map(x => x.trim()).filter(Boolean)[0] || '';
          if (firstLine.length >= 2 && firstLine.length <= 42 && !/upgrade|plus|pro plan|settings|log out|выйти/i.test(firstLine)) {
            names.push(firstLine);
          }
        }
        document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
        return Array.from(new Set(names)).slice(0, 14);
      })()`)) as string[];

      if (Array.isArray(found) && found.length > 0) {
        this.discoveredModelsCache.set(profile.id, found);
        this.onAccountsChanged?.();
      }
    } catch {
      // Non-fatal
    }
    return this.getAccountModels(profile);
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
    clearAuthBrowserProfile(profile.id);
    this.onAccountsChanged?.();
  }

  destroyAll(): void {
    killAllExternalAuthBrowsers();
    for (const win of this.windows.values()) {
      if (!win.isDestroyed()) win.destroy();
    }
    this.windows.clear();
  }

  private async ensureWindow(
    profile: WebAccountProfile,
    show: boolean,
    initialUrl?: string
  ): Promise<BrowserWindow> {
    await this.probeGstaticMirrorNeeded();
    this.configureSessionForGoogleAuth(profile.partition);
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
      title: profile.service === 'gemini' ? 'Вход в Google — Aether' : `Aether — ${profile.label}`,
      backgroundColor: '#09090b',
      autoHideMenuBar: true,
      webPreferences: {
        partition: profile.partition,
        contextIsolation: true,
        nodeIntegration: false,
        sandbox: true,
      },
    });

    const cleanUa = cleanNativeElectronUA(win.webContents.getUserAgent());
    win.webContents.setUserAgent(cleanUa);

    // Allow OAuth popups (e.g. "Continue with Google" in ChatGPT/Claude/Perplexity) inside the same partition
    win.webContents.setWindowOpenHandler(() => {
      return {
        action: 'allow',
        overrideBrowserWindowOptions: {
          width: 560,
          height: 700,
          autoHideMenuBar: true,
          backgroundColor: '#09090b',
          webPreferences: {
            partition: profile.partition,
            contextIsolation: true,
            nodeIntegration: false,
            sandbox: true,
          },
        },
      };
    });

    win.webContents.on('did-create-window', (childWin) => {
      childWin.webContents.setUserAgent(cleanNativeElectronUA(childWin.webContents.getUserAgent()));
      childWin.on('closed', () => {
        this.onAccountsChanged?.();
      });
    });

    // Refresh sign-in status live whenever navigation finishes or user closes the login window
    win.webContents.on('did-finish-load', () => {
      this.onAccountsChanged?.();
    });
    win.webContents.on('did-navigate', () => {
      this.onAccountsChanged?.();
    });

    win.on('close', (e) => {
      if (!win?.isDestroyed() && this.windows.has(profile.id)) {
        e.preventDefault();
        win.hide();
        this.onAccountsChanged?.();
        void this.discoverAccountModels(profile);
      }
    });

    this.windows.set(profile.id, win);
    await win.loadURL(initialUrl || profile.url);
    return win;
  }

  private async clickStopOnPage(
    wc: Electron.WebContents,
    meta: (typeof SERVICE_META)[WebAccountProfile['service']]
  ): Promise<void> {
    try {
      await wc.executeJavaScript(`(() => {
        const stopSels = ${JSON.stringify(meta.stopSelectors)};
        for (const s of stopSels) {
          const btn = document.querySelector(s);
          if (btn && btn.offsetParent !== null) { btn.click(); return true; }
        }
        return false;
      })()`);
    } catch {
      // ignore
    }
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
        const items = Array.from(document.querySelectorAll('[role="menuitem"], [role="option"], [role="menuitemradio"], button, li'));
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
      // Non-fatal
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
    startFreshChat?: boolean;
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
      startFreshChat,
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

    // Optional fresh web thread when switching to a brand-new conversation
    const prevConv = this.lastConversationByAccount.get(profile.id);
    if (startFreshChat && !skipContextHandoff && prevConv !== conversationId && meta.newChatUrl) {
      try {
        await win.loadURL(meta.newChatUrl);
        await sleep(500);
      } catch {
        // continue on existing page
      }
    }

    for (let i = 0; i < 30; i++) {
      if (signal.aborted) throw new Error('Генерация остановлена.');
      if (!wc.isLoading()) break;
      await sleep(250);
    }

    // Check for login or human verification (NEVER bypass CAPTCHA/login!)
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

    await this.trySelectAccountModel(wc, meta, selectedModel);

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

    await wc.executeJavaScript(`(() => {
      const sels = ${JSON.stringify(meta.inputSelectors)};
      for (const s of sels) {
        const el = document.querySelector(s);
        if (el) { el.focus(); return true; }
      }
      return false;
    })()`);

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

    let emitted = '';
    let stableTicks = 0;
    const startedAt = Date.now();
    const maxWaitMs = 150_000;

    while (Date.now() - startedAt < maxWaitMs) {
      if (signal.aborted) {
        await this.clickStopOnPage(wc, meta);
        throw new Error('Генерация остановлена.');
      }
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
