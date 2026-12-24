import { BrowserWindow, screen } from 'electron';

export interface SkydiveAnnotation {
  kind: 'box' | 'circle' | 'arrow' | 'label';
  x: number; // 0..1000
  y: number; // 0..1000
  width?: number; // 0..1000
  height?: number; // 0..1000
  label?: string;
}

const OVERLAY_HTML = `<!doctype html>
<html>
<head>
<meta charset="utf-8" />
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; user-select: none; }
  html, body {
    width: 100vw; height: 100vh; overflow: hidden;
    background: transparent; font-family: 'Segoe UI', system-ui, sans-serif;
  }
  #border-glow {
    position: fixed; inset: 0;
    border: 2.5px solid rgba(244, 244, 245, 0.55);
    box-shadow: inset 0 0 22px rgba(244, 244, 245, 0.16);
    pointer-events: none;
    transition: opacity 0.2s ease, border-color 0.2s ease;
  }
  #border-glow.guide {
    border-color: rgba(56, 189, 248, 0.9);
    box-shadow: inset 0 0 28px rgba(56, 189, 248, 0.28);
  }
  #status-pill {
    display: none;
  }
  .ann-box {
    position: fixed; border: 3px solid #38bdf8;
    background: rgba(56, 189, 248, 0.16); border-radius: 10px;
    box-shadow: 0 0 0 2px rgba(9,9,11,0.65), 0 0 24px rgba(56, 189, 248, 0.55);
    animation: annPulse 1.4s infinite ease-in-out;
  }
  @keyframes annPulse {
    0%, 100% { box-shadow: 0 0 0 2px rgba(9,9,11,0.65), 0 0 18px rgba(56, 189, 248, 0.45); }
    50% { box-shadow: 0 0 0 2px rgba(9,9,11,0.65), 0 0 32px rgba(56, 189, 248, 0.85); }
  }
  .dot {
    width: 8px; height: 8px; border-radius: 999px; background: #22c55e;
    box-shadow: 0 0 8px #22c55e;
    animation: pulse 1.3s infinite ease-in-out;
  }
  @keyframes pulse { 0%,100% { opacity: 1; } 50% { opacity: 0.4; } }
  .hint { color: #a1a1aa; font-size: 11px; font-family: Consolas, monospace; }
  #ai-cursor {
    position: fixed; left: -100px; top: -100px; z-index: 50;
    pointer-events: none;
    transition: left 0.16s cubic-bezier(.22,1,.36,1), top 0.16s cubic-bezier(.22,1,.36,1);
  }
  .cursor-tag {
    margin-left: 14px; margin-top: -6px;
    background: #09090b; color: #fafafa;
    border: 1px solid rgba(255,255,255,0.3);
    border-radius: 6px; padding: 2px 7px; font-size: 11px; font-weight: 600;
    box-shadow: 0 4px 12px rgba(0,0,0,0.45);
    white-space: nowrap;
  }
  .ripple {
    position: fixed; width: 34px; height: 34px; border-radius: 999px;
    border: 2.5px solid #ffffff; pointer-events: none;
    transform: translate(-50%, -50%) scale(0.3); opacity: 0.95;
    animation: rippleOut 0.45s ease-out forwards;
  }
  @keyframes rippleOut {
    to { transform: translate(-50%, -50%) scale(1.7); opacity: 0; }
  }
  #annotations { position: fixed; inset: 0; pointer-events: none; }
  .ann-box {
    position: fixed; border: 2.5px solid #38bdf8;
    background: rgba(56, 189, 248, 0.12); border-radius: 8px;
    box-shadow: 0 0 18px rgba(56, 189, 248, 0.35);
  }
  .ann-circle {
    position: fixed; border: 3px solid #38bdf8; border-radius: 999px;
    transform: translate(-50%, -50%);
    box-shadow: 0 0 18px rgba(56, 189, 248, 0.4);
  }
  .ann-label {
    position: fixed; background: rgba(9, 9, 11, 0.94); color: #fafafa;
    border: 1px solid rgba(56, 189, 248, 0.7); border-radius: 8px;
    padding: 5px 10px; font-size: 12.5px; font-weight: 600;
    box-shadow: 0 8px 22px rgba(0,0,0,0.55);
    max-width: 320px;
  }
</style>
</head>
<body>
  <div id="border-glow"></div>
  <div id="status-pill">
    <span class="dot"></span>
    <span id="status-text">Aether Skydive активен</span>
    <span class="hint">STOP: Ctrl+Shift+X или угол (0,0)</span>
  </div>
  <div id="annotations"></div>
  <div id="ai-cursor">
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none">
      <path d="M4 3L20 11L13 13.5L10.5 20.5L4 3Z" fill="#fafafa" stroke="#09090b" stroke-width="1.8"/>
    </svg>
    <div class="cursor-tag">Skydive</div>
  </div>
  <script>
    window.__skydiveSetStatus = function(text, mode) {
      document.getElementById('status-text').textContent = text || 'Aether Skydive';
      var b = document.getElementById('border-glow');
      if (mode === 'guide') b.classList.add('guide'); else b.classList.remove('guide');
    };
    window.__skydiveMove = function(dipX, dipY, ripple) {
      var c = document.getElementById('ai-cursor');
      c.style.left = dipX + 'px';
      c.style.top = dipY + 'px';
      if (ripple) {
        var r = document.createElement('div');
        r.className = 'ripple';
        r.style.left = dipX + 'px';
        r.style.top = dipY + 'px';
        document.body.appendChild(r);
        setTimeout(function() { r.remove(); }, 480);
      }
    };
    window.__skydiveAnnotate = function(list) {
      var host = document.getElementById('annotations');
      host.innerHTML = '';
      var w = window.innerWidth, h = window.innerHeight;
      (list || []).forEach(function(item) {
        var x = Math.round((item.x / 1000) * w);
        var y = Math.round((item.y / 1000) * h);
        if (item.kind === 'box') {
          var bw = Math.max(40, Math.round(((item.width || 120) / 1000) * w));
          var bh = Math.max(28, Math.round(((item.height || 48) / 1000) * h));
          var box = document.createElement('div');
          box.className = 'ann-box';
          box.style.left = (x - bw / 2) + 'px';
          box.style.top = (y - bh / 2) + 'px';
          box.style.width = bw + 'px';
          box.style.height = bh + 'px';
          host.appendChild(box);
        } else if (item.kind === 'circle' || item.kind === 'arrow') {
          var circ = document.createElement('div');
          circ.className = 'ann-circle';
          circ.style.left = x + 'px';
          circ.style.top = y + 'px';
          circ.style.width = '46px';
          circ.style.height = '46px';
          host.appendChild(circ);
        }
        if (item.label) {
          var lbl = document.createElement('div');
          lbl.className = 'ann-label';
          lbl.textContent = item.label;
          lbl.style.left = Math.min(w - 260, Math.max(12, x + 16)) + 'px';
          lbl.style.top = Math.min(h - 60, Math.max(54, y - 16)) + 'px';
          host.appendChild(lbl);
        }
      });
    };
  </script>
</body>
</html>`;

export class SkydiveOverlayManager {
  private win: BrowserWindow | null = null;

  async show(status: string, mode: 'act' | 'guide'): Promise<void> {
    const primary = screen.getPrimaryDisplay();
    if (!this.win || this.win.isDestroyed()) {
      this.win = new BrowserWindow({
        x: primary.bounds.x,
        y: primary.bounds.y,
        width: primary.bounds.width,
        height: primary.bounds.height,
        frame: false,
        transparent: true,
        alwaysOnTop: true,
        skipTaskbar: true,
        resizable: false,
        movable: false,
        focusable: false,
        hasShadow: false,
        webPreferences: {
          contextIsolation: true,
          nodeIntegration: false,
        },
      });
      this.win.setAlwaysOnTop(true, 'screen-saver');
      this.win.setIgnoreMouseEvents(true, { forward: true });
      await this.win.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(OVERLAY_HTML)}`);
    } else {
      this.win.showInactive();
    }
    await this.setStatus(status, mode);
  }

  async setStatus(status: string, mode: 'act' | 'guide'): Promise<void> {
    if (!this.win || this.win.isDestroyed()) return;
    try {
      await this.win.webContents.executeJavaScript(
        `window.__skydiveSetStatus(${JSON.stringify(status)}, ${JSON.stringify(mode)})`
      );
    } catch {
      // ignore
    }
  }

  async moveCursor(dipX: number, dipY: number, ripple = false): Promise<void> {
    if (!this.win || this.win.isDestroyed()) return;
    try {
      await this.win.webContents.executeJavaScript(
        `window.__skydiveMove(${Math.round(dipX)}, ${Math.round(dipY)}, ${ripple ? 'true' : 'false'})`
      );
    } catch {
      // ignore
    }
  }

  async setAnnotations(list: SkydiveAnnotation[]): Promise<void> {
    if (!this.win || this.win.isDestroyed()) return;
    try {
      await this.win.webContents.executeJavaScript(
        `window.__skydiveAnnotate(${JSON.stringify(list)})`
      );
    } catch {
      // ignore
    }
  }

  hide(): void {
    if (this.win && !this.win.isDestroyed()) {
      this.win.hide();
    }
  }

  destroy(): void {
    if (this.win && !this.win.isDestroyed()) {
      this.win.destroy();
    }
    this.win = null;
  }
}
