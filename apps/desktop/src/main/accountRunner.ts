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

export interface ThreadUrlStore {
  get(conversationId: string, accountId: string): string | null;
  set(conversationId: string, accountId: string, url: string): void;
  clearAccount(accountId: string): void;
}

const DEEP_QUERY_HELPER_JS = `
function deepQueryAll(root, selector) {
  const results = [];
  try { results.push(...root.querySelectorAll(selector)); } catch (_) {}
  const stack = [root];
  while (stack.length > 0) {
    const cur = stack.pop();
    if (!cur || !cur.querySelectorAll) continue;
    const elems = cur.querySelectorAll('*');
    for (const el of elems) {
      if (el.shadowRoot) {
        try { results.push(...el.shadowRoot.querySelectorAll(selector)); } catch (_) {}
        stack.push(el.shadowRoot);
      }
    }
  }
  return results;
}
function findBestEditor(inputSels) {
  for (const s of inputSels) {
    const nodes = deepQueryAll(document, s);
    for (const el of nodes) {
      if (el.disabled || el.getAttribute('aria-disabled') === 'true') continue;
      if (el.isContentEditable || el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
        const r = el.getBoundingClientRect();
        if (r.width > 10 && r.height > 8) return el;
      }
    }
  }
  const all = deepQueryAll(document, 'textarea, [contenteditable], [role="textbox"]');
  let best = null;
  let bestScore = -1;
  for (const el of all) {
    if (el.disabled || el.getAttribute('aria-disabled') === 'true') continue;
    if (!el.isContentEditable && el.tagName !== 'TEXTAREA' && el.getAttribute('role') !== 'textbox') continue;
    const r = el.getBoundingClientRect();
    if (r.width < 20 || r.height < 10) continue;
    const score = r.top + r.width * 0.25;
    if (score > bestScore) { bestScore = score; best = el; }
  }
  return best;
}
`;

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
    inputSelectors: [
      'rich-textarea .ql-editor',
      'rich-textarea [contenteditable]',
      'div.ql-editor',
      '[role="textbox"]',
      '[aria-label*="Спросить"]',
      '[aria-label*="Ask"]',
      '[aria-label*="Введите"]',
      '[contenteditable]',
      'textarea',
    ],
    sendSelectors: [
      'button.send-button',
      'button[aria-label*="Отправить"]',
      'button[aria-label*="Send"]',
      'button[mattooltip*="Send"]',
      'button[mattooltip*="Отправить"]',
      '.send-button-container button',
    ],
    responseSelectors: [
      'model-response .markdown',
      'message-content .markdown',
      'response-container .markdown',
      '.response-container-content .markdown',
      'model-response',
      'message-content',
    ],
    stopSelectors: [
      'button[aria-label*="Stop"]',
      'button[aria-label*="Остановить"]',
      'button.stop-button',
      '.stop-icon',
    ],
    modelButtonSelectors: [
      'button[data-test-id="bard-mode-menu-button"]',
      'button.gds-mode-switch-button',
      'bard-mode-switcher button',
      '[data-test-id="logo-pill-btn"]',
      'header button',
    ],
    newChatUrl: 'https://gemini.google.com/app',
    authHostPatterns: ['accounts.google.com'],
    authCookieNames: ['SID', '__Secure-1PSID', '__Secure-3PSID', 'SAPISID', 'SSID'],
  },
  chatgpt: {
    inputSelectors: ['#prompt-textarea', 'div.ProseMirror', '[contenteditable]', 'textarea'],
    sendSelectors: ['button[data-testid="send-button"]', 'button[aria-label*="Send"]', 'button[aria-label*="Отправить"]'],
    responseSelectors: ['[data-message-author-role="assistant"] .markdown', '[data-message-author-role="assistant"]'],
    stopSelectors: ['button[data-testid="stop-button"]', 'button[aria-label*="Stop"]'],
    modelButtonSelectors: ['button[data-testid="model-switcher-dropdown-button"]', 'button[aria-label*="Model"]'],
    newChatUrl: 'https://chatgpt.com/',
    authHostPatterns: ['auth.openai.com', 'auth0.openai.com', '/auth/login'],
    authCookieNames: ['__Secure-next-auth.session-token', '__Secure-next-auth.session-token.0', '_puid'],
  },
  claude: {
    inputSelectors: ['div.ProseMirror', '[contenteditable]', 'textarea'],
    sendSelectors: ['button[aria-label*="Send"]', 'button[aria-label*="Отправить"]', 'button[type="submit"]'],
    responseSelectors: ['.font-claude-message', '[data-testid="chat-message-content"]'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: ['button[data-testid="model-selector-dropdown"]', 'button[aria-haspopup="menu"]'],
    newChatUrl: 'https://claude.ai/new',
    authHostPatterns: ['/login', 'accounts.google.com'],
    authCookieNames: ['sessionKey', 'lastActiveOrg'],
  },
  deepseek: {
    inputSelectors: ['textarea#chat-input', 'textarea[placeholder]', 'textarea', '[contenteditable]'],
    sendSelectors: ['div[role="button"][aria-disabled="false"]', 'button[type="submit"]'],
    responseSelectors: ['.ds-markdown', '.markdown-body'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: ['div[role="button"]'],
    newChatUrl: 'https://chat.deepseek.com/',
    authHostPatterns: ['/sign_in', '/login'],
    authCookieNames: ['ds_session_id', 'userToken', 'HWSID'],
  },
  mistral: {
    inputSelectors: ['textarea', '[contenteditable]'],
    sendSelectors: ['button[type="submit"]', 'button[aria-label*="Send"]'],
    responseSelectors: ['.prose', 'article'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    newChatUrl: 'https://chat.mistral.ai/chat',
    authHostPatterns: ['auth.mistral.ai', '/login'],
    authCookieNames: ['ory_kratos_session', 'session'],
  },
  qwen: {
    inputSelectors: ['textarea', '[contenteditable]'],
    sendSelectors: ['button[type="submit"]', 'button[aria-label*="Send"]'],
    responseSelectors: ['.markdown-body', '.prose'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    newChatUrl: 'https://chat.qwen.ai/',
    authHostPatterns: ['/login'],
    authCookieNames: ['token', 'ssxmod_itna'],
  },
  perplexity: {
    inputSelectors: ['textarea', '[contenteditable]'],
    sendSelectors: ['button[aria-label*="Submit"]', 'button[type="submit"]'],
    responseSelectors: ['.prose', 'article'],
    stopSelectors: ['button[aria-label*="Stop"]'],
    modelButtonSelectors: [],
    newChatUrl: 'https://www.perplexity.ai/',
    authHostPatterns: ['/login'],
    authCookieNames: ['__Secure-next-auth.session-token', 'pplx.session-id'],
  },
  custom: {
    inputSelectors: ['textarea', '[contenteditable]'],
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

function normalizeUrlForCompare(raw: string): string {
  try {
    const u = new URL(raw);
    return `${u.origin}${u.pathname.replace(/\/+$/, '')}`;
  } catch {
    return raw.trim().replace(/\/+$/, '');
  }
}

function isConcreteThreadUrl(service: WebAccountProfile['service'], rawUrl: string): boolean {
  try {
    const u = new URL(rawUrl);
    const p = u.pathname.replace(/\/+$/, '');
    switch (service) {
      case 'gemini':
        return /^\/app\/[a-zA-Z0-9_-]{4,}/.test(p);
      case 'chatgpt':
        return /^\/c\/[a-zA-Z0-9_-]{4,}/.test(p);
      case 'claude':
        return /^\/chat\/[a-zA-Z0-9_-]{4,}/.test(p);
      case 'deepseek':
        return /^\/a\/chat\/s\/[a-zA-Z0-9_-]{4,}/.test(p);
      case 'perplexity':
        return /^\/search\/.+/.test(p);
      case 'mistral':
        return /^\/chat\/[a-zA-Z0-9_-]{4,}/.test(p);
      default:
        return false;
    }
  } catch {
    return false;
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
  private threadStore?: ThreadUrlStore;
  private onAccountsChanged?: () => void;
  private onModelsDiscovered?: (accountId: string, models: string[]) => void;

  constructor(private readonly phoneBridge: PhoneBridge) {}

  setThreadUrlStore(store: ThreadUrlStore): void {
    this.threadStore = store;
  }

  setOnAccountsChanged(cb: () => void): void {
    this.onAccountsChanged = cb;
  }

  setOnModelsDiscovered(cb: (accountId: string, models: string[]) => void): void {
    this.onModelsDiscovered = cb;
  }

  getDiscoveredModels(accountId: string): string[] {
    return this.discoveredModelsCache.get(accountId) || [];
  }

  private async probeGstaticMirrorNeeded(): Promise<boolean> {
    const now = Date.now();
    if (this.gstaticMirrorNeeded !== null && now - this.gstaticLastProbeAt < 60_000) {
      return this.gstaticMirrorNeeded;
    }
    const checkUrl = async (url: string): Promise<boolean> => {
      try {
        const ctrl = new AbortController();
        const t = setTimeout(() => ctrl.abort(), 2200);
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
    const nativeCleanUA = cleanNativeElectronUA(ses.getUserAgent());
    ses.setUserAgent(nativeCleanUA);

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

  async openAccountWindow(profile: WebAccountProfile): Promise<void> {
    const signed = await this.checkAccountSignedIn(profile);
    const meta = SERVICE_META[profile.service] || SERVICE_META.custom;
    const targetUrl = !signed ? getDirectLoginUrl(profile) : profile.url;

    // Launch real isolated Chrome/Edge for login so Google "Next" works 100% (with AND without VPN!)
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
            const stale = this.windows.get(profile.id);
            if (stale && !stale.isDestroyed()) {
              stale.destroy();
              this.windows.delete(profile.id);
            }
          }
        },
        onLoginCompleted: () => {
          // Immediately discover REAL models in the user's account right after login finishes!
          setTimeout(() => {
            void this.discoverAccountModels(profile);
          }, 900);
        },
      });
      if (ext.launched) {
        return;
      }
    }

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

      return cookies.some((c) => /sess|token|auth|sid|uid|login/i.test(c.name));
    } catch {
      return false;
    }
  }

  getAccountModels(profile: WebAccountProfile): string[] {
    const discovered = this.discoveredModelsCache.get(profile.id);
    if (discovered && discovered.length > 0) {
      return discovered;
    }
    return ACCOUNT_MODEL_PRESETS[profile.service] || ACCOUNT_MODEL_PRESETS.custom;
  }

  // Live Shadow-DOM model scraper (supports Gemini 2026 Helium/Neon/Carbon, ChatGPT, Claude, DeepSeek)
  async discoverAccountModels(profile: WebAccountProfile): Promise<string[]> {
    const meta = SERVICE_META[profile.service] || SERVICE_META.custom;
    if (meta.modelButtonSelectors.length === 0) {
      return this.getAccountModels(profile);
    }

    try {
      const signed = await this.checkAccountSignedIn(profile);
      if (!signed) return this.getAccountModels(profile);

      const win = await this.ensureWindow(profile, false, meta.newChatUrl || profile.url);
      const wc = win.webContents;
      for (let i = 0; i < 30; i++) {
        if (!wc.isLoading()) break;
        await sleep(250);
      }
      await sleep(1200);

      const isGemini = profile.service === 'gemini';
      const found = (await wc.executeJavaScript(`(async () => {
        ${DEEP_QUERY_HELPER_JS}
        const btnSels = ${JSON.stringify(meta.modelButtonSelectors)};
        const isGemini = ${isGemini ? 'true' : 'false'};
        let trigger = null;
        for (const s of btnSels) {
          const nodes = deepQueryAll(document, s);
          for (const el of nodes) {
            const r = el.getBoundingClientRect();
            const t = (el.innerText || el.textContent || '').trim();
            if (r.width > 20 && r.height > 16 && r.top < 150) {
              if (isGemini) {
                if (/gemini|helium|neon|carbon|flash|pro|авто/i.test(t) && t.length < 48) { trigger = el; break; }
              } else if (t.length > 0 && t.length < 48) {
                trigger = el; break;
              }
            }
          }
          if (trigger) break;
        }
        if (!trigger && isGemini) {
          const allBtns = deepQueryAll(document, 'button, [role="button"]');
          for (const b of allBtns) {
            const r = b.getBoundingClientRect();
            const t = (b.innerText || b.textContent || '').trim();
            if (r.top < 140 && r.width > 40 && /gemini/i.test(t) && t.length < 48) {
              trigger = b; break;
            }
          }
        }
        if (!trigger) return [];

        trigger.click();
        await new Promise(r => setTimeout(r, 550));

        const items = deepQueryAll(document, '[role="menuitem"], [role="option"], [role="menuitemradio"], .mat-mdc-menu-item, [data-test-id*="mode"] button, [role="menu"] button');
        const out = [];
        const seen = new Set();
        for (const el of items) {
          const r = el.getBoundingClientRect();
          if (r.width < 60 || r.height < 24) continue;
          const htmlLow = (el.innerHTML || '').toLowerCase();
          const isLocked = el.disabled || el.getAttribute('aria-disabled') === 'true' || htmlLow.includes('>lock<') || htmlLow.includes('lock_outline') || htmlLow.includes('data-mat-icon-name="lock"');
          if (isLocked) continue;
          const lines = (el.innerText || '').split('\\n').map(x => x.trim()).filter(Boolean);
          if (lines.length === 0) continue;
          const title = lines[0];
          if (title.length < 2 || title.length > 48) continue;
          if (/уровень рассуждений|upgrade|plus|pro plan|settings|настройки|log out|sign out|выйти|подписк/i.test(title)) continue;
          let label = title;
          if (lines.length >= 2 && lines[1].length >= 2 && lines[1].length <= 24 && !lines[1].includes('...')) {
            label = title + ' · ' + lines[1];
          }
          const key = label.toLowerCase();
          if (!seen.has(key)) { seen.add(key); out.push(label); }
        }
        document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true }));
        const backdrop = document.querySelector('.cdk-overlay-backdrop');
        if (backdrop) backdrop.click();
        return out.slice(0, 16);
      })()`)) as string[];

      if (Array.isArray(found) && found.length > 0) {
        this.discoveredModelsCache.set(profile.id, found);
        this.onModelsDiscovered?.(profile.id, found);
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
    this.threadStore?.clearAccount(profile.id);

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
      title: profile.service === 'gemini' ? 'Google (Gemini) — Aether' : `Aether — ${profile.label}`,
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
        ${DEEP_QUERY_HELPER_JS}
        const stopSels = ${JSON.stringify(meta.stopSelectors)};
        for (const s of stopSels) {
          const btns = deepQueryAll(document, s);
          for (const btn of btns) {
            const r = btn.getBoundingClientRect();
            if (r.width > 8 && r.height > 8) { btn.click(); return true; }
          }
        }
        return false;
      })()`);
    } catch {
      // ignore
    }
  }

  private async trySelectAccountModel(
    wc: Electron.WebContents,
    service: WebAccountProfile['service'],
    meta: (typeof SERVICE_META)[WebAccountProfile['service']],
    selectedModel?: string
  ): Promise<void> {
    const clean = selectedModel?.trim();
    if (
      !clean ||
      clean.toLowerCase().startsWith('auto') ||
      clean.toLowerCase().startsWith('авто') ||
      meta.modelButtonSelectors.length === 0
    ) {
      return;
    }
    const parts = clean
      .split('·')
      .map((s) => s.trim().toLowerCase())
      .filter((s) => s.length > 1);
    if (parts.length === 0) return;

    try {
      await wc.executeJavaScript(`(async () => {
        ${DEEP_QUERY_HELPER_JS}
        const parts = ${JSON.stringify(parts)};
        const btnSels = ${JSON.stringify(meta.modelButtonSelectors)};
        const isGemini = ${service === 'gemini' ? 'true' : 'false'};
        let trigger = null;
        for (const s of btnSels) {
          const nodes = deepQueryAll(document, s);
          for (const el of nodes) {
            const r = el.getBoundingClientRect();
            const t = (el.innerText || el.textContent || '').trim();
            if (r.width > 20 && r.height > 16 && r.top < 150) {
              if (isGemini) {
                if (/gemini|helium|neon|carbon|flash|pro|авто/i.test(t) && t.length < 48) { trigger = el; break; }
              } else if (t.length > 0 && t.length < 48) {
                trigger = el; break;
              }
            }
          }
          if (trigger) break;
        }
        if (!trigger) return false;
        const curText = (trigger.innerText || '').toLowerCase();
        if (parts.some(p => p.length > 2 && curText.includes(p))) return true;
        trigger.click();
        await new Promise(r => setTimeout(r, 320));
        const items = deepQueryAll(document, '[role="menuitem"], [role="option"], [role="menuitemradio"], .mat-mdc-menu-item, [role="menu"] button');
        for (const el of items) {
          if (el === trigger) continue;
          const r = el.getBoundingClientRect();
          if (r.width < 40 || r.height < 20) continue;
          const t = (el.innerText || '').trim().toLowerCase();
          if (t && parts.some(p => t.includes(p))) {
            el.click();
            await new Promise(r => setTimeout(r, 220));
            return true;
          }
        }
        document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true }));
        const backdrop = document.querySelector('.cdk-overlay-backdrop');
        if (backdrop) backdrop.click();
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
      signal,
      callbacks,
    } = params;
    const meta = SERVICE_META[profile.service] || SERVICE_META.custom;
    const isAutoModel =
      !selectedModel ||
      selectedModel.toLowerCase().startsWith('auto') ||
      selectedModel.toLowerCase().startsWith('авто');
    const displayModel = isAutoModel ? 'Авто' : selectedModel!;

    callbacks.onMeta(profile.label, displayModel);

    // 1-to-1 Persistent Thread URL Mapping: zero duplicate chat spam!
    const savedThreadUrl = this.threadStore?.get(conversationId, profile.id) || null;
    const desiredInitialUrl = savedThreadUrl || meta.newChatUrl || profile.url;
    const win = await this.ensureWindow(profile, false, desiredInitialUrl);
    const wc = win.webContents;

    const currentUrl = wc.getURL();
    if (savedThreadUrl) {
      // Resume the EXACT saved remote thread for this Aether chat if not already on it
      if (normalizeUrlForCompare(currentUrl) !== normalizeUrlForCompare(savedThreadUrl)) {
        try {
          await win.loadURL(savedThreadUrl);
        } catch {
          // continue
        }
      }
    } else {
      // Brand new Aether chat: ONLY open newChatUrl if currently inside a DIFFERENT older thread!
      const onOldThread = isConcreteThreadUrl(profile.service, currentUrl);
      const onAuthPage = meta.authHostPatterns.some((p) => currentUrl.toLowerCase().includes(p));
      if ((onOldThread || onAuthPage || !currentUrl || currentUrl === 'about:blank') && meta.newChatUrl) {
        try {
          await win.loadURL(meta.newChatUrl);
        } catch {
          // continue
        }
      }
    }

    for (let i = 0; i < 35; i++) {
      if (signal.aborted) throw new Error('Генерация остановлена.');
      if (!wc.isLoading()) break;
      await sleep(250);
    }

    // Wait up to 8s for SPA input box (using Shadow DOM + isContentEditable + collapsed-bar activation!)
    let checkResult: { href: string; needsAuth: boolean; hasCaptcha: boolean; hasInput: boolean } = {
      href: '',
      needsAuth: false,
      hasCaptcha: false,
      hasInput: false,
    };

    for (let attempt = 0; attempt < 20; attempt++) {
      if (signal.aborted) throw new Error('Генерация остановлена.');
      checkResult = (await wc.executeJavaScript(`(() => {
        ${DEEP_QUERY_HELPER_JS}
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
        let editor = findBestEditor(inputSels);
        if (!editor) {
          const placeholders = deepQueryAll(document, 'rich-textarea, [placeholder], [data-placeholder], [aria-label*="Спросить"], [aria-label*="Ask"], [aria-label*="Введите"]');
          for (const p of placeholders) {
            const r = p.getBoundingClientRect();
            if (r.width > 40 && r.height > 16) { p.click(); break; }
          }
          editor = findBestEditor(inputSels);
        }
        return { href, needsAuth, hasCaptcha, hasInput: Boolean(editor) };
      })()`)) as typeof checkResult;

      if (checkResult.needsAuth || checkResult.hasCaptcha || checkResult.hasInput) break;
      await sleep(400);
    }

    if (checkResult.needsAuth || checkResult.hasCaptcha || !checkResult.hasInput) {
      const reason = checkResult.hasCaptcha
        ? 'сайт запросил проверку безопасности (CAPTCHA)'
        : checkResult.needsAuth
          ? 'требуется вход в аккаунт'
          : 'поле ввода чата не найдено (возможно, сессия истекла или страница не догрузилась)';
      throw new Error(
        `ACCOUNT_ATTENTION:${profile.id}:Аккаунт «${profile.label}»: ${reason}. Нажмите «Открыть окно аккаунта» выше, проверьте чат и повторите отправку.`
      );
    }

    await this.trySelectAccountModel(wc, profile.service, meta, selectedModel);

    // Only prepend brief context if this Aether chat has NO saved thread in this service yet AND had prior messages in another provider
    const prevMessages = history.slice(0, -1);
    const shouldCarryContext = !savedThreadUrl && !skipContextHandoff && prevMessages.length > 0;
    let effectivePrompt = prompt.trim();
    if (shouldCarryContext) {
      const snippet = prevMessages
        .slice(-4)
        .map((m) => `${m.role === 'user' ? 'Пользователь' : 'Ассистент'}: ${m.content.slice(0, 900)}`)
        .join('\n\n');
      effectivePrompt = `Контекст предыдущих сообщений:\n${snippet}\n\nЗапрос:\n${effectivePrompt || 'Посмотри изображение и помоги.'}`;
    }

    const beforeState = (await wc.executeJavaScript(`(() => {
      ${DEEP_QUERY_HELPER_JS}
      const sels = ${JSON.stringify(meta.responseSelectors)};
      for (const s of sels) {
        const nodes = deepQueryAll(document, s);
        if (nodes.length > 0) {
          const last = nodes[nodes.length - 1];
          return { count: nodes.length, lastText: (last.innerText || last.textContent || '').trim() };
        }
      }
      return { count: 0, lastText: '' };
    })()`)) as { count: number; lastText: string };

    await wc.executeJavaScript(`(() => {
      ${DEEP_QUERY_HELPER_JS}
      const el = findBestEditor(${JSON.stringify(meta.inputSelectors)});
      if (el) { el.click(); el.focus(); return true; }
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
      ${DEEP_QUERY_HELPER_JS}
      const text = ${JSON.stringify(effectivePrompt || 'Реши задачу на изображении.')};
      const inputSels = ${JSON.stringify(meta.inputSelectors)};
      const sendSels = ${JSON.stringify(meta.sendSelectors)};
      const el = findBestEditor(inputSels);
      if (!el) return false;
      el.click();
      el.focus();

      if (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
        const proto = el.tagName === 'TEXTAREA' ? window.HTMLTextAreaElement.prototype : window.HTMLInputElement.prototype;
        const desc = Object.getOwnPropertyDescriptor(proto, 'value');
        if (desc && desc.set) desc.set.call(el, text);
        else el.value = text;
        el.dispatchEvent(new Event('input', { bubbles: true }));
        el.dispatchEvent(new Event('change', { bubbles: true }));
      } else {
        try {
          document.execCommand('selectAll', false);
          document.execCommand('insertText', false, text);
        } catch (_) {
          el.innerText = text;
        }
        if (!(el.innerText || el.textContent || '').trim()) {
          el.textContent = text;
        }
        el.dispatchEvent(new InputEvent('input', { bubbles: true, data: text, inputType: 'insertText' }));
        el.dispatchEvent(new Event('change', { bubbles: true }));
      }

      function triggerSend() {
        for (const s of sendSels) {
          const btns = deepQueryAll(document, s);
          for (const btn of btns) {
            const r = btn.getBoundingClientRect();
            if (r.width > 12 && r.height > 12 && !btn.disabled && btn.getAttribute('aria-disabled') !== 'true') {
              btn.click();
              return true;
            }
          }
        }
        const allBtns = deepQueryAll(document, 'button, [role="button"]');
        for (const b of allBtns) {
          const r = b.getBoundingClientRect();
          const lbl = ((b.getAttribute('aria-label') || '') + ' ' + (b.getAttribute('mattooltip') || '') + ' ' + (b.innerText || '')).toLowerCase();
          if (r.top > 250 && r.width > 16 && !b.disabled && b.getAttribute('aria-disabled') !== 'true' && /send|отправ|submit|arrow_upward/i.test(lbl)) {
            b.click();
            return true;
          }
        }
        el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true }));
        return true;
      }

      setTimeout(() => {
        triggerSend();
        // Safety net: if text still sits in editor 450ms later, dispatch Enter
        setTimeout(() => {
          const stillHasText = el.tagName === 'TEXTAREA' || el.tagName === 'INPUT'
            ? Boolean((el.value || '').trim())
            : Boolean((el.innerText || el.textContent || '').trim());
          if (stillHasText) {
            el.focus();
            el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true }));
          }
        }, 450);
      }, 220);
      return true;
    })()`)) as boolean;

    if (!sent) {
      throw new Error(`ACCOUNT_ATTENTION:${profile.id}:Не удалось вставить текст в «${profile.label}». Откройте окно аккаунта вручную.`);
    }

    this.lastConversationByAccount.set(profile.id, conversationId);

    let emitted = '';
    let stableTicks = 0;
    let urlSaved = Boolean(savedThreadUrl);
    const startedAt = Date.now();
    const maxWaitMs = 120_000;
    const noResponseTimeoutMs = 24_000;

    while (Date.now() - startedAt < maxWaitMs) {
      if (signal.aborted) {
        await this.clickStopOnPage(wc, meta);
        throw new Error('Генерация остановлена.');
      }
      await sleep(300);

      // Capture the concrete thread URL once the SPA creates/navigates to it so future messages NEVER spam new chats!
      if (!urlSaved) {
        const liveUrl = wc.getURL();
        if (isConcreteThreadUrl(profile.service, liveUrl)) {
          this.threadStore?.set(conversationId, profile.id, liveUrl);
          urlSaved = true;
        }
      }

      const snap = (await wc.executeJavaScript(`(() => {
        ${DEEP_QUERY_HELPER_JS}
        const sels = ${JSON.stringify(meta.responseSelectors)};
        const stopSels = ${JSON.stringify(meta.stopSelectors)};
        let generating = false;
        for (const st of stopSels) {
          const btns = deepQueryAll(document, st);
          for (const b of btns) {
            const r = b.getBoundingClientRect();
            if (r.width > 8 && r.height > 8) { generating = true; break; }
          }
          if (generating) break;
        }
        for (const s of sels) {
          const nodes = deepQueryAll(document, s);
          if (nodes.length > 0) {
            const last = nodes[nodes.length - 1];
            return { count: nodes.length, text: (last.innerText || last.textContent || '').trim(), generating };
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
          if (stableTicks >= 6) {
            break;
          }
        }
      } else if (!snap.generating && Date.now() - startedAt > noResponseTimeoutMs) {
        break;
      }
    }

    // Final check to persist concrete thread URL after completion
    if (!urlSaved) {
      const finalUrl = wc.getURL();
      if (isConcreteThreadUrl(profile.service, finalUrl)) {
        this.threadStore?.set(conversationId, profile.id, finalUrl);
      }
    }

    if (!emitted) {
      throw new Error(
        `ACCOUNT_ATTENTION:${profile.id}:«${profile.label}» не вернул ответ за 24 сек. Нажмите «Открыть окно аккаунта» и проверьте, отправилось ли сообщение.`
      );
    }

    return { content: emitted, provider: profile.label, model: displayModel };
  }
}
