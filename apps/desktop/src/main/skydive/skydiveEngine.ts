import { desktopCapturer, globalShortcut, shell } from 'electron';
import {
  estimateCostUsd,
  estimateTokens,
  runChatCompletion,
  type OpenAIMessagePayload,
  type ProviderId,
} from '@aether/ai-core';
import type { SecretVault } from '../secrets';
import { WindowsDesktopController } from './winController';
import { SkydiveOverlayManager, type SkydiveAnnotation } from './overlayManager';

export type SkydiveMode = 'act' | 'guide';

export interface SkydiveActionItem {
  type:
    | 'click'
    | 'double_click'
    | 'right_click'
    | 'move'
    | 'drag'
    | 'scroll'
    | 'type'
    | 'hotkey'
    | 'focus_window'
    | 'launch_app'
    | 'open_url'
    | 'wait'
    | 'annotate';
  x?: number;
  y?: number;
  x2?: number;
  y2?: number;
  delta?: number;
  text?: string;
  keys?: string;
  title?: string;
  command?: string;
  url?: string;
  ms?: number;
  kind?: 'box' | 'circle' | 'arrow' | 'label';
  width?: number;
  height?: number;
  label?: string;
}

export interface SkydiveEvent {
  type: 'status' | 'step' | 'speak' | 'done' | 'error';
  running?: boolean;
  step?: number;
  maxSteps?: number;
  thought?: string;
  actionsSummary?: string;
  durationMs?: number;
  costUsd?: number;
  totalCostUsd?: number;
  speakText?: string;
  message?: string;
}

export interface SkydiveStartParams {
  goal: string;
  mode: SkydiveMode;
  provider: ProviderId | 'auto';
  model: string;
  maxSteps?: number;
  minimizeMainWindow?: boolean;
}

const SYSTEM_PROMPT_ACT = `Ты — Aether Skydive, сверхбыстрый Windows Computer-Use агент.
Ты видишь скриншот экрана (координаты 0..1000) И точный список UI-элементов активного окна [name, type, x, y, w, h].
Отвечай СТРОГО одним JSON-объектом БЕЗ markdown:
{
  "thought": "коротко что делаю",
  "done": false,
  "speak": "короткая фраза голосом (1 предложение)",
  "actions": [
    {"type":"click","x":500,"y":300},
    {"type":"type","text":"привет"},
    {"type":"hotkey","keys":"enter"}
  ]
}
Actions:
- {"type":"open_url","url":"https://..."} (МГНОВЕННО открывает любой сайт/YouTube/поиск в браузере!)
- {"type":"launch_app","command":"steam://open/main"} (или notepad, calc, explorer, ms-settings:)
- {"type":"focus_window","title":"часть заголовка"}
- {"type":"click"|"double_click"|"right_click","x":0..1000,"y":0..1000}
- {"type":"drag","x":..,"y":..,"x2":..,"y2":..}
- {"type":"scroll","x":..,"y":..,"delta":-360}
- {"type":"type","text":"..."}
- {"type":"hotkey","keys":"ctrl+l"}
- {"type":"annotate","kind":"box","x":..,"y":..,"width":..,"height":..,"label":"подпись"}
- {"type":"wait","ms":300}

Правила скорости и точности:
1. Если нужно открыть сайт/сервис — используй open_url за 1 шаг вместо кликов по браузеру!
2. Для кликов и подсветки БЕРИ ТОЧНЫЕ x,y,w,h из списка UI-элементов, если нужный элемент там есть!
3. Объединяй подряд идущие шаги в один массив actions (click -> type -> hotkey enter).
4. Когда задача выполнена — верни "done": true, "actions": [] и краткий ответ в "thought" и "speak".
5. НИКОГДА не совершай оплату/удаление важных файлов/отправку писем без подтверждения и не обходи CAPTCHA.`;

const SYSTEM_PROMPT_GUIDE = `Ты — Aether Skydive в режиме ПОКАЗАТЬ (Guide Mode).
Ты НЕ кликаешь сам — ты подсвечиваешь точные элементы на экране (box/circle/label) и кратко объясняешь пользователю.
ВСЕГДА бери точные координаты x, y, w, h из переданного списка UI-элементов активного окна (если элемент есть в списке), чтобы рамка легла пиксель-в-пиксель!
Отвечай СТРОГО одним JSON-объектом БЕЗ markdown:
{
  "thought": "краткое объяснение куда нажать",
  "done": true,
  "speak": "короткая голосовая подсказка",
  "actions": [
    {"type":"annotate","kind":"box","x":420,"y":62,"width":140,"height":40,"label":"Нажмите сюда"}
  ]
}`;

function parseSkydiveJson(raw: string): {
  thought: string;
  done: boolean;
  speak?: string;
  actions: SkydiveActionItem[];
} {
  const cleaned = raw
    .trim()
    .replace(/^```(?:json)?\s*/i, '')
    .replace(/\s*```$/i, '')
    .trim();
  const firstBrace = cleaned.indexOf('{');
  const lastBrace = cleaned.lastIndexOf('}');
  const slice = firstBrace >= 0 && lastBrace > firstBrace ? cleaned.slice(firstBrace, lastBrace + 1) : cleaned;
  const parsed = JSON.parse(slice) as {
    thought?: string;
    done?: boolean;
    speak?: string;
    actions?: SkydiveActionItem[];
  };
  return {
    thought: typeof parsed.thought === 'string' ? parsed.thought : '',
    done: Boolean(parsed.done),
    speak: typeof parsed.speak === 'string' ? parsed.speak : undefined,
    actions: Array.isArray(parsed.actions) ? parsed.actions : [],
  };
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

interface FastPathMatch {
  label: string;
  url?: string;
  launch?: string;
}

/** Instant local fast-path (~40ms, 0 cost) for common open/launch commands like "открой youtube", "открой steam" */
function matchLocalFastPath(goal: string, mode: SkydiveMode): FastPathMatch | null {
  if (mode === 'guide') return null;
  const raw = goal.trim();
  const low = raw.toLowerCase();

  // Only trigger fast-path for clean direct open/launch intents (not multi-step tasks)
  const isOpenVerb = /^(открой|включи|запусти|open|launch|start)\s+/i.test(low);
  if (!isOpenVerb || low.includes(' и ') || low.includes(' and ') || raw.length > 68) {
    return null;
  }

  const ytSearch = low.match(/(?:youtube|ютуб[еа]?)\s+(?:найди|поиск|поищи|включи)?\s*(.+)$/i);
  if (ytSearch && ytSearch[1] && ytSearch[1].trim().length >= 2) {
    const q = ytSearch[1].trim();
    return {
      label: `Открываю поиск на YouTube: ${q}`,
      url: `https://www.youtube.com/results?search_query=${encodeURIComponent(q)}`,
    };
  }

  if (/(youtube|ютуб)/i.test(low)) return { label: 'Открываю YouTube', url: 'https://www.youtube.com' };
  if (/(steam|стим)/i.test(low)) return { label: 'Открываю Steam', url: 'steam://open/main' };
  if (/(telegram|телеграм|телегу|\bтг\b)/i.test(low)) return { label: 'Открываю Telegram', url: 'tg://' };
  if (/(discord|дискорд)/i.test(low)) return { label: 'Открываю Discord', url: 'discord://' };
  if (/(twitch|твич)/i.test(low)) return { label: 'Открываю Twitch', url: 'https://www.twitch.tv' };
  if (/(github|гитхаб)/i.test(low)) return { label: 'Открываю GitHub', url: 'https://github.com' };
  if (/(гугл|google|браузер)/i.test(low)) return { label: 'Открываю браузер', url: 'https://www.google.com' };
  if (/(блокнот|notepad)/i.test(low)) return { label: 'Открываю Блокнот', launch: 'notepad' };
  if (/(калькулятор|calc)/i.test(low)) return { label: 'Открываю Калькулятор', launch: 'calc' };
  if (/(проводник|explorer)/i.test(low)) return { label: 'Открываю Проводник', launch: 'explorer' };
  if (/(настройки|параметры|settings)/i.test(low)) return { label: 'Открываю Настройки Windows', url: 'ms-settings:' };

  return null;
}

export class SkydiveEngine {
  private readonly controller = new WindowsDesktopController();
  private readonly overlay = new SkydiveOverlayManager();
  private running = false;
  private abortCtrl: AbortController | null = null;
  private totalCostUsd = 0;

  constructor(
    private readonly vault: SecretVault,
    private readonly emit: (ev: SkydiveEvent) => void
  ) {}

  isRunning(): boolean {
    return this.running;
  }

  clearAnnotations(): void {
    void this.overlay.setAnnotations([]);
    this.overlay.hide();
  }

  stop(reason = 'Остановлено'): void {
    if (!this.running) {
      this.overlay.hide();
      return;
    }
    this.running = false;
    this.abortCtrl?.abort();
    this.abortCtrl = null;
    try {
      globalShortcut.unregister('CommandOrControl+Shift+X');
    } catch {
      // ignore
    }
    this.overlay.hide();
    this.emit({ type: 'status', running: false, message: reason, totalCostUsd: this.totalCostUsd });
  }

  dispose(): void {
    this.stop();
    this.overlay.destroy();
    this.controller.dispose();
  }

  private async captureScreenJpegBase64(): Promise<string> {
    const sources = await desktopCapturer.getSources({
      types: ['screen'],
      thumbnailSize: { width: 960, height: 540 },
    });
    const primary = sources[0];
    if (!primary) throw new Error('Не удалось захватить экран (desktopCapturer)');
    return primary.thumbnail.toJPEG(56).toString('base64');
  }

  private async checkFailSafe(): Promise<boolean> {
    try {
      const pos = await this.controller.getCursorPos();
      return pos.x <= 4 && pos.y <= 4;
    } catch {
      return false;
    }
  }

  async start(params: SkydiveStartParams): Promise<void> {
    if (this.running) {
      this.stop('Новая команда');
    }

    // 1. Instant local Fast-Path (~40ms, zero cloud latency, zero cost!)
    const fast = matchLocalFastPath(params.goal, params.mode);
    if (fast) {
      const t0 = Date.now();
      try {
        if (fast.url) {
          await shell.openExternal(fast.url);
        } else if (fast.launch) {
          await this.controller.launchApp(fast.launch);
        }
        const durationMs = Date.now() - t0;
        this.emit({
          type: 'step',
          running: false,
          step: 1,
          maxSteps: 1,
          thought: fast.label,
          actionsSummary: fast.url ? `open_url(${fast.url})` : `launch(${fast.launch})`,
          durationMs,
          costUsd: 0,
          totalCostUsd: 0,
        });
        this.emit({ type: 'speak', speakText: fast.label });
        this.emit({ type: 'done', running: false, message: fast.label, totalCostUsd: 0 });
        return;
      } catch {
        // fall through to Vision loop if fast-path failed
      }
    }

    this.running = true;
    this.abortCtrl = new AbortController();
    this.totalCostUsd = 0;

    const maxSteps = Math.max(1, Math.min(20, params.maxSteps ?? (params.mode === 'guide' ? 1 : 10)));

    try {
      globalShortcut.register('CommandOrControl+Shift+X', () => {
        this.stop('Остановлено (Ctrl+Shift+X)');
      });
    } catch {
      // ignore
    }

    this.emit({
      type: 'status',
      running: true,
      message: params.mode === 'guide' ? 'Ищу элемент на экране...' : 'Выполняю...',
      totalCostUsd: 0,
    });

    try {
      await this.controller.ensureStarted();
      await this.overlay.show(params.goal.slice(0, 48), params.mode);
      await this.overlay.setAnnotations([]);

      const historySummary: string[] = [];

      for (let step = 1; step <= maxSteps; step++) {
        if (!this.running || this.abortCtrl?.signal.aborted) break;
        if (await this.checkFailSafe()) {
          this.stop('FailSafe: мышь в углу (0,0)');
          return;
        }

        const t0 = Date.now();

        const [screenshotB64, windows, uiElements] = await Promise.all([
          this.captureScreenJpegBase64(),
          this.controller.listWindows().catch(() => []),
          this.controller.getUiElements().catch(() => []),
        ]);

        if (!this.running || this.abortCtrl?.signal.aborted) break;

        const winListText = windows
          .slice(0, 10)
          .map((w) => `- ${w.processName}: ${w.title}`)
          .join('\n');

        const uiListText = uiElements
          .slice(0, 38)
          .map((el, i) => `[${i + 1}] ${el.controlType} "${el.name}" (x=${el.x},y=${el.y},w=${el.w},h=${el.h})`)
          .join('\n');

        const userPrompt = [
          `Задача: ${params.goal}`,
          historySummary.length > 0 ? `Сделано:\n${historySummary.slice(-4).join('\n')}` : '',
          winListText ? `Окна:\n${winListText}` : '',
          uiListText ? `UI-элементы активного окна (точные координаты 0..1000):\n${uiListText}` : '',
          `Шаг ${step}/${maxSteps}. Верни JSON.`,
        ]
          .filter(Boolean)
          .join('\n\n');

        const payloadMessages: OpenAIMessagePayload[] = [
          {
            role: 'system',
            content: params.mode === 'guide' ? SYSTEM_PROMPT_GUIDE : SYSTEM_PROMPT_ACT,
          },
          {
            role: 'user',
            content: [
              { type: 'text', text: userPrompt },
              {
                type: 'image_url',
                image_url: { url: `data:image/jpeg;base64,${screenshotB64}` },
              },
            ],
          },
        ];

        const completion = await runChatCompletion(
          {
            provider: params.provider,
            model: params.model,
            messages: payloadMessages,
            temperature: 0.1,
            maxTokens: 550,
            stream: false,
            signal: this.abortCtrl?.signal,
          },
          this.vault
        );

        if (!this.running || this.abortCtrl?.signal.aborted) break;

        const inTokens = 420 + estimateTokens(userPrompt) + 280;
        const outTokens = estimateTokens(completion.content);
        const stepCost = estimateCostUsd(completion.provider, completion.model, inTokens, outTokens);
        this.totalCostUsd += stepCost;

        const plan = parseSkydiveJson(completion.content);

        if (plan.speak) {
          this.emit({ type: 'speak', speakText: plan.speak });
        }

        const actionLogs: string[] = [];
        const annotations: SkydiveAnnotation[] = [];

        for (const act of plan.actions) {
          if (!this.running || this.abortCtrl?.signal.aborted) break;
          if (await this.checkFailSafe()) {
            this.stop('FailSafe: мышь в углу (0,0)');
            return;
          }

          if (act.type === 'annotate' || params.mode === 'guide') {
            annotations.push({
              kind: act.kind || 'box',
              x: act.x ?? 500,
              y: act.y ?? 500,
              width: act.width ?? 140,
              height: act.height ?? 46,
              label: act.label || plan.thought,
            });
            actionLogs.push(`highlight(${act.x ?? 500},${act.y ?? 500})`);
            continue;
          }

          switch (act.type) {
            case 'open_url': {
              if (act.url) {
                await shell.openExternal(act.url);
                actionLogs.push(`open_url(${act.url.slice(0, 32)})`);
              }
              break;
            }
            case 'move': {
              const nx = act.x ?? 500;
              const ny = act.y ?? 500;
              const { dipX, dipY } = this.controller.toPhysicalPixels(nx, ny);
              await this.overlay.moveCursor(dipX, dipY, false);
              await this.controller.move(nx, ny);
              actionLogs.push(`move(${nx},${ny})`);
              break;
            }
            case 'click': {
              const nx = act.x ?? 500;
              const ny = act.y ?? 500;
              const { dipX, dipY } = this.controller.toPhysicalPixels(nx, ny);
              await this.overlay.moveCursor(dipX, dipY, true);
              await this.controller.click(nx, ny);
              actionLogs.push(`click(${nx},${ny})`);
              break;
            }
            case 'double_click': {
              const nx = act.x ?? 500;
              const ny = act.y ?? 500;
              const { dipX, dipY } = this.controller.toPhysicalPixels(nx, ny);
              await this.overlay.moveCursor(dipX, dipY, true);
              await this.controller.doubleClick(nx, ny);
              actionLogs.push(`dblclick(${nx},${ny})`);
              break;
            }
            case 'right_click': {
              const nx = act.x ?? 500;
              const ny = act.y ?? 500;
              const { dipX, dipY } = this.controller.toPhysicalPixels(nx, ny);
              await this.overlay.moveCursor(dipX, dipY, true);
              await this.controller.rightClick(nx, ny);
              actionLogs.push(`rclick(${nx},${ny})`);
              break;
            }
            case 'drag': {
              await this.controller.drag(act.x ?? 500, act.y ?? 500, act.x2 ?? 500, act.y2 ?? 500);
              actionLogs.push(`drag`);
              break;
            }
            case 'scroll': {
              await this.controller.scroll(act.x ?? 500, act.y ?? 500, act.delta ?? -360);
              actionLogs.push(`scroll(${act.delta ?? -360})`);
              break;
            }
            case 'type': {
              if (act.text) {
                await this.controller.typeText(act.text);
                actionLogs.push(`type("${act.text.slice(0, 22)}")`);
              }
              break;
            }
            case 'hotkey': {
              if (act.keys) {
                await this.controller.hotkey(act.keys);
                actionLogs.push(`key(${act.keys})`);
              }
              break;
            }
            case 'focus_window': {
              if (act.title) {
                await this.controller.focusWindow(act.title);
                actionLogs.push(`focus("${act.title}")`);
              }
              break;
            }
            case 'launch_app': {
              if (act.command) {
                await this.controller.launchApp(act.command);
                actionLogs.push(`launch(${act.command})`);
              }
              break;
            }
            case 'wait': {
              await sleep(Math.min(2000, Math.max(50, act.ms ?? 250)));
              break;
            }
          }
          await sleep(18);
        }

        if (annotations.length > 0) {
          await this.overlay.setAnnotations(annotations);
        }

        const durationMs = Date.now() - t0;
        const summary = actionLogs.join(' → ') || (plan.done ? 'Готово' : 'Наблюдение');
        historySummary.push(`Шаг ${step}: ${plan.thought} [${summary}]`);

        this.emit({
          type: 'step',
          running: true,
          step,
          maxSteps,
          thought: plan.thought,
          actionsSummary: summary,
          durationMs,
          costUsd: stepCost,
          totalCostUsd: this.totalCostUsd,
        });

        if (plan.done) {
          if (params.mode === 'guide') {
            setTimeout(() => {
              if (!this.running) this.overlay.hide();
            }, 8000);
          } else {
            this.overlay.hide();
          }
          this.running = false;
          try {
            globalShortcut.unregister('CommandOrControl+Shift+X');
          } catch {
            // ignore
          }
          this.emit({
            type: 'done',
            running: false,
            message: plan.thought || 'Готово',
            totalCostUsd: this.totalCostUsd,
          });
          return;
        }

        await sleep(90);
      }

      if (this.running) {
        this.stop('Достигнут лимит шагов');
      }
    } catch (err) {
      if (!this.running) return;
      const msg = err instanceof Error ? err.message : String(err);
      this.stop(`Ошибка: ${msg}`);
      this.emit({ type: 'error', running: false, message: msg, totalCostUsd: this.totalCostUsd });
    }
  }
}
