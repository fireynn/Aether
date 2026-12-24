import { desktopCapturer, globalShortcut } from 'electron';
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
Ты видишь скриншот экрана (нормализованные координаты x: 0..1000 слева направо, y: 0..1000 сверху вниз) и список открытых окон.
Отвечай СТРОГО одним JSON-объектом БЕЗ markdown-обёрток:
{
  "thought": "коротко что делаю (1 фраза)",
  "done": false,
  "speak": "короткая фраза для озвучки (опционально)",
  "actions": [
    {"type":"click","x":500,"y":300},
    {"type":"type","text":"привет"},
    {"type":"hotkey","keys":"enter"}
  ]
}
Доступные actions:
- {"type":"click","x":0..1000,"y":0..1000}
- {"type":"double_click","x":0..1000,"y":0..1000}
- {"type":"right_click","x":0..1000,"y":0..1000}
- {"type":"drag","x":..,"y":..,"x2":..,"y2":..}
- {"type":"scroll","x":..,"y":..,"delta":-360} (минус=вниз, плюс=вверх)
- {"type":"type","text":"..."} (вводит текст через буфер обмена, поддерживает русский)
- {"type":"hotkey","keys":"ctrl+l"} (enter, tab, esc, win, alt+f4, ctrl+c, ctrl+v, ctrl+t и т.д.)
- {"type":"focus_window","title":"часть заголовка окна"}
- {"type":"launch_app","command":"notepad"} (или calc, chrome, msedge, explorer)
- {"type":"wait","ms":500}
- {"type":"annotate","kind":"box","x":..,"y":..,"width":120,"height":48,"label":"подпись"}

Правила скорости и безопасности:
1. Объединяй логичные подряд идущие шаги в один массив actions (например click по полю -> type -> hotkey enter) чтобы работать максимально быстро!
2. Когда задача полностью выполнена, верни "done": true, "actions": [] и короткий итог в "thought" и "speak".
3. НИКОГДА не совершай необратимых действий (оплата, удаление важных файлов, отправка писем) без явного подтверждения — остановись с "done": true и предупреди пользователя.
4. НИКОГДА не решай и не обходи CAPTCHA / антибот-проверки — остановись с "done": true и попроси пользователя пройти проверку вручную.`;

const SYSTEM_PROMPT_GUIDE = `Ты — Aether Skydive в режиме ПОКАЗАТЬ (Guide Mode).
Ты НЕ кликаешь сам, а рисуешь на экране пользователя яркие подсказки (box/circle/label), показывая куда нажать или что сделать.
Координаты нормализованы: x: 0..1000, y: 0..1000.
Отвечай СТРОГО одним JSON-объектом:
{
  "thought": "пошаговое объяснение пользователю",
  "done": true,
  "speak": "короткая голосовая подсказка куда нажать",
  "actions": [
    {"type":"annotate","kind":"box","x":120,"y":85,"width":140,"height":44,"label":"1. Нажмите сюда"}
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

  stop(reason = 'Остановлено пользователем'): void {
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
      thumbnailSize: { width: 1280, height: 720 },
    });
    const primary = sources[0];
    if (!primary) throw new Error('Не удалось захватить экран (desktopCapturer)');
    const jpegBuf = primary.thumbnail.toJPEG(62);
    return jpegBuf.toString('base64');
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
      this.stop('Перезапуск Skydive');
    }
    this.running = true;
    this.abortCtrl = new AbortController();
    this.totalCostUsd = 0;

    const maxSteps = Math.max(1, Math.min(25, params.maxSteps ?? (params.mode === 'guide' ? 1 : 12)));

    try {
      globalShortcut.register('CommandOrControl+Shift+X', () => {
        this.stop('Мгновенная остановка (Ctrl+Shift+X)');
      });
    } catch {
      // ignore shortcut collision
    }

    this.emit({
      type: 'status',
      running: true,
      message: `Skydive запущен (${params.mode === 'guide' ? 'Режим «Показать»' : 'Режим «Действовать»'})`,
      totalCostUsd: 0,
    });

    try {
      await this.controller.ensureStarted();
      await this.overlay.show(`Skydive: ${params.goal.slice(0, 48)}`, params.mode);
      await this.overlay.setAnnotations([]);

      const historySummary: string[] = [];

      for (let step = 1; step <= maxSteps; step++) {
        if (!this.running || this.abortCtrl?.signal.aborted) break;
        if (await this.checkFailSafe()) {
          this.stop('FailSafe: мышь в углу (0,0)');
          return;
        }

        const t0 = Date.now();
        await this.overlay.setStatus(`Шаг ${step}/${maxSteps}: анализирую экран...`, params.mode);

        const [screenshotB64, windows] = await Promise.all([
          this.captureScreenJpegBase64(),
          this.controller.listWindows().catch(() => []),
        ]);

        if (!this.running || this.abortCtrl?.signal.aborted) break;

        const winListText = windows
          .slice(0, 12)
          .map((w) => `- ${w.processName}: ${w.title}`)
          .join('\n');

        const userPrompt = [
          `Цель пользователя: ${params.goal}`,
          historySummary.length > 0 ? `Уже сделано:\n${historySummary.slice(-5).join('\n')}` : '',
          winListText ? `Открытые окна:\n${winListText}` : '',
          `Шаг ${step}/${maxSteps}. Верни следующий JSON.`,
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
            temperature: 0.15,
            maxTokens: 700,
            stream: false,
            signal: this.abortCtrl?.signal,
          },
          this.vault
        );

        if (!this.running || this.abortCtrl?.signal.aborted) break;

        // ~650 tokens for 1280x720 JPEG + prompt tokens
        const inTokens = 650 + estimateTokens(userPrompt) + 320;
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
              width: act.width,
              height: act.height,
              label: act.label || plan.thought,
            });
            actionLogs.push(`annotate(${act.x ?? 500},${act.y ?? 500})`);
            continue;
          }

          switch (act.type) {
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
              actionLogs.push(`double_click(${nx},${ny})`);
              break;
            }
            case 'right_click': {
              const nx = act.x ?? 500;
              const ny = act.y ?? 500;
              const { dipX, dipY } = this.controller.toPhysicalPixels(nx, ny);
              await this.overlay.moveCursor(dipX, dipY, true);
              await this.controller.rightClick(nx, ny);
              actionLogs.push(`right_click(${nx},${ny})`);
              break;
            }
            case 'drag': {
              await this.controller.drag(act.x ?? 500, act.y ?? 500, act.x2 ?? 500, act.y2 ?? 500);
              actionLogs.push(`drag(${act.x},${act.y}->${act.x2},${act.y2})`);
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
                actionLogs.push(`type("${act.text.slice(0, 24)}")`);
              }
              break;
            }
            case 'hotkey': {
              if (act.keys) {
                await this.controller.hotkey(act.keys);
                actionLogs.push(`hotkey(${act.keys})`);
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
              await sleep(Math.min(3000, Math.max(100, act.ms ?? 400)));
              actionLogs.push(`wait(${act.ms ?? 400}ms)`);
              break;
            }
          }
          await sleep(45);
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
          await this.overlay.setStatus(plan.thought || 'Готово!', params.mode);
          if (params.mode === 'guide') {
            // Keep annotations visible for 6 seconds so user can see where to click
            setTimeout(() => {
              if (!this.running) this.overlay.hide();
            }, 6000);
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
            message: plan.thought || 'Задача выполнена',
            totalCostUsd: this.totalCostUsd,
          });
          return;
        }

        await sleep(220);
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
