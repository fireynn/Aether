import crypto from 'node:crypto';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { spawn, type ChildProcess } from 'node:child_process';
import { app, net as electronNet, session, type CookiesSetDetails } from 'electron';

interface CdpCookie {
  name: string;
  value: string;
  domain: string;
  path?: string;
  expires?: number;
  httpOnly?: boolean;
  secure?: boolean;
  sameSite?: 'Strict' | 'Lax' | 'None';
}

interface CdpTarget {
  id: string;
  type: string;
  url?: string;
  webSocketDebuggerUrl?: string;
}

export interface ExternalAuthOptions {
  accountId: string;
  partition: string;
  loginUrl: string;
  targetHostHint: string;
  authCookieNames: string[];
  onCookiesSynced?: (signedIn: boolean) => void;
  onLoginCompleted?: () => void;
}

const activeAuthProcs = new Map<string, ChildProcess>();

export function findInstalledChromiumBrowser(): string | null {
  const candidates: string[] = [];

  if (process.platform === 'win32') {
    const localAppData = process.env.LOCALAPPDATA || '';
    const programFiles = process.env.PROGRAMFILES || 'C:\\Program Files';
    const programFilesX86 = process.env['PROGRAMFILES(X86)'] || 'C:\\Program Files (x86)';

    candidates.push(
      path.join(programFiles, 'Google', 'Chrome', 'Application', 'chrome.exe'),
      path.join(programFilesX86, 'Google', 'Chrome', 'Application', 'chrome.exe'),
      path.join(localAppData, 'Google', 'Chrome', 'Application', 'chrome.exe'),
      path.join(programFilesX86, 'Microsoft', 'Edge', 'Application', 'msedge.exe'),
      path.join(programFiles, 'Microsoft', 'Edge', 'Application', 'msedge.exe'),
      path.join(localAppData, 'Microsoft', 'Edge', 'Application', 'msedge.exe'),
      path.join(programFiles, 'BraveSoftware', 'Brave-Browser', 'Application', 'brave.exe'),
      path.join(localAppData, 'BraveSoftware', 'Brave-Browser', 'Application', 'brave.exe')
    );
  } else if (process.platform === 'darwin') {
    candidates.push(
      '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
      '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
      '/Applications/Brave Browser.app/Contents/MacOS/Brave Browser'
    );
  } else {
    candidates.push(
      '/usr/bin/google-chrome',
      '/usr/bin/google-chrome-stable',
      '/usr/bin/microsoft-edge',
      '/usr/bin/chromium',
      '/usr/bin/chromium-browser'
    );
  }

  for (const exe of candidates) {
    if (exe && fs.existsSync(exe)) return exe;
  }
  return null;
}

export function getAuthBrowserProfileDir(accountId: string): string {
  const safeId = accountId.replace(/[^a-zA-Z0-9_-]/g, '_');
  return path.join(app.getPath('userData'), 'auth-browser-profiles', safeId);
}

export function clearAuthBrowserProfile(accountId: string): void {
  const existing = activeAuthProcs.get(accountId);
  if (existing && !existing.killed) {
    try {
      existing.kill();
    } catch {
      // ignore
    }
  }
  activeAuthProcs.delete(accountId);
  const dir = getAuthBrowserProfileDir(accountId);
  try {
    if (fs.existsSync(dir)) {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  } catch {
    // ignore locked files
  }
}

export function killAllExternalAuthBrowsers(): void {
  for (const proc of activeAuthProcs.values()) {
    if (!proc.killed) {
      try {
        proc.kill();
      } catch {
        // ignore
      }
    }
  }
  activeAuthProcs.clear();
}

function getFreeLocalPort(): Promise<number> {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.unref();
    srv.on('error', reject);
    srv.listen(0, '127.0.0.1', () => {
      const addr = srv.address();
      const port = typeof addr === 'object' && addr ? addr.port : 0;
      srv.close(() => resolve(port));
    });
  });
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function probeNeedsGstaticMirror(): Promise<boolean> {
  const check = async (url: string): Promise<boolean> => {
    try {
      const ctrl = new AbortController();
      const t = setTimeout(() => ctrl.abort(), 2200);
      const res = await electronNet.fetch(url, { method: 'GET', signal: ctrl.signal });
      clearTimeout(t);
      return res.status >= 200 && res.status < 500;
    } catch {
      return false;
    }
  };
  const wwwOk = await check('https://www.gstatic.com/generate_204');
  if (wwwOk) return false;
  return await check('https://ssl.gstatic.com/generate_204');
}

// Zero-dependency RFC 6455 WebSocket client for localhost CDP JSON-RPC + Events
class LocalCdpClient {
  private socket: net.Socket | null = null;
  private buffer = Buffer.alloc(0);
  private nextId = 1;
  private pending = new Map<number, { resolve: (v: unknown) => void; reject: (e: Error) => void }>();
  private eventHandlers = new Map<string, Set<(params: Record<string, unknown>) => void>>();
  private closed = false;

  onEvent(method: string, handler: (params: Record<string, unknown>) => void): void {
    let set = this.eventHandlers.get(method);
    if (!set) {
      set = new Set();
      this.eventHandlers.set(method, set);
    }
    set.add(handler);
  }

  get isClosed(): boolean {
    return this.closed;
  }

  async connect(wsUrl: string): Promise<void> {
    const parsed = new URL(wsUrl);
    const host = parsed.hostname || '127.0.0.1';
    const port = Number(parsed.port || 80);
    const reqPath = `${parsed.pathname}${parsed.search}`;

    return new Promise((resolve, reject) => {
      const key = crypto.randomBytes(16).toString('base64');
      const sock = net.connect({ host, port });
      this.socket = sock;
      let handshakeDone = false;
      let headerBuf = Buffer.alloc(0);

      const onError = (err: Error) => {
        if (!handshakeDone) reject(err);
        this.close();
      };
      sock.on('error', onError);
      sock.on('close', () => this.close());

      sock.on('connect', () => {
        const req = [
          `GET ${reqPath} HTTP/1.1`,
          `Host: ${host}:${port}`,
          'Upgrade: websocket',
          'Connection: Upgrade',
          `Sec-WebSocket-Key: ${key}`,
          'Sec-WebSocket-Version: 13',
          '',
          '',
        ].join('\r\n');
        sock.write(req);
      });

      sock.on('data', (chunk: Buffer) => {
        if (!handshakeDone) {
          headerBuf = Buffer.concat([headerBuf, chunk]);
          const sep = headerBuf.indexOf('\r\n\r\n');
          if (sep === -1) return;
          const headStr = headerBuf.subarray(0, sep).toString('utf8');
          if (!headStr.startsWith('HTTP/1.1 101')) {
            reject(new Error(`CDP WebSocket upgrade failed: ${headStr.split('\r\n')[0]}`));
            this.close();
            return;
          }
          handshakeDone = true;
          const rest = headerBuf.subarray(sep + 4);
          if (rest.length > 0) {
            this.buffer = Buffer.concat([this.buffer, rest]);
            this.drainFrames();
          }
          resolve();
          return;
        }
        this.buffer = Buffer.concat([this.buffer, chunk]);
        this.drainFrames();
      });
    });
  }

  private drainFrames(): void {
    while (this.buffer.length >= 2) {
      const b0 = this.buffer[0];
      const b1 = this.buffer[1];
      const opcode = b0 & 0x0f;
      const masked = (b1 & 0x80) !== 0;
      let payloadLen = b1 & 0x7f;
      let offset = 2;

      if (payloadLen === 126) {
        if (this.buffer.length < 4) return;
        payloadLen = this.buffer.readUInt16BE(2);
        offset = 4;
      } else if (payloadLen === 127) {
        if (this.buffer.length < 10) return;
        const hi = this.buffer.readUInt32BE(2);
        const lo = this.buffer.readUInt32BE(6);
        payloadLen = hi * 0x100000000 + lo;
        offset = 10;
      }

      const maskLen = masked ? 4 : 0;
      if (this.buffer.length < offset + maskLen + payloadLen) return;

      let payload = this.buffer.subarray(offset + maskLen, offset + maskLen + payloadLen);
      if (masked) {
        const maskKey = this.buffer.subarray(offset, offset + 4);
        const unmasked = Buffer.alloc(payloadLen);
        for (let i = 0; i < payloadLen; i++) {
          unmasked[i] = payload[i] ^ maskKey[i & 3];
        }
        payload = unmasked;
      }

      this.buffer = this.buffer.subarray(offset + maskLen + payloadLen);

      if (opcode === 0x08) {
        this.close();
        return;
      }
      if (opcode === 0x09) {
        this.sendFrame(0x0a, payload);
        continue;
      }
      if (opcode === 0x01) {
        try {
          const msg = JSON.parse(payload.toString('utf8')) as {
            id?: number;
            method?: string;
            params?: Record<string, unknown>;
            result?: unknown;
            error?: { message?: string };
          };
          if (typeof msg.id === 'number') {
            const p = this.pending.get(msg.id);
            if (p) {
              this.pending.delete(msg.id);
              if (msg.error) p.reject(new Error(msg.error.message || 'CDP error'));
              else p.resolve(msg.result);
            }
          } else if (typeof msg.method === 'string') {
            const handlers = this.eventHandlers.get(msg.method);
            if (handlers) {
              for (const fn of handlers) {
                try {
                  fn(msg.params || {});
                } catch {
                  // ignore
                }
              }
            }
          }
        } catch {
          // ignore malformed frame
        }
      }
    }
  }

  private sendFrame(opcode: number, data: Buffer): void {
    if (!this.socket || this.closed) return;
    const len = data.length;
    const mask = crypto.randomBytes(4);
    let header: Buffer;
    if (len < 126) {
      header = Buffer.alloc(2);
      header[0] = 0x80 | opcode;
      header[1] = 0x80 | len;
    } else if (len < 65536) {
      header = Buffer.alloc(4);
      header[0] = 0x80 | opcode;
      header[1] = 0x80 | 126;
      header.writeUInt16BE(len, 2);
    } else {
      header = Buffer.alloc(10);
      header[0] = 0x80 | opcode;
      header[1] = 0x80 | 127;
      header.writeUInt32BE(0, 2);
      header.writeUInt32BE(len, 6);
    }
    const maskedPayload = Buffer.alloc(len);
    for (let i = 0; i < len; i++) {
      maskedPayload[i] = data[i] ^ mask[i & 3];
    }
    this.socket.write(Buffer.concat([header, mask, maskedPayload]));
  }

  sendCommand<T = Record<string, unknown>>(method: string, params: Record<string, unknown> = {}): Promise<T> {
    if (!this.socket || this.closed) {
      return Promise.reject(new Error('CDP socket closed'));
    }
    const id = this.nextId++;
    const body = Buffer.from(JSON.stringify({ id, method, params }), 'utf8');
    return new Promise<T>((resolve, reject) => {
      const timer = setTimeout(() => {
        if (this.pending.delete(id)) reject(new Error(`CDP timeout: ${method}`));
      }, 6000);
      this.pending.set(id, {
        resolve: (v) => {
          clearTimeout(timer);
          resolve(v as T);
        },
        reject: (e) => {
          clearTimeout(timer);
          reject(e);
        },
      });
      this.sendFrame(0x01, body);
    });
  }

  close(): void {
    if (this.closed) return;
    this.closed = true;
    for (const p of this.pending.values()) {
      p.reject(new Error('CDP closed'));
    }
    this.pending.clear();
    this.eventHandlers.clear();
    try {
      this.socket?.destroy();
    } catch {
      // ignore
    }
    this.socket = null;
  }
}

// Attach CDP Fetch interceptor to a Chrome page target so www.gstatic.com requests are fulfilled transparently from ssl.gstatic.com
// (fixes VPN FakeIP SNI breakage where Google "Next" button JS fails to load under VPN!)
async function attachGstaticFetchMirror(target: CdpTarget): Promise<LocalCdpClient | null> {
  if (!target.webSocketDebuggerUrl) return null;
  const pageCdp = new LocalCdpClient();
  try {
    await pageCdp.connect(target.webSocketDebuggerUrl);
    await pageCdp.sendCommand('Fetch.enable', {
      patterns: [{ urlPattern: 'https://www.gstatic.com/*' }],
    });

    pageCdp.onEvent('Fetch.requestPaused', (params) => {
      const requestId = typeof params.requestId === 'string' ? params.requestId : '';
      const reqObj = params.request as { url?: string; method?: string; headers?: Record<string, string> } | undefined;
      const origUrl = reqObj?.url || '';
      if (!requestId) return;

      void (async () => {
        try {
          if (!origUrl.startsWith('https://www.gstatic.com/')) {
            await pageCdp.sendCommand('Fetch.continueRequest', { requestId });
            return;
          }
          const mirrorUrl = origUrl.replace('https://www.gstatic.com/', 'https://ssl.gstatic.com/');
          const fwdHeaders: Record<string, string> = {};
          for (const [hk, hv] of Object.entries(reqObj?.headers || {})) {
            const low = hk.toLowerCase();
            if (low === 'accept' || low === 'accept-language' || low === 'origin' || low === 'referer' || low === 'user-agent') {
              fwdHeaders[hk] = hv;
            }
          }
          const ctrl = new AbortController();
          const timer = setTimeout(() => ctrl.abort(), 8000);
          const res = await electronNet.fetch(mirrorUrl, {
            method: reqObj?.method || 'GET',
            headers: fwdHeaders,
            signal: ctrl.signal,
          });
          clearTimeout(timer);

          const arrBuf = await res.arrayBuffer();
          const respHeaders: Array<{ name: string; value: string }> = [];
          res.headers.forEach((value, name) => {
            const low = name.toLowerCase();
            if (low !== 'content-encoding' && low !== 'content-length' && low !== 'transfer-encoding') {
              respHeaders.push({ name, value });
            }
          });
          // Ensure CORS allows accounts.google.com / gemini.google.com cleanly
          if (!respHeaders.some((h) => h.name.toLowerCase() === 'access-control-allow-origin')) {
            respHeaders.push({ name: 'Access-Control-Allow-Origin', value: '*' });
          }

          await pageCdp.sendCommand('Fetch.fulfillRequest', {
            requestId,
            responseCode: res.status,
            responseHeaders: respHeaders,
            body: Buffer.from(arrBuf).toString('base64'),
          });
        } catch {
          try {
            await pageCdp.sendCommand('Fetch.continueRequest', { requestId });
          } catch {
            // ignore
          }
        }
      })();
    });

    return pageCdp;
  } catch {
    pageCdp.close();
    return null;
  }
}

async function importCdpCookiesToPartition(partition: string, cookies: CdpCookie[]): Promise<void> {
  const ses = session.fromPartition(partition);
  for (const c of cookies) {
    if (!c.name || !c.domain) continue;
    const isHostOnly = !c.domain.startsWith('.') || c.name.startsWith('__Host-');
    const cleanHost = c.domain.startsWith('.') ? c.domain.slice(1) : c.domain;
    const isSecure = Boolean(c.secure) || c.name.startsWith('__Secure-') || c.name.startsWith('__Host-');
    const scheme = isSecure ? 'https' : 'http';
    const cookiePath = c.path && c.path.startsWith('/') ? c.path : '/';
    const url = `${scheme}://${cleanHost}${cookiePath}`;

    const details: CookiesSetDetails = {
      url,
      name: c.name,
      value: c.value ?? '',
      path: cookiePath,
      secure: isSecure,
      httpOnly: Boolean(c.httpOnly),
    };

    if (!isHostOnly) {
      details.domain = c.domain;
    }

    if (typeof c.expires === 'number' && c.expires > 0) {
      details.expirationDate = c.expires;
    }

    if (c.sameSite === 'Strict') details.sameSite = 'strict';
    else if (c.sameSite === 'Lax') details.sameSite = 'lax';
    else if (c.sameSite === 'None') details.sameSite = 'no_restriction';

    try {
      await ses.cookies.set(details);
    } catch {
      // ignore single incompatible cookie
    }
  }
  try {
    await ses.cookies.flushStore();
  } catch {
    // ignore
  }
}

async function fetchLocalJson<T>(url: string): Promise<T | null> {
  try {
    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), 1800);
    const res = await fetch(url, { signal: ctrl.signal });
    clearTimeout(t);
    if (!res.ok) return null;
    return (await res.json()) as T;
  } catch {
    return null;
  }
}

export async function launchIsolatedBrowserLogin(opts: ExternalAuthOptions): Promise<{ launched: boolean; browserName?: string }> {
  const exe = findInstalledChromiumBrowser();
  if (!exe) {
    return { launched: false };
  }

  const prev = activeAuthProcs.get(opts.accountId);
  if (prev && !prev.killed && prev.exitCode === null) {
    return { launched: true, browserName: path.basename(exe) };
  }

  const [port, needsGstaticMirror] = await Promise.all([getFreeLocalPort(), probeNeedsGstaticMirror()]);
  const profileDir = getAuthBrowserProfileDir(opts.accountId);
  fs.mkdirSync(profileDir, { recursive: true });

  // If www.gstatic.com is broken under VPN, start on about:blank briefly so our CDP Fetch mirror attaches BEFORE loading Google!
  const initialArgUrl = needsGstaticMirror ? 'about:blank' : opts.loginUrl;

  const proc = spawn(
    exe,
    [
      `--user-data-dir=${profileDir}`,
      `--remote-debugging-port=${port}`,
      '--no-first-run',
      '--no-default-browser-check',
      '--disable-default-apps',
      '--window-size=980,760',
      `--app=${initialArgUrl}`,
    ],
    {
      detached: false,
      stdio: 'ignore',
    }
  );

  activeAuthProcs.set(opts.accountId, proc);
  let exited = false;
  let completedCallbackFired = false;
  const pageMirrors = new Map<string, LocalCdpClient>();

  proc.on('exit', () => {
    exited = true;
    for (const m of pageMirrors.values()) m.close();
    pageMirrors.clear();
    if (activeAuthProcs.get(opts.accountId) === proc) {
      activeAuthProcs.delete(opts.accountId);
    }
    opts.onCookiesSynced?.(false);
  });

  // Monitor CDP in background: mirror www.gstatic.com -> ssl.gstatic.com under VPN + continuously sync cookies
  void (async () => {
    let browserWsUrl: string | null = null;
    for (let i = 0; i < 40 && !exited; i++) {
      const ver = await fetchLocalJson<{ webSocketDebuggerUrl?: string }>(`http://127.0.0.1:${port}/json/version`);
      if (ver?.webSocketDebuggerUrl) {
        browserWsUrl = ver.webSocketDebuggerUrl;
        break;
      }
      await sleep(250);
    }

    if (!browserWsUrl || exited) return;

    const cdp = new LocalCdpClient();
    try {
      await cdp.connect(browserWsUrl);
    } catch {
      return;
    }

    let navigatedInitial = !needsGstaticMirror;
    let lastCookieCount = 0;
    let signedInSince = 0;

    try {
      while (!exited) {
        const targets = (await fetchLocalJson<CdpTarget[]>(`http://127.0.0.1:${port}/json/list`)) || [];
        const pages = targets.filter((t) => t.type === 'page');

        // Attach gstatic Fetch mirror to every open page target when VPN breaks www.gstatic.com
        if (needsGstaticMirror) {
          for (const pg of pages) {
            if (!pageMirrors.has(pg.id) && pg.webSocketDebuggerUrl) {
              const mirrorClient = await attachGstaticFetchMirror(pg);
              if (mirrorClient) {
                pageMirrors.set(pg.id, mirrorClient);
                // Navigate the initial about:blank page to loginUrl right AFTER Fetch mirror is armed!
                if (!navigatedInitial && (pg.url === 'about:blank' || !pg.url)) {
                  navigatedInitial = true;
                  try {
                    await mirrorClient.sendCommand('Page.navigate', { url: opts.loginUrl });
                  } catch {
                    // ignore
                  }
                }
              }
            }
          }
          // Cleanup closed mirrors
          const aliveIds = new Set(pages.map((p) => p.id));
          for (const [tid, client] of pageMirrors.entries()) {
            if (!aliveIds.has(tid) || client.isClosed) {
              client.close();
              pageMirrors.delete(tid);
            }
          }
        }

        let cookies: CdpCookie[] = [];
        try {
          const res = await cdp.sendCommand<{ cookies?: CdpCookie[] }>('Storage.getCookies');
          cookies = Array.isArray(res.cookies) ? res.cookies : [];
        } catch {
          break;
        }

        const pageUrls = pages.map((t) => (t.url || '').toLowerCase());
        if (pageUrls.length === 0) {
          if (cookies.length > 0) {
            await importCdpCookiesToPartition(opts.partition, cookies);
          }
          break;
        }

        const names = new Set(cookies.map((c) => c.name));
        const hasAuthCookie =
          opts.authCookieNames.length > 0
            ? opts.authCookieNames.some((expected) =>
                names.has(expected) || Array.from(names).some((n) => n.startsWith(expected))
              )
            : cookies.some((c) => /sess|token|auth|sid|uid|login/i.test(c.name));

        const landedOnApp = pageUrls.some(
          (u) =>
            u.includes(opts.targetHostHint.toLowerCase()) &&
            !u.includes('accounts.google.com') &&
            !u.includes('auth.openai.com') &&
            !u.includes('/login') &&
            !u.includes('/sign_in')
        );

        if (cookies.length !== lastCookieCount || hasAuthCookie) {
          lastCookieCount = cookies.length;
          await importCdpCookiesToPartition(opts.partition, cookies);
          opts.onCookiesSynced?.(hasAuthCookie);
        }

        if (hasAuthCookie && landedOnApp) {
          if (signedInSince === 0) {
            signedInSince = Date.now();
          } else if (Date.now() - signedInSince >= 2000) {
            await importCdpCookiesToPartition(opts.partition, cookies);
            opts.onCookiesSynced?.(true);
            if (!completedCallbackFired) {
              completedCallbackFired = true;
              opts.onLoginCompleted?.();
            }
            try {
              await cdp.sendCommand('Browser.close');
            } catch {
              // fallback kill
            }
            await sleep(400);
            if (!exited) {
              try {
                proc.kill();
              } catch {
                // ignore
              }
            }
            break;
          }
        }

        await sleep(navigatedInitial ? 1200 : 250);
      }
    } finally {
      for (const m of pageMirrors.values()) m.close();
      pageMirrors.clear();
      cdp.close();
    }
  })();

  return { launched: true, browserName: path.basename(exe) };
}
