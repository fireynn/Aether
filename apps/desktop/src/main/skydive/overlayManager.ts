import { BrowserWindow, screen } from 'electron';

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
    border: 2px solid rgba(244, 244, 245, 0.35);
    box-shadow: inset 0 0 18px rgba(244, 244, 245, 0.1);
    pointer-events: none;
  }
  #ai-cursor {
    position: fixed; left: 50vw; top: 50vh; z-index: 50;
    pointer-events: none;
    transition: left 0.14s cubic-bezier(.22,1,.36,1), top 0.14s cubic-bezier(.22,1,.36,1);
  }
  .cursor-tag {
    margin-left: 14px; margin-top: -6px;
    background: rgba(9, 9, 11, 0.92); color: #fafafa;
    border: 1px solid rgba(255,255,255,0.28);
    border-radius: 6px; padding: 2px 7px; font-size: 11px; font-weight: 600;
    box-shadow: 0 4px 12px rgba(0,0,0,0.45);
    white-space: nowrap;
  }
  .ripple {
    position: fixed; width: 36px; height: 36px; border-radius: 999px;
    border: 2.5px solid #ffffff; pointer-events: none;
    transform: translate(-50%, -50%) scale(0.3); opacity: 0.95;
    animation: rippleOut 0.42s ease-out forwards;
  }
  @keyframes rippleOut {
    to { transform: translate(-50%, -50%) scale(1.75); opacity: 0; }
  }
</style>
</head>
<body>
  <div id="border-glow"></div>
  <div id="ai-cursor">
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none">
      <path d="M4 3L20 11L13 13.5L10.5 20.5L4 3Z" fill="#fafafa" stroke="#09090b" stroke-width="1.8"/>
    </svg>
    <div id="cursor-tag" class="cursor-tag">Skydive</div>
  </div>
  <script>
    window.__skydiveMove = function(dipX, dipY, ripple, label) {
      var c = document.getElementById('ai-cursor');
      c.style.left = dipX + 'px';
      c.style.top = dipY + 'px';
      if (label !== undefined) {
        document.getElementById('cursor-tag').textContent = label || 'Skydive';
      }
      if (ripple) {
        var r = document.createElement('div');
        r.className = 'ripple';
        r.style.left = dipX + 'px';
        r.style.top = dipY + 'px';
        document.body.appendChild(r);
        setTimeout(function() { r.remove(); }, 450);
      }
    };
  </script>
</body>
</html>`;

export class SkydiveOverlayManager {
  private win: BrowserWindow | null = null;

  async show(): Promise<void> {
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
  }

  async moveCursor(dipX: number, dipY: number, ripple = false, label?: string): Promise<void> {
    if (!this.win || this.win.isDestroyed()) return;
    try {
      const arg = label !== undefined ? `, ${JSON.stringify(label)}` : '';
      await this.win.webContents.executeJavaScript(
        `window.__skydiveMove(${Math.round(dipX)}, ${Math.round(dipY)}, ${ripple ? 'true' : 'false'}${arg})`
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
