import fs from 'node:fs';
import path from 'node:path';
import {
  DEFAULT_APP_PREFERENCES,
  runChatCompletion,
  SYSTEM_PROMPT_PRESETS,
  toOpenAIMessages,
  type AppPreferences,
  type ImageAttachment,
  type OpenAIMessagePayload,
  type SelectableProvider,
  type ToolCallRecord,
  type ToolDefinition,
} from '@aether/ai-core';
import type { AetherDatabase } from '../db';
import type { SecretVault } from '../secrets';
import type { PhoneBridge } from '../phoneBridge';
import type { AccountSessionManager } from '../accountRunner';
import type { McpManager } from './mcpClient';
import {
  buildDiffPreview,
  captureRollbackSnapshot,
  executeBuiltinTool,
  getEnabledBuiltinTools,
  READ_ONLY_TOOLS,
} from './tools';

export interface ApprovalPayload {
  requestId: string;
  conversationId: string;
  toolCallId: string;
  toolName: string;
  argumentsJson: string;
  previewDiff?: string;
  summary: string;
}

export interface AgentStreamEvent {
  conversationId: string;
  messageId: string;
  type: 'token' | 'reasoning' | 'meta' | 'tool_call' | 'tool_update' | 'done' | 'error';
  delta?: string;
  provider?: string;
  model?: string;
  toolCall?: ToolCallRecord;
  error?: string;
}

interface ParsedAccountToolCall {
  name: string;
  arguments: Record<string, unknown>;
}

function parseAccountToolCalls(text: string): ParsedAccountToolCall[] {
  const out: ParsedAccountToolCall[] = [];
  const regex = /```aether_tool\s*([\s\S]*?)```/gi;
  let match: RegExpExecArray | null = regex.exec(text);
  while (match) {
    try {
      const parsed = JSON.parse(match[1].trim()) as {
        name?: string;
        arguments?: Record<string, unknown>;
      };
      if (parsed && typeof parsed.name === 'string' && parsed.name.trim()) {
        out.push({
          name: parsed.name.trim(),
          arguments:
            parsed.arguments && typeof parsed.arguments === 'object' ? parsed.arguments : {},
        });
      }
    } catch {
      // ignore malformed blocks
    }
    match = regex.exec(text);
  }
  return out;
}

function readWorkspaceSkills(workspaceRoot: string): string {
  if (!workspaceRoot) return '';
  const sections: string[] = [];
  const candidateDirs = [
    path.join(workspaceRoot, '.aether', 'skills'),
    path.join(workspaceRoot, '.agents', 'skills'),
  ];
  for (const dir of candidateDirs) {
    try {
      if (!fs.existsSync(dir) || !fs.statSync(dir).isDirectory()) continue;
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        if (sections.length >= 6) break;
        if (entry.isFile() && entry.name.endsWith('.md')) {
          const raw = fs.readFileSync(path.join(dir, entry.name), 'utf8').trim();
          if (raw) sections.push(`### Workspace Skill: ${entry.name}\n${raw.slice(0, 2500)}`);
        } else if (entry.isDirectory()) {
          const skillMd = path.join(dir, entry.name, 'SKILL.md');
          if (fs.existsSync(skillMd) && fs.statSync(skillMd).isFile()) {
            const raw = fs.readFileSync(skillMd, 'utf8').trim();
            if (raw) sections.push(`### Workspace Skill: ${entry.name}\n${raw.slice(0, 2500)}`);
          }
        }
      }
    } catch {
      // ignore
    }
  }
  return sections.length > 0 ? `[Скиллы проекта]\n${sections.join('\n\n')}` : '';
}

function readWorkspaceRules(workspaceRoot: string): string {
  if (!workspaceRoot) return '';
  for (const name of ['.aetherrules', 'AGENTS.md', '.cursorrules']) {
    try {
      const p = path.join(workspaceRoot, name);
      if (fs.existsSync(p) && fs.statSync(p).isFile()) {
        const raw = fs.readFileSync(p, 'utf8').trim();
        if (raw) {
          return `[Правила проекта из ${name}]\n${raw.slice(0, 8000)}`;
        }
      }
    } catch {
      // ignore
    }
  }
  return '';
}

function buildAccountAgentPreamble(tools: ToolDefinition[], workspaceRoot: string, baseSystem: string): string {
  const toolSpec = tools
    .map((t) => `- ${t.function.name}: ${t.function.description} | params: ${JSON.stringify(t.function.parameters)}`)
    .join('\n');

  return [
    baseSystem,
    `[AETHER AUTONOMOUS AGENT MODE]`,
    `Рабочая папка: ${workspaceRoot || '(не выбрана — доступны browse_page, fetch_web_page и MCP)'}`,
    `Доступные инструменты:\n${toolSpec}`,
    `Если нужно вызвать инструмент, верни блок строго в формате:`,
    '```aether_tool\n{"name":"read_file","arguments":{"relativePath":"package.json"}}\n```',
    `Можно вызвать несколько блоков подряд. После получения результата [TOOL_RESULT] продолжи задачу и проверь результат. Когда задача полностью выполнена, дай финальный чистый ответ БЕЗ блоков aether_tool.`,
  ]
    .filter(Boolean)
    .join('\n\n');
}

export class AgentRunner {
  private controllers = new Map<string, AbortController>();
  private pendingApprovals = new Map<string, (approved: boolean) => void>();

  constructor(
    private readonly db: AetherDatabase,
    private readonly vault: SecretVault,
    private readonly phoneBridge: PhoneBridge,
    private readonly accounts: AccountSessionManager,
    private readonly mcp: McpManager,
    private readonly emitStream: (ev: AgentStreamEvent) => void,
    private readonly emitApproval: (req: ApprovalPayload) => void
  ) {}

  getPreferences(): AppPreferences {
    const raw = this.db.getSetting('app.preferences');
    if (!raw) {
      return {
        ...DEFAULT_APP_PREFERENCES,
        enabledTools: { ...DEFAULT_APP_PREFERENCES.enabledTools },
        favoriteModels: [...DEFAULT_APP_PREFERENCES.favoriteModels],
        promptTemplates: [...DEFAULT_APP_PREFERENCES.promptTemplates],
        skills: [...DEFAULT_APP_PREFERENCES.skills],
        plugins: [...DEFAULT_APP_PREFERENCES.plugins],
      };
    }
    try {
      const parsed = JSON.parse(raw) as Partial<AppPreferences>;
      const migratedMaxTokens =
        typeof parsed.maxTokens === 'number' && parsed.maxTokens <= 4096 ? 16384 : parsed.maxTokens;
      return {
        ...DEFAULT_APP_PREFERENCES,
        ...parsed,
        ...(migratedMaxTokens ? { maxTokens: migratedMaxTokens } : {}),
        enabledTools: {
          ...DEFAULT_APP_PREFERENCES.enabledTools,
          ...(parsed.enabledTools || {}),
        },
        favoriteModels: Array.isArray(parsed.favoriteModels) ? parsed.favoriteModels : [],
        promptTemplates: Array.isArray(parsed.promptTemplates)
          ? parsed.promptTemplates
          : [...DEFAULT_APP_PREFERENCES.promptTemplates],
        skills:
          Array.isArray(parsed.skills) && parsed.skills.length > 0
            ? parsed.skills
            : [...DEFAULT_APP_PREFERENCES.skills],
        plugins:
          Array.isArray(parsed.plugins) && parsed.plugins.length > 0
            ? parsed.plugins
            : [...DEFAULT_APP_PREFERENCES.plugins],
      };
    } catch {
      return {
        ...DEFAULT_APP_PREFERENCES,
        enabledTools: { ...DEFAULT_APP_PREFERENCES.enabledTools },
      };
    }
  }

  private resolveSystemPrompt(
    convPrompt: string,
    prefs: AppPreferences,
    workspaceRoot: string,
    userText: string = ''
  ): string {
    const base = convPrompt.trim()
      ? convPrompt.trim()
      : prefs.systemPromptPreset === 'custom'
        ? prefs.customSystemPrompt.trim()
        : SYSTEM_PROMPT_PRESETS[prefs.systemPromptPreset]?.prompt || '';

    const parts = [base];
    if (prefs.userMemory?.trim()) {
      parts.push(`[Память о пользователе]\n${prefs.userMemory.trim()}`);
    }

    const lowUser = userText.toLowerCase();
    const activePlugins = (prefs.plugins || []).filter((p) => p.enabled);
    if (activePlugins.length > 0) {
      const pluginBlocks = activePlugins
        .map((p) => {
          const lines = [`- Плагин «${p.name}»`];
          if (p.rulesPrompt) lines.push(`  Правило: ${p.rulesPrompt}`);
          for (const sk of p.skills || []) {
            lines.push(`  Скилл /${sk.slug} (${sk.name}): ${sk.instructions}`);
          }
          return lines.join('\n');
        })
        .join('\n');
      parts.push(`[Активные плагины]\n${pluginBlocks}`);
    }

    const activeSkills = (prefs.skills || []).filter(
      (s) => s.enabled || (s.slug && lowUser.includes(`/${s.slug.toLowerCase()}`))
    );
    if (activeSkills.length > 0) {
      const skillBlocks = activeSkills
        .map((s) => `- /${s.slug} (${s.name}): ${s.instructions}`)
        .join('\n');
      parts.push(`[Активные скиллы]\n${skillBlocks}`);
    }

    const rules = readWorkspaceRules(workspaceRoot);
    if (rules) {
      parts.push(rules);
    }
    const wsSkills = readWorkspaceSkills(workspaceRoot);
    if (wsSkills) {
      parts.push(wsSkills);
    }
    return parts.filter(Boolean).join('\n\n');
  }

  abort(conversationId: string): void {
    const ctrl = this.controllers.get(conversationId);
    if (ctrl) ctrl.abort();
  }

  resolveApproval(requestId: string, approved: boolean): void {
    const fn = this.pendingApprovals.get(requestId);
    if (fn) {
      this.pendingApprovals.delete(requestId);
      fn(approved);
    }
  }

  async startTurn(params: {
    conversationId: string;
    content: string;
    images: ImageAttachment[];
    provider: SelectableProvider;
    model: string;
    agentMode: boolean;
    approvalPolicy: 'ask' | 'safe' | 'auto';
  }): Promise<{ userMessageId: string; assistantMessageId: string }> {
    const existingMessages = this.db.listMessages(params.conversationId);
    const conv = this.db.getConversation(params.conversationId);

    const userMsg = this.db.insertMessage({
      conversationId: params.conversationId,
      role: 'user',
      content: params.content,
      images: params.images,
    });

    if (conv && existingMessages.length === 0) {
      const autoTitle = params.content.trim().slice(0, 48) || 'Скриншот задачи';
      this.db.updateConversation(conv.id, {
        title: autoTitle,
        provider: params.provider,
        model: params.model,
        agentMode: params.agentMode,
      });
    }

    const assistantMsg = this.db.insertMessage({
      conversationId: params.conversationId,
      role: 'assistant',
      content: '',
      reasoning: '',
      provider: params.provider,
      model: params.model,
      toolCalls: [],
    });

    const controller = new AbortController();
    this.controllers.set(params.conversationId, controller);

    const prefs = this.getPreferences();
    const rawHistory = [...existingMessages, userMsg];
    const history =
      prefs.historyLimit > 0 && rawHistory.length > prefs.historyLimit
        ? rawHistory.slice(-prefs.historyLimit)
        : rawHistory;
    const workspaceRoot = conv?.workspacePath || '';

    void this.runLoop({
      conversationId: params.conversationId,
      assistantMessageId: assistantMsg.id,
      history,
      systemPrompt: this.resolveSystemPrompt(conv?.systemPrompt || '', prefs, workspaceRoot, params.content),
      provider: params.provider,
      model: params.model,
      agentMode: params.agentMode,
      workspaceRoot,
      approvalPolicy: params.approvalPolicy,
      prefs,
      signal: controller.signal,
    });

    return { userMessageId: userMsg.id, assistantMessageId: assistantMsg.id };
  }

  private async executeSingleTool(params: {
    tcId: string;
    name: string;
    argumentsJson: string;
    parsedArgs: Record<string, unknown>;
    conversationId: string;
    assistantMessageId: string;
    workspaceRoot: string;
    approvalPolicy: 'ask' | 'safe' | 'auto';
    allToolCalls: ToolCallRecord[];
  }): Promise<string> {
    const {
      tcId,
      name,
      argumentsJson,
      parsedArgs,
      conversationId,
      assistantMessageId,
      workspaceRoot,
      approvalPolicy,
      allToolCalls,
    } = params;

    const diff = buildDiffPreview(name, parsedArgs, workspaceRoot);
    const record: ToolCallRecord = {
      id: tcId,
      name,
      argumentsJson,
      status: 'pending',
      diff,
    };
    allToolCalls.push(record);
    this.emitStream({
      conversationId,
      messageId: assistantMessageId,
      type: 'tool_call',
      toolCall: { ...record },
    });

    const needsApproval =
      approvalPolicy === 'ask' ||
      (approvalPolicy === 'safe' && !READ_ONLY_TOOLS.has(name));

    let approved = true;
    if (needsApproval) {
      approved = await this.requestUserApproval({
        requestId: `appr_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
        conversationId,
        toolCallId: tcId,
        toolName: name,
        argumentsJson,
        previewDiff: diff,
        summary: `Агент запрашивает выполнение ${name}`,
      });
    }

    if (!approved) {
      record.status = 'rejected';
      record.result = 'Отклонено пользователем.';
      this.emitStream({
        conversationId,
        messageId: assistantMessageId,
        type: 'tool_update',
        toolCall: { ...record },
      });
      return 'User rejected this tool call.';
    }

    // Capture file snapshot BEFORE destructive/write operations for 1-click Rollback
    const rollbackSnap = captureRollbackSnapshot(name, parsedArgs, workspaceRoot);
    if (rollbackSnap) {
      record.rollback = rollbackSnap;
    }

    record.status = 'running';
    this.emitStream({
      conversationId,
      messageId: assistantMessageId,
      type: 'tool_update',
      toolCall: { ...record },
    });

    const t0 = Date.now();
    try {
      const toolOutput = this.mcp.isMcpTool(name)
        ? await this.mcp.callTool(name, parsedArgs)
        : await executeBuiltinTool(name, parsedArgs, workspaceRoot);

      record.durationMs = Date.now() - t0;
      record.status = 'completed';
      record.result = toolOutput.slice(0, 4000);
      this.emitStream({
        conversationId,
        messageId: assistantMessageId,
        type: 'tool_update',
        toolCall: { ...record },
      });
      return toolOutput;
    } catch (toolErr) {
      const errMsg = toolErr instanceof Error ? toolErr.message : String(toolErr);
      record.durationMs = Date.now() - t0;
      record.status = 'error';
      record.result = errMsg;
      this.emitStream({
        conversationId,
        messageId: assistantMessageId,
        type: 'tool_update',
        toolCall: { ...record },
      });
      return `Tool execution error: ${errMsg}`;
    }
  }

  private async runLoop(ctx: {
    conversationId: string;
    assistantMessageId: string;
    history: ReturnType<AetherDatabase['listMessages']>;
    systemPrompt: string;
    provider: SelectableProvider;
    model: string;
    agentMode: boolean;
    workspaceRoot: string;
    approvalPolicy: 'ask' | 'safe' | 'auto';
    prefs: AppPreferences;
    signal: AbortSignal;
  }): Promise<void> {
    let accContent = '';
    let accReasoning = '';
    let usedProvider: string = ctx.provider;
    let usedModel: string = ctx.model;
    const allToolCalls: ToolCallRecord[] = [];
    const maxSteps = Math.max(1, Math.min(35, ctx.prefs.maxAgentSteps || 20));
    const activeTools = [
      ...getEnabledBuiltinTools(ctx.prefs.enabledTools),
      ...this.mcp.getToolDefinitions(),
    ];

    try {
      if (ctx.provider.startsWith('account:')) {
        const accId = ctx.provider.slice('account:'.length);
        const profile = this.db.listWebAccounts().find((a) => a.id === accId);
        if (!profile) {
          throw new Error('Выбранный аккаунт не найден. Добавьте его в Настройках → Аккаунты.');
        }

        const lastUser = ctx.history[ctx.history.length - 1];
        const useAccountAgent =
          ctx.agentMode && ctx.prefs.accountAgentBridge && Boolean(ctx.workspaceRoot) && activeTools.length > 0;
        const loopLimit = useAccountAgent ? maxSteps : 1;

        let currentPrompt = useAccountAgent
          ? `${buildAccountAgentPreamble(activeTools, ctx.workspaceRoot, ctx.systemPrompt)}\n\nЗадача пользователя:\n${lastUser?.content || ''}`
          : lastUser?.content || '';
        let currentImages = lastUser?.images || [];

        for (let step = 0; step < loopLimit; step++) {
          let stepOutput = '';
          const result = await this.accounts.runAccountTurn({
            profile,
            selectedModel: ctx.model,
            conversationId: ctx.conversationId,
            history: ctx.history,
            prompt: currentPrompt,
            images: currentImages,
            skipContextHandoff: step > 0,
            startFreshChat: ctx.prefs.accountNewChatMode,
            signal: ctx.signal,
            callbacks: {
              onMeta: (p, m) => {
                usedProvider = p;
                usedModel = m;
                this.emitStream({
                  conversationId: ctx.conversationId,
                  messageId: ctx.assistantMessageId,
                  type: 'meta',
                  provider: p,
                  model: m,
                });
              },
              onToken: (delta) => {
                stepOutput += delta;
                accContent += delta;
                this.emitStream({
                  conversationId: ctx.conversationId,
                  messageId: ctx.assistantMessageId,
                  type: 'token',
                  delta,
                });
              },
            },
          });

          usedProvider = result.provider;
          usedModel = result.model;
          currentImages = [];

          if (!useAccountAgent) break;

          const parsedCalls = parseAccountToolCalls(stepOutput || result.content);
          if (parsedCalls.length === 0) break;

          const resultBlocks: string[] = [];
          for (let i = 0; i < parsedCalls.length; i++) {
            const call = parsedCalls[i];
            const out = await this.executeSingleTool({
              tcId: `acc_call_${step}_${i}_${Date.now()}`,
              name: call.name,
              argumentsJson: JSON.stringify(call.arguments),
              parsedArgs: call.arguments,
              conversationId: ctx.conversationId,
              assistantMessageId: ctx.assistantMessageId,
              workspaceRoot: ctx.workspaceRoot,
              approvalPolicy: ctx.approvalPolicy,
              allToolCalls,
            });
            resultBlocks.push(`[TOOL_RESULT ${call.name}]\n${out.slice(0, 8000)}`);
          }

          if (accContent && !accContent.endsWith('\n')) {
            accContent += '\n\n';
            this.emitStream({
              conversationId: ctx.conversationId,
              messageId: ctx.assistantMessageId,
              type: 'token',
              delta: '\n\n',
            });
          }

          currentPrompt = `${resultBlocks.join('\n\n')}\n\nПродолжай выполнение задачи. Если нужны ещё инструменты — вызови блок aether_tool; если готово — напиши итоговый ответ.`;
        }
      } else {
        const phoneStatus = this.phoneBridge.getStatus();

        if (phoneStatus.enabled && !ctx.agentMode) {
          await this.streamViaPhoneGateway(ctx, {
            onMeta: (p, m) => {
              usedProvider = p;
              usedModel = m;
              this.emitStream({
                conversationId: ctx.conversationId,
                messageId: ctx.assistantMessageId,
                type: 'meta',
                provider: p,
                model: m,
              });
            },
            onReasoning: (d) => {
              accReasoning += d;
              this.emitStream({
                conversationId: ctx.conversationId,
                messageId: ctx.assistantMessageId,
                type: 'reasoning',
                delta: d,
              });
            },
            onToken: (d) => {
              accContent += d;
              this.emitStream({
                conversationId: ctx.conversationId,
                messageId: ctx.assistantMessageId,
                type: 'token',
                delta: d,
              });
            },
          });
        } else {
          const agentPrompt = ctx.agentMode
            ? [
                ctx.systemPrompt,
                `Ты работаешь в режиме Aether Autonomous Agent Mode (лимит шагов: ${maxSteps}). Рабочая папка: ${ctx.workspaceRoot || '(не выбрана)'}. Сначала кратко набросай план шагов, затем используй доступные инструменты и MCP, проверяй результат тестами/сборкой и дай точный структурированный итог.`,
              ]
                .filter(Boolean)
                .join('\n\n')
            : ctx.systemPrompt;

          const { messages: initialWire, hasImages } = toOpenAIMessages(ctx.history, agentPrompt);
          const wireMessages: OpenAIMessagePayload[] = [...initialWire];
          const fileOnlyTools = activeTools.filter(
            (t) => t.function.name === 'create_pdf' || t.function.name === 'create_file'
          );
          const tools = ctx.agentMode
            ? activeTools.length > 0
              ? activeTools
              : undefined
            : fileOnlyTools.length > 0
              ? fileOnlyTools
              : undefined;
          const loopSteps = ctx.agentMode ? maxSteps : 3;

          for (let step = 0; step < loopSteps; step++) {
            let stepContent = '';
            const output = await runChatCompletion(
              {
                provider: ctx.provider,
                model: ctx.model,
                messages: wireMessages,
                tools,
                hasImages,
                temperature: ctx.prefs.temperature,
                maxTokens: Math.max(8192, ctx.prefs.maxTokens || 16384),
                stream: ctx.prefs.streamingEnabled,
                signal: ctx.signal,
                callbacks: {
                  onMeta: (meta) => {
                    usedProvider = meta.provider;
                    usedModel = meta.model;
                    this.emitStream({
                      conversationId: ctx.conversationId,
                      messageId: ctx.assistantMessageId,
                      type: 'meta',
                      provider: meta.provider,
                      model: meta.model,
                    });
                  },
                  onReasoning: (delta) => {
                    accReasoning += delta;
                    this.emitStream({
                      conversationId: ctx.conversationId,
                      messageId: ctx.assistantMessageId,
                      type: 'reasoning',
                      delta,
                    });
                  },
                  onToken: (delta) => {
                    stepContent += delta;
                    accContent += delta;
                    this.emitStream({
                      conversationId: ctx.conversationId,
                      messageId: ctx.assistantMessageId,
                      type: 'token',
                      delta,
                    });
                  },
                },
              },
              this.vault
            );

            usedProvider = output.provider;
            usedModel = output.model;

            // Guard against thinking models exhausting tokens before writing final answer or calling create_pdf
            if (step === 0 && !stepContent.trim() && output.toolCalls.length === 0 && accReasoning.length > 100) {
              wireMessages.push({
                role: 'user',
                content:
                  'Дай сразу готовый финальный результат (если нужен PDF/файл — вызови create_pdf/create_file) кратко и без длинных размышлений.',
              });
              continue;
            }

            if (output.toolCalls.length === 0) {
              break;
            }

            wireMessages.push({
              role: 'assistant',
              content: stepContent || null,
              tool_calls: output.toolCalls.map((tc) => ({
                id: tc.id,
                type: 'function',
                function: { name: tc.name, arguments: tc.arguments },
              })),
            });

            for (const tc of output.toolCalls) {
              let parsedArgs: Record<string, unknown> = {};
              try {
                parsedArgs = JSON.parse(tc.arguments || '{}') as Record<string, unknown>;
              } catch {
                parsedArgs = {};
              }

              const toolOutput = await this.executeSingleTool({
                tcId: tc.id,
                name: tc.name,
                argumentsJson: tc.arguments,
                parsedArgs,
                conversationId: ctx.conversationId,
                assistantMessageId: ctx.assistantMessageId,
                workspaceRoot: ctx.workspaceRoot,
                approvalPolicy: ctx.approvalPolicy,
                allToolCalls,
              });

              wireMessages.push({
                role: 'tool',
                tool_call_id: tc.id,
                content: toolOutput,
              });
            }

            if (accContent && !accContent.endsWith('\n')) {
              accContent += '\n\n';
              this.emitStream({
                conversationId: ctx.conversationId,
                messageId: ctx.assistantMessageId,
                type: 'token',
                delta: '\n\n',
              });
            }
          }
        }
      }

      this.db.updateMessage(ctx.assistantMessageId, {
        content: accContent || '(Пустой ответ)',
        reasoning: accReasoning || undefined,
        provider: usedProvider,
        model: usedModel,
        toolCalls: allToolCalls.length > 0 ? allToolCalls : undefined,
      });

      this.emitStream({
        conversationId: ctx.conversationId,
        messageId: ctx.assistantMessageId,
        type: 'done',
        provider: usedProvider,
        model: usedModel,
      });
    } catch (err) {
      const aborted = ctx.signal.aborted;
      const errMsg = aborted ? 'Генерация остановлена.' : err instanceof Error ? err.message : String(err);
      this.db.updateMessage(ctx.assistantMessageId, {
        content: accContent ? `${accContent}\n\n_${errMsg}_` : `Ошибка: ${errMsg}`,
        reasoning: accReasoning || undefined,
        provider: usedProvider,
        model: usedModel,
        toolCalls: allToolCalls.length > 0 ? allToolCalls : undefined,
      });
      this.emitStream({
        conversationId: ctx.conversationId,
        messageId: ctx.assistantMessageId,
        type: aborted ? 'done' : 'error',
        error: aborted ? undefined : errMsg,
      });
    } finally {
      this.controllers.delete(ctx.conversationId);
    }
  }

  private async streamViaPhoneGateway(
    ctx: {
      history: ReturnType<AetherDatabase['listMessages']>;
      systemPrompt: string;
      provider: SelectableProvider;
      model: string;
      prefs: AppPreferences;
      signal: AbortSignal;
    },
    cbs: {
      onMeta: (p: string, m: string) => void;
      onReasoning: (d: string) => void;
      onToken: (d: string) => void;
    }
  ): Promise<void> {
    const url = `${this.phoneBridge.getApiBaseUrl()}/solve/stream`;
    const wireMessages = ctx.history.map((m) => ({
      role: m.role,
      content: m.content,
      images: (m.images ?? []).map((i) => ({ base64: i.base64, mimeType: i.mimeType })),
    }));

    const res = await fetch(url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...this.phoneBridge.authHeaders(),
      },
      body: JSON.stringify({
        provider: ctx.provider,
        model: ctx.model,
        systemPrompt: ctx.systemPrompt,
        temperature: ctx.prefs.temperature,
        messages: wireMessages,
      }),
      signal: ctx.signal,
    });

    if (!res.ok) {
      throw new Error(`iPhone Gateway HTTP ${res.status}: ${await res.text()}`);
    }
    if (!res.body) return;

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
        const dataStr = line.slice(5).trim();
        if (!dataStr || dataStr === '[DONE]') continue;
        const ev = JSON.parse(dataStr) as {
          type?: string;
          delta?: string;
          provider?: string;
          model?: string;
          error?: string;
        };
        if (ev.type === 'meta') cbs.onMeta(ev.provider || ctx.provider, ev.model || ctx.model);
        else if (ev.type === 'reasoning' && ev.delta) cbs.onReasoning(ev.delta);
        else if (ev.type === 'token' && ev.delta) cbs.onToken(ev.delta);
        else if (ev.type === 'error' && ev.error) throw new Error(ev.error);
      }
    }
  }

  private requestUserApproval(payload: ApprovalPayload): Promise<boolean> {
    return new Promise((resolve) => {
      this.pendingApprovals.set(payload.requestId, resolve);
      this.emitApproval(payload);
    });
  }
}
