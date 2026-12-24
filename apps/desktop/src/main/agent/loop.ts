import {
  runChatCompletion,
  toOpenAIMessages,
  type ImageAttachment,
  type OpenAIMessagePayload,
  type SelectableProvider,
  type ToolCallRecord,
} from '@aether/ai-core';
import type { AetherDatabase } from '../db';
import type { SecretVault } from '../secrets';
import type { PhoneBridge } from '../phoneBridge';
import type { AccountSessionManager } from '../accountRunner';
import type { McpManager } from './mcpClient';
import {
  buildDiffPreview,
  BUILTIN_AGENT_TOOLS,
  executeBuiltinTool,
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

    const history = [...existingMessages, userMsg];
    const workspaceRoot = conv?.workspacePath || '';

    void this.runLoop({
      conversationId: params.conversationId,
      assistantMessageId: assistantMsg.id,
      history,
      systemPrompt: conv?.systemPrompt || '',
      provider: params.provider,
      model: params.model,
      agentMode: params.agentMode,
      workspaceRoot,
      approvalPolicy: params.approvalPolicy,
      signal: controller.signal,
    });

    return { userMessageId: userMsg.id, assistantMessageId: assistantMsg.id };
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
    signal: AbortSignal;
  }): Promise<void> {
    let accContent = '';
    let accReasoning = '';
    let usedProvider: string = ctx.provider;
    let usedModel: string = ctx.model;
    const allToolCalls: ToolCallRecord[] = [];

    try {
      // Account / Subscription mode selected directly in the chat composer!
      if (ctx.provider.startsWith('account:')) {
        const accId = ctx.provider.slice('account:'.length);
        const profile = this.db.listWebAccounts().find((a) => a.id === accId);
        if (!profile) {
          throw new Error('Выбранный аккаунт не найден. Добавьте его в Настройках → Аккаунты.');
        }
        const lastUser = ctx.history[ctx.history.length - 1];
        const result = await this.accounts.runAccountTurn({
          profile,
          conversationId: ctx.conversationId,
          history: ctx.history,
          prompt: lastUser?.content || '',
          images: lastUser?.images || [],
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
      } else {
        const phoneStatus = this.phoneBridge.getStatus();

        // If routing via iPhone Gateway and NOT using desktop local Agent tools, stream straight through iPhone :8080!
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
              `Ты работаешь в режиме Aether Agent Mode. Рабочая папка: ${ctx.workspaceRoot || '(не выбрана)'}. Используй доступные инструменты для чтения/правки файлов, запуска команд и MCP, а затем дай краткий итог.`,
            ]
              .filter(Boolean)
              .join('\n\n')
          : ctx.systemPrompt;

        const { messages: initialWire, hasImages } = toOpenAIMessages(ctx.history, agentPrompt);
        const wireMessages: OpenAIMessagePayload[] = [...initialWire];
        const tools = ctx.agentMode ? [...BUILTIN_AGENT_TOOLS, ...this.mcp.getToolDefinitions()] : undefined;

        const maxSteps = ctx.agentMode ? 8 : 1;

        for (let step = 0; step < maxSteps; step++) {
          let stepContent = '';
          const output = await runChatCompletion(
            {
              provider: ctx.provider,
              model: ctx.model,
              messages: wireMessages,
              tools,
              hasImages,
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

          if (!ctx.agentMode || output.toolCalls.length === 0) {
            break;
          }

          // Append assistant message with tool_calls for next agent turn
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

            const diff = buildDiffPreview(tc.name, parsedArgs, ctx.workspaceRoot);
            const record: ToolCallRecord = {
              id: tc.id,
              name: tc.name,
              argumentsJson: tc.arguments,
              status: 'pending',
              diff,
            };
            allToolCalls.push(record);
            this.emitStream({
              conversationId: ctx.conversationId,
              messageId: ctx.assistantMessageId,
              type: 'tool_call',
              toolCall: { ...record },
            });

            const needsApproval =
              ctx.approvalPolicy === 'ask' ||
              (ctx.approvalPolicy === 'safe' && !READ_ONLY_TOOLS.has(tc.name));

            let approved = true;
            if (needsApproval) {
              approved = await this.requestUserApproval({
                requestId: `appr_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
                conversationId: ctx.conversationId,
                toolCallId: tc.id,
                toolName: tc.name,
                argumentsJson: tc.arguments,
                previewDiff: diff,
                summary: `Агент хочет выполнить ${tc.name}`,
              });
            }

            if (!approved) {
              record.status = 'rejected';
              record.result = 'Отклонено пользователем.';
              this.emitStream({
                conversationId: ctx.conversationId,
                messageId: ctx.assistantMessageId,
                type: 'tool_update',
                toolCall: { ...record },
              });
              wireMessages.push({
                role: 'tool',
                tool_call_id: tc.id,
                content: 'User rejected this tool call.',
              });
              continue;
            }

            record.status = 'running';
            this.emitStream({
              conversationId: ctx.conversationId,
              messageId: ctx.assistantMessageId,
              type: 'tool_update',
              toolCall: { ...record },
            });

            try {
              const toolOutput = this.mcp.isMcpTool(tc.name)
                ? await this.mcp.callTool(tc.name, parsedArgs)
                : await executeBuiltinTool(tc.name, parsedArgs, ctx.workspaceRoot);

              record.status = 'completed';
              record.result = toolOutput.slice(0, 4000);
              this.emitStream({
                conversationId: ctx.conversationId,
                messageId: ctx.assistantMessageId,
                type: 'tool_update',
                toolCall: { ...record },
              });
              wireMessages.push({
                role: 'tool',
                tool_call_id: tc.id,
                content: toolOutput,
              });
            } catch (toolErr) {
              const errMsg = toolErr instanceof Error ? toolErr.message : String(toolErr);
              record.status = 'error';
              record.result = errMsg;
              this.emitStream({
                conversationId: ctx.conversationId,
                messageId: ctx.assistantMessageId,
                type: 'tool_update',
                toolCall: { ...record },
              });
              wireMessages.push({
                role: 'tool',
                tool_call_id: tc.id,
                content: `Tool execution error: ${errMsg}`,
              });
            }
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
