import path from 'node:path';
import { BrowserWindow, screen } from 'electron';
import type { SkydiveEvent } from './skydiveEngine';

const WIDGET_HTML = `<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8" />
<title>Aether Skydive</title>
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body {
    width: 100%; height: 100%; overflow: hidden;
    background: #0b0b0e; color: #f4f4f5;
    font-family: 'Segoe UI', system-ui, sans-serif;
    border: 1px solid rgba(255,255,255,0.16);
    border-radius: 14px;
    display: flex; flex-direction: column;
  }
  .head {
    -webkit-app-region: drag;
    display: flex; align-items: center; justify-content: space-between;
    padding: 9px 11px; background: #101014;
    border-bottom: 1px solid rgba(255,255,255,0.08);
    gap: 6px;
  }
  .head-left { display: flex; align-items: center; gap: 7px; font-size: 12.5px; font-weight: 600; }
  .dot { width: 8px; height: 8px; border-radius: 99px; background: #71717a; }
  .dot.live { background: #22c55e; box-shadow: 0 0 8px #22c55e; }
  .dot.listen { background: #38bdf8; box-shadow: 0 0 8px #38bdf8; }
  .head-right { -webkit-app-region: no-drag; display: flex; align-items: center; gap: 4px; }
  .seg {
    display: inline-flex; background: #18181d; border-radius: 7px; padding: 2px;
    border: 1px solid rgba(255,255,255,0.08);
  }
  .seg button {
    border: none; background: transparent; color: #a1a1aa;
    font-size: 11px; font-weight: 600; padding: 3px 8px; border-radius: 5px; cursor: pointer;
  }
  .seg button.active { background: #f4f4f5; color: #09090b; }
  .xbtn {
    border: none; background: transparent; color: #a1a1aa; width: 24px; height: 24px;
    border-radius: 6px; cursor: pointer; font-size: 15px; line-height: 1;
  }
  .xbtn:hover { background: rgba(255,255,255,0.1); color: #fff; }
  .model-row {
    padding: 6px 10px; background: #0e0e12;
    border-bottom: 1px solid rgba(255,255,255,0.06);
    display: flex; align-items: center; gap: 6px;
  }
  .model-row select {
    flex: 1; background: #16161b; color: #e4e4e7; border: 1px solid rgba(255,255,255,0.1);
    border-radius: 7px; padding: 4px 7px; font-size: 11.5px; outline: none;
  }
  .feed {
    flex: 1; overflow-y: auto; padding: 10px; display: flex; flex-direction: column; gap: 8px;
  }
  .bubble {
    padding: 8px 10px; border-radius: 10px; font-size: 12.5px; line-height: 1.45;
    max-width: 92%; word-break: break-word;
  }
  .bubble.user {
    align-self: flex-end; background: #27272a; color: #fafafa;
  }
  .bubble.ai {
    align-self: flex-start; background: #141418; border: 1px solid rgba(255,255,255,0.08); color: #e4e4e7;
  }
  .meta { font-size: 10.5px; color: #71717a; margin-top: 3px; font-family: Consolas, monospace; }
  .empty {
    margin: auto; text-align: center; color: #71717a; font-size: 12px; padding: 12px;
    display: flex; flex-direction: column; gap: 6px;
  }
  .dock {
    padding: 8px 10px; background: #101014; border-top: 1px solid rgba(255,255,255,0.08);
    display: flex; align-items: center; gap: 6px;
  }
  .dock input {
    flex: 1; background: #18181d; color: #fafafa; border: 1px solid rgba(255,255,255,0.12);
    border-radius: 999px; padding: 7px 12px; font-size: 12.5px; outline: none;
  }
  .dock input:focus { border-color: rgba(255,255,255,0.32); }
  .cbtn {
    width: 32px; height: 32px; border-radius: 999px; border: 1px solid rgba(255,255,255,0.14);
    background: #18181d; color: #e4e4e7; cursor: pointer; font-size: 13px;
    display: inline-flex; align-items: center; justify-content: center; flex-shrink: 0;
  }
  .cbtn:hover { background: #27272a; }
  .cbtn.mic-on { background: rgba(56,189,248,0.22); border-color: #38bdf8; color: #38bdf8; }
  .cbtn.send { background: #f4f4f5; color: #09090b; border-color: transparent; font-weight: 700; }
  .cbtn.stop { background: rgba(239,68,68,0.22); border-color: #ef4444; color: #ef4444; }
  .foot {
    padding: 4px 10px 6px; font-size: 10.5px; color: #71717a;
    display: flex; justify-content: space-between; align-items: center; background: #0d0d11;
  }
</style>
</head>
<body>
  <div class="head">
    <div class="head-left">
      <span id="dot" class="dot"></span>
      <span>Skydive</span>
    </div>
    <div class="head-right">
      <div class="seg">
        <button id="m-act" class="active" title="Выполнять действия">Делать</button>
        <button id="m-guide" title="Подсветить на экране">Показать</button>
      </div>
      <button id="mute-tts" class="xbtn" title="Озвучка вкл/выкл">🔊</button>
      <button id="close-btn" class="xbtn" title="Закрыть Skydive">×</button>
    </div>
  </div>
  <div class="model-row">
    <select id="model-sel"></select>
  </div>
  <div id="feed" class="feed">
    <div class="empty">
      <strong style="color:#e4e4e7">Готов к голосовым командам</strong>
      <span>Нажмите 🎤 для постоянного прослушивания (как в ChatGPT) или напишите: «открой YouTube», «открой Steam», «покажи настройки».</span>
    </div>
  </div>
  <div class="dock">
    <button id="mic-btn" class="cbtn" title="Постоянное прослушивание (Always-on)">🎤</button>
    <input id="goal-in" placeholder="Скажите или напишите задачу..." />
    <button id="send-btn" class="cbtn send" title="Выполнить">↑</button>
    <button id="stop-btn" class="cbtn stop" style="display:none" title="Стоп (Ctrl+Shift+X)">■</button>
  </div>
  <div class="foot">
    <span id="status-lbl">Ожидание · всегда поверх окон</span>
    <span id="cost-lbl">0 ₽</span>
  </div>
<script>
(function() {
  const api = window.aetherDesktop;
  const feed = document.getElementById('feed');
  const dot = document.getElementById('dot');
  const statusLbl = document.getElementById('status-lbl');
  const costLbl = document.getElementById('cost-lbl');
  const modelSel = document.getElementById('model-sel');
  const goalIn = document.getElementById('goal-in');
  const micBtn = document.getElementById('mic-btn');
  const sendBtn = document.getElementById('send-btn');
  const stopBtn = document.getElementById('stop-btn');
  const mAct = document.getElementById('m-act');
  const mGuide = document.getElementById('m-guide');
  const muteBtn = document.getElementById('mute-tts');
  const closeBtn = document.getElementById('close-btn');

  let mode = 'act';
  let running = false;
  let ttsOn = true;
  let alwaysListen = false;
  let currency = 'RUB';
  let rec = null;

  function fmtCost(usd) {
    if (!usd || usd <= 0) return currency === 'RUB' ? '0 ₽' : '$0.00';
    if (currency === 'RUB') {
      const r = usd * 92;
      return r < 0.01 ? '<0.01 ₽' : r < 1 ? r.toFixed(2) + ' ₽' : r.toFixed(1) + ' ₽';
    }
    return usd < 0.01 ? '$' + usd.toFixed(4) : '$' + usd.toFixed(3);
  }

  function addBubble(role, text, meta) {
    const empty = feed.querySelector('.empty');
    if (empty) empty.remove();
    const div = document.createElement('div');
    div.className = 'bubble ' + role;
    div.textContent = text;
    if (meta) {
      const m = document.createElement('div');
      m.className = 'meta';
      m.textContent = meta;
      div.appendChild(m);
    }
    feed.appendChild(div);
    feed.scrollTop = feed.scrollHeight;
  }

  function setRunning(val) {
    running = val;
    sendBtn.style.display = val ? 'none' : 'inline-flex';
    stopBtn.style.display = val ? 'inline-flex' : 'none';
    dot.className = 'dot' + (val ? ' live' : alwaysListen ? ' listen' : '');
  }

  function speakText(text) {
    if (!ttsOn || !text || !('speechSynthesis' in window)) return;
    try {
      if (rec) { try { rec.stop(); } catch {} }
      window.speechSynthesis.cancel();
      const u = new SpeechSynthesisUtterance(text);
      u.lang = 'ru-RU';
      u.onend = () => { if (alwaysListen && !running) startRec(); };
      u.onerror = () => { if (alwaysListen && !running) startRec(); };
      window.speechSynthesis.speak(u);
    } catch {}
  }

  function startRec() {
    const Ctor = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!Ctor) { statusLbl.textContent = 'Микрофон не поддерживается'; return; }
    try {
      rec = new Ctor();
      rec.lang = 'ru-RU';
      rec.interimResults = false;
      rec.continuous = false;
      rec.onresult = (ev) => {
        const txt = ev.results[0] && ev.results[0][0] ? ev.results[0][0].transcript.trim() : '';
        if (txt && !running) {
          runGoal(txt);
        }
      };
      rec.onerror = () => {
        if (alwaysListen && !running) setTimeout(startRec, 600);
      };
      rec.onend = () => {
        if (alwaysListen && !running && !window.speechSynthesis.speaking) {
          setTimeout(startRec, 350);
        }
      };
      rec.start();
      statusLbl.textContent = 'Слушаю голос... (скажите команду)';
      dot.className = 'dot listen';
    } catch {}
  }

  async function loadModels() {
    if (!api) return;
    try {
      const [cfg, prefs] = await Promise.all([api.getConfig(), api.getPreferences()]);
      if (prefs && prefs.currency) currency = prefs.currency;
      costLbl.textContent = fmtCost(0);
      const list = [];
      for (const pid of (cfg.providerOrder || [])) {
        const info = cfg.providers[pid];
        if (!info || !info.configured) continue;
        const vis = (info.models || []).filter(m => m.supportsVision);
        const src = vis.length ? vis : (info.models || []).slice(0, 1);
        for (const m of src) {
          const low = (m.id + ' ' + m.name).toLowerCase();
          const isFree = pid === 'groq' || pid === 'github' || low.includes(':free') || m.id === 'openrouter/free';
          const score = (isFree ? 0 : 1) + (pid === 'groq' ? -0.5 : low.includes('flash') || low.includes('mini') ? -0.2 : 0.3);
          list.push({ value: pid + '::' + m.id, label: (isFree ? '⚡ Бесплатно' : '⚡ Быстрая') + ' · ' + info.name + ': ' + m.name, score });
        }
      }
      list.sort((a, b) => a.score - b.score);
      modelSel.innerHTML = '';
      if (!list.length) {
        const o = document.createElement('option');
        o.value = 'auto::';
        o.textContent = 'Fast-Path (добавьте API-ключ в Настройках для Vision)';
        modelSel.appendChild(o);
      } else {
        for (const it of list) {
          const o = document.createElement('option');
          o.value = it.value;
          o.textContent = it.label;
          modelSel.appendChild(o);
        }
      }
    } catch {}
  }

  async function runGoal(raw) {
    const text = (raw || goalIn.value || '').trim();
    if (!text || !api) return;
    goalIn.value = '';
    addBubble('user', text);
    const val = modelSel.value || 'auto::';
    const sep = val.indexOf('::');
    const provider = sep >= 0 ? val.slice(0, sep) : 'auto';
    const model = sep >= 0 ? val.slice(sep + 2) : '';
    setRunning(true);
    statusLbl.textContent = mode === 'guide' ? 'Ищу на экране...' : 'Выполняю...';
    await api.skydiveStart({ goal: text, mode, provider, model, maxSteps: mode === 'guide' ? 1 : 10, minimizeMainWindow: false });
  }

  mAct.onclick = () => { mode = 'act'; mAct.classList.add('active'); mGuide.classList.remove('active'); };
  mGuide.onclick = () => { mode = 'guide'; mGuide.classList.add('active'); mAct.classList.remove('active'); };
  muteBtn.onclick = () => { ttsOn = !ttsOn; muteBtn.textContent = ttsOn ? '🔊' : '🔇'; };
  closeBtn.onclick = () => { if (api) api.skydiveCloseWidget(); };
  sendBtn.onclick = () => runGoal();
  stopBtn.onclick = () => { if (api) api.skydiveStop(); setRunning(false); };
  goalIn.onkeydown = (e) => { if (e.key === 'Enter') runGoal(); };

  micBtn.onclick = () => {
    alwaysListen = !alwaysListen;
    micBtn.classList.toggle('mic-on', alwaysListen);
    if (alwaysListen) {
      startRec();
    } else {
      if (rec) { try { rec.stop(); } catch {} }
      statusLbl.textContent = 'Ожидание · всегда поверх окон';
      dot.className = 'dot';
    }
  };

  if (api && api.onSkydiveEvent) {
    api.onSkydiveEvent((ev) => {
      if (typeof ev.running === 'boolean') setRunning(ev.running);
      if (typeof ev.totalCostUsd === 'number') costLbl.textContent = fmtCost(ev.totalCostUsd);
      if (ev.type === 'step') {
        const sec = ((ev.durationMs || 0) / 1000).toFixed(2) + 's';
        addBubble('ai', ev.thought || ev.actionsSummary || 'Шаг выполнен', sec + ' · ' + fmtCost(ev.costUsd || 0));
        statusLbl.textContent = 'Шаг ' + ev.step + ' (' + sec + ')';
      } else if (ev.type === 'speak' && ev.speakText) {
        speakText(ev.speakText);
      } else if (ev.type === 'done') {
        setRunning(false);
        statusLbl.textContent = 'Готово · слушаю';
        if (alwaysListen && !window.speechSynthesis.speaking) setTimeout(startRec, 400);
      } else if (ev.type === 'error') {
        setRunning(false);
        addBubble('ai', 'Ошибка: ' + (ev.message || 'сбой'));
        statusLbl.textContent = 'Ошибка';
      } else if (ev.type === 'status' && ev.message) {
        statusLbl.textContent = ev.message;
      }
    });
  }

  loadModels();
})();
</script>
</body>
</html>`;

export class SkydiveWidgetWindow {
  private win: BrowserWindow | null = null;

  constructor(private readonly preloadPath: string) {}

  async open(): Promise<void> {
    if (this.win && !this.win.isDestroyed()) {
      this.win.show();
      this.win.focus();
      return;
    }

    const primary = screen.getPrimaryDisplay();
    const w = 360;
    const h = 440;
    const x = primary.workArea.x + primary.workArea.width - w - 18;
    const y = primary.workArea.y + primary.workArea.height - h - 18;

    this.win = new BrowserWindow({
      width: w,
      height: h,
      x,
      y,
      frame: false,
      resizable: true,
      alwaysOnTop: true,
      skipTaskbar: false,
      backgroundColor: '#0b0b0e',
      webPreferences: {
        preload: this.preloadPath,
        contextIsolation: true,
        nodeIntegration: false,
        sandbox: false,
      },
    });
    this.win.setAlwaysOnTop(true, 'floating');

    this.win.on('closed', () => {
      this.win = null;
    });

    await this.win.loadURL(`data:text/html;charset=utf-8,${encodeURIComponent(WIDGET_HTML)}`);
  }

  sendEvent(ev: SkydiveEvent): void {
    if (this.win && !this.win.isDestroyed()) {
      this.win.webContents.send('aether:skydiveEvent', ev);
    }
  }

  close(): void {
    if (this.win && !this.win.isDestroyed()) {
      this.win.close();
    }
    this.win = null;
  }

  static resolvePreload(mainDir: string): string {
    return path.join(mainDir, '..', 'preload.js');
  }
}
