import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Check,
  ChevronDown,
  ChevronRight,
  Copy,
  Edit2,
  FileCode,
  FolderOpen,
  RotateCcw,
  Sparkles,
  Terminal,
  Undo2,
  Volume2,
  VolumeX,
} from 'lucide-react';
import {
  estimateCostUsd,
  estimateTokens,
  formatMoney,
  formatTokenCount,
  getModelPricing,
  type ChatMessageRecord,
  type CurrencyCode,
  type FileRollbackSnapshot,
  type ToolCallRecord,
} from '@aether/ai-core';
import { hydrateMermaidBlocks, renderMarkdownHtml } from '../utils/markdown.js';

interface FileArtifactMeta {
  name: string;
  path: string;
  sizeBytes: number;
  kind: 'pdf' | 'file';
}

function extractFileArtifacts(toolCalls?: ToolCallRecord[]): FileArtifactMeta[] {
  if (!toolCalls || toolCalls.length === 0) return [];
  const out: FileArtifactMeta[] = [];
  const regex = /\[\[AETHER_FILE:(\{[\s\S]*?\})\]\]/g;
  for (const tc of toolCalls) {
    if (!tc.result) continue;
    let m: RegExpExecArray | null = regex.exec(tc.result);
    while (m) {
      try {
        const parsed = JSON.parse(m[1]) as FileArtifactMeta;
        if (parsed && parsed.name && parsed.path) out.push(parsed);
      } catch {
        // ignore
      }
      m = regex.exec(tc.result);
    }
    regex.lastIndex = 0;
  }
  return out;
}

interface MessageBubbleProps {
  message: ChatMessageRecord;
  promptTokensEstimate?: number;
  showCost?: boolean;
  currency?: CurrencyCode;
  isStreaming?: boolean;
  thinkingDefaultOpen?: boolean;
  canRegenerate?: boolean;
  onRegenerate?: () => void;
  onEditUserMessage?: (message: ChatMessageRecord, newText: string) => void;
  onRollbackTool?: (snapshot: FileRollbackSnapshot) => Promise<{ ok: boolean; message: string }>;
  onOpenLocalFile?: (filePath: string) => void;
  onRevealLocalFile?: (filePath: string) => void;
  onSaveLocalFileAs?: (sourcePath: string, defaultName: string) => void;
  onExportHtmlToPdf?: (html: string) => Promise<void>;
}

const FILE_CTX_MARKER = '\n\n---\n[Контекст файла: ';

function splitUserContentAndFiles(raw: string): { text: string; files: string[]; rawFilesTail: string } {
  const idx = raw.indexOf(FILE_CTX_MARKER);
  if (idx === -1) return { text: raw, files: [], rawFilesTail: '' };
  const text = raw.slice(0, idx).trim();
  const rest = raw.slice(idx);
  const files: string[] = [];
  const regex = /\[Контекст файла:\s*([^\]]+)\]/g;
  let match: RegExpExecArray | null = regex.exec(rest);
  while (match) {
    files.push(match[1].trim());
    match = regex.exec(rest);
  }
  return { text, files, rawFilesTail: rest };
}

function stripInternalToolBlocks(raw: string): string {
  return raw.replace(/```aether_tool[\s\S]*?```/gi, '').trim();
}

function summarizeArgs(argsJson: string): string {
  try {
    const obj = JSON.parse(argsJson) as Record<string, unknown>;
    const pairs = Object.entries(obj).slice(0, 2);
    if (pairs.length === 0) return '';
    return pairs
      .map(([k, v]) => `${k}: ${typeof v === 'string' ? v.slice(0, 72) : JSON.stringify(v).slice(0, 72)}`)
      .join(' · ');
  } catch {
    return argsJson.slice(0, 90);
  }
}

const AgentStepBox: React.FC<{
  tc: ToolCallRecord;
  index: number;
  total: number;
  onRollback?: (snapshot: FileRollbackSnapshot) => Promise<{ ok: boolean; message: string }>;
}> = ({ tc, index, total, onRollback }) => {
  const [expanded, setExpanded] = useState(Boolean(tc.diff) || tc.status === 'error');
  const [rollbackNote, setRollbackNote] = useState<string>('');
  const [rolled, setRolled] = useState(Boolean(tc.rolledBack));

  const argPreview = summarizeArgs(tc.argumentsJson);
  const statusLabel =
    tc.status === 'completed'
      ? `Success${tc.durationMs !== undefined ? ` (${tc.durationMs}ms)` : ''}`
      : tc.status === 'running'
        ? 'Running...'
        : tc.status === 'error'
          ? 'Error'
          : tc.status === 'rejected'
            ? 'Rejected'
            : 'Pending approval';

  const fileArtifacts = useMemo(() => extractFileArtifacts(message.toolCalls), [message.toolCalls]);

  return (
    <div className="agent-step-box">
      <div className="agent-step-head-wrap">
        <button
          type="button"
          className="agent-step-head"
          onClick={() => setExpanded((v) => !v)}
        >
          <span className="agent-step-title">
            {expanded ? <ChevronDown size={11} /> : <ChevronRight size={11} />}
            <span>
              [STEP {index + 1}/{total}] EXECUTING {tc.name}
            </span>
          </span>
          <span
            className={`mini-chip ${
              tc.status === 'completed' ? 'green' : tc.status === 'error' || tc.status === 'rejected' ? 'red' : ''
            }`}
          >
            {statusLabel}
          </span>
        </button>

        {tc.rollback && tc.status === 'completed' && onRollback && (
          <button
            type="button"
            className="rollback-btn"
            disabled={rolled}
            title={`Откатить изменение ${tc.rollback.relativePath}`}
            onClick={async () => {
              const res = await onRollback(tc.rollback!);
              setRollbackNote(res.message);
              if (res.ok) setRolled(true);
            }}
          >
            <Undo2 size={11} />
            <span>{rolled ? 'Откачено' : 'Откатить'}</span>
          </button>
        )}
      </div>

      <div className="agent-step-meta">
        {argPreview && <div className="agent-step-pipe">│ {argPreview}</div>}
        <div className="agent-step-pipe">│ Status: {statusLabel}</div>
        {rollbackNote && (
          <div className="agent-step-pipe" style={{ color: 'var(--green)' }}>
            │ {rollbackNote}
          </div>
        )}
      </div>

      {expanded && (tc.diff || tc.result) && (
        <div className="tool-card-body">
          {tc.diff ? (
            tc.diff.split('\n').map((line, i) => (
              <div
                key={i}
                className={line.startsWith('+') ? 'diff-add' : line.startsWith('-') ? 'diff-del' : ''}
              >
                {line}
              </div>
            ))
          ) : (
            <div>{tc.result}</div>
          )}
        </div>
      )}
    </div>
  );
};

export const MessageBubble: React.FC<MessageBubbleProps> = ({
  message,
  promptTokensEstimate = 0,
  showCost = true,
  currency = 'RUB',
  isStreaming,
  thinkingDefaultOpen = false,
  canRegenerate,
  onRegenerate,
  onEditUserMessage,
  onRollbackTool,
  onOpenLocalFile,
  onRevealLocalFile,
  onSaveLocalFileAs,
  onExportHtmlToPdf,
}) => {
  const [thinkingOpen, setThinkingOpen] = useState(thinkingDefaultOpen);
  const [copied, setCopied] = useState(false);
  const [speaking, setSpeaking] = useState(false);
  const [editing, setEditing] = useState(false);
  const [editDraft, setEditDraft] = useState('');
  const contentRef = useRef<HTMLDivElement>(null);

  const cleanAssistantContent = useMemo(() => {
    if (message.role === 'user') return '';
    return stripInternalToolBlocks(message.content || '');
  }, [message.content, message.role]);

  const renderedHtml = useMemo(() => {
    if (message.role === 'user') return '';
    return renderMarkdownHtml(cleanAssistantContent);
  }, [cleanAssistantContent, message.role]);

  const userParsed = useMemo(() => {
    if (message.role !== 'user') return { text: '', files: [] as string[], rawFilesTail: '' };
    return splitUserContentAndFiles(message.content || '');
  }, [message.content, message.role]);

  useEffect(() => {
    if (!contentRef.current || message.role === 'user' || isStreaming) return;
    void hydrateMermaidBlocks(contentRef.current);
  }, [renderedHtml, isStreaming, message.role]);

  const handleContainerClick = (e: React.MouseEvent<HTMLDivElement>) => {
    const target = e.target as HTMLElement | null;
    const pdfBtn = target?.closest<HTMLButtonElement>('.aether-code-pdf');
    if (pdfBtn && onExportHtmlToPdf) {
      const rawHtml = decodeURIComponent(pdfBtn.dataset.pdf || '');
      if (!rawHtml) return;
      const oldText = pdfBtn.textContent;
      pdfBtn.textContent = 'Создаю PDF...';
      void onExportHtmlToPdf(rawHtml).finally(() => {
        pdfBtn.textContent = 'PDF готов!';
        setTimeout(() => {
          pdfBtn.textContent = oldText || 'Скачать PDF';
        }, 1600);
      });
      return;
    }

    const copyBtn = target?.closest<HTMLButtonElement>('.aether-code-copy');
    if (!copyBtn) return;
    const raw = decodeURIComponent(copyBtn.dataset.copy || '');
    if (!raw) return;
    navigator.clipboard?.writeText(raw).catch(() => {});
    const oldText = copyBtn.textContent;
    copyBtn.textContent = 'Скопировано';
    setTimeout(() => {
      copyBtn.textContent = oldText || 'Копировать';
    }, 1200);
  };

  const copyWholeMessage = () => {
    navigator.clipboard?.writeText(cleanAssistantContent || message.content || '').catch(() => {});
    setCopied(true);
    setTimeout(() => setCopied(false), 1200);
  };

  const toggleSpeak = () => {
    if (!('speechSynthesis' in window)) return;
    if (speaking) {
      window.speechSynthesis.cancel();
      setSpeaking(false);
      return;
    }
    window.speechSynthesis.cancel();
    const plain = cleanAssistantContent.replace(/```[\s\S]*?```/g, ' блок кода ').replace(/[#*_`]/g, '');
    const utter = new SpeechSynthesisUtterance(plain.slice(0, 3500));
    utter.lang = 'ru-RU';
    utter.onend = () => setSpeaking(false);
    utter.onerror = () => setSpeaking(false);
    setSpeaking(true);
    window.speechSynthesis.speak(utter);
  };

  if (message.role === 'user') {
    const fileArtifacts = useMemo(() => extractFileArtifacts(message.toolCalls), [message.toolCalls]);

  return (
      <div className="msg-row user">
        <div className="msg-bubble user-bubble">
          {userParsed.files.length > 0 && (
            <div className="msg-file-chips">
              {userParsed.files.map((f) => (
                <span key={f} className="file-context-chip static" title={f}>
                  <FileCode size={11} />
                  @{f.split('/').pop()}
                </span>
              ))}
            </div>
          )}

          {message.images && message.images.length > 0 && (
            <div className="msg-images">
              {message.images.map((img) =>
                img.base64 ? (
                  <img
                    key={img.id}
                    src={
                      img.base64.startsWith('data:')
                        ? img.base64
                        : `data:${img.mimeType || 'image/png'};base64,${img.base64}`
                    }
                    alt={img.name || 'attachment'}
                  />
                ) : (
                  <span key={img.id} className="pill-badge">
                    Изображение ({img.mimeType})
                  </span>
                )
              )}
            </div>
          )}

          {editing ? (
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8, minWidth: 260 }}>
              <textarea
                rows={3}
                value={editDraft}
                onChange={(e) => setEditDraft(e.target.value)}
                style={{ padding: 8, fontSize: 13 }}
              />
              <div style={{ display: 'flex', gap: 6, justifyContent: 'flex-end' }}>
                <button type="button" className="btn-ghost" style={{ padding: '4px 9px', fontSize: 11.5 }} onClick={() => setEditing(false)}>
                  Отмена
                </button>
                <button
                  type="button"
                  className="btn-primary"
                  style={{ padding: '4px 10px', fontSize: 11.5 }}
                  onClick={() => {
                    const clean = editDraft.trim();
                    setEditing(false);
                    if (clean && onEditUserMessage) {
                      onEditUserMessage(message, clean + userParsed.rawFilesTail);
                    }
                  }}
                >
                  Сохранить и переспросить
                </button>
              </div>
            </div>
          ) : (
            <>
              {userParsed.text && <div>{userParsed.text}</div>}
              {onEditUserMessage && !isStreaming && (
                <div className="user-edit-bar">
                  <button
                    type="button"
                    className="msg-action-btn"
                    title="Отредактировать и перезапустить ветку с этого сообщения"
                    onClick={() => {
                      setEditDraft(userParsed.text);
                      setEditing(true);
                    }}
                  >
                    <Edit2 size={11} />
                    <span>Изменить</span>
                  </button>
                </div>
              )}
            </>
          )}
        </div>
      </div>
    );
  }

  const providerBadge =
    message.provider && message.model
      ? `${message.provider} · ${message.model}`
      : message.provider || message.model || '';

  const outTokens = estimateTokens(cleanAssistantContent + (message.reasoning || ''));
  const totalMsgTokens = promptTokensEstimate + outTokens;
  const pricing = getModelPricing(message.provider || '', message.model || '', currency);
  const msgCost = estimateCostUsd(message.provider || '', message.model || '', promptTokensEstimate, outTokens);

  const fileArtifacts = useMemo(() => extractFileArtifacts(message.toolCalls), [message.toolCalls]);

  return (
    <div className="msg-row assistant">
      <div className="assistant-avatar" aria-hidden="true">
        <Sparkles size={12} />
      </div>

      <div className="assistant-body">
        <div className="msg-meta">
          <span className="msg-author">Aether</span>
          {providerBadge && <span className="msg-model-tag">{providerBadge}</span>}
          {showCost && !isStreaming && outTokens > 0 && (
            <span
              className="msg-cost-tag mono"
              title={
                pricing.isSubscription
                  ? 'Подписка аккаунта'
                  : pricing.isFree
                    ? 'Бесплатная модель'
                    : `~${promptTokensEstimate} вход + ~${outTokens} выход токенов (${pricing.badge} за 1M)`
              }
            >
              ~{formatTokenCount(totalMsgTokens)} ток. · {pricing.isSubscription ? 'Подписка' : pricing.isFree ? (currency === 'RUB' ? '0 ₽' : '$0') : `~${formatMoney(msgCost, currency)}`}
            </span>
          )}
          {isStreaming && <span className="streaming-dot" title="Выполнение..." />}
        </div>

        {message.reasoning && (
          <div className="thinking-box">
            <button
              type="button"
              className="thinking-toggle"
              onClick={() => setThinkingOpen((prev) => !prev)}
            >
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                <Sparkles size={12} />
                Размышления ({message.reasoning.length} симв.)
              </span>
              {thinkingOpen ? <ChevronDown size={13} /> : <ChevronRight size={13} />}
            </button>
            {thinkingOpen && <div className="thinking-body">{message.reasoning}</div>}
          </div>
        )}

        {message.toolCalls && message.toolCalls.length > 0 && (
          <div className="agent-execution-frame">
            <div className="agent-frame-banner">
              <span className="agent-frame-badge">
                <Terminal size={11} />
                AETHER AGENT · {isStreaming ? 'RUNNING AUTONOMOUS TASK' : 'AUTONOMOUS EXECUTION'}
              </span>
              <span className="mono" style={{ fontSize: 10.5, color: 'var(--text-muted)' }}>
                {message.toolCalls.length} шагов
              </span>
            </div>
            <div className="agent-steps-stack">
              {message.toolCalls.map((tc, idx) => (
                <AgentStepBox
                  key={tc.id}
                  tc={tc}
                  index={idx}
                  total={message.toolCalls!.length}
                  onRollback={onRollbackTool}
                />
              ))}
            </div>
          </div>
        )}

        <div
          ref={contentRef}
          className="aether-md"
          onClick={handleContainerClick}
          dangerouslySetInnerHTML={{
            __html:
              renderedHtml ||
              (isStreaming
                ? '<span class="thinking-pulse">Думаю и выполняю задачу...</span>'
                : ''),
          }}
        />

        {fileArtifacts.length > 0 && (
          <div className="file-artifacts-stack">
            {fileArtifacts.map((art, idx) => (
              <div key={`${art.path}_${idx}`} className="file-artifact-card">
                <div className="file-artifact-left">
                  <span className={`file-artifact-badge ${art.kind === 'pdf' ? 'pdf' : ''}`}>
                    {art.kind === 'pdf' ? 'PDF' : 'FILE'}
                  </span>
                  <div className="file-artifact-info">
                    <strong className="file-artifact-name" title={art.path}>{art.name}</strong>
                    <span className="file-artifact-meta mono">
                      {Math.max(1, Math.round((art.sizeBytes || 0) / 1024))} КБ · Готовый файл
                    </span>
                  </div>
                </div>
                <div className="file-artifact-actions">
                  {onOpenLocalFile && (
                    <button
                      type="button"
                      className="btn-primary btn-xs"
                      onClick={() => onOpenLocalFile(art.path)}
                    >
                      Открыть
                    </button>
                  )}
                  {onRevealLocalFile && (
                    <button
                      type="button"
                      className="btn-ghost btn-xs"
                      title="Показать в Проводнике"
                      onClick={() => onRevealLocalFile(art.path)}
                    >
                      <FolderOpen size={11} /> В папке
                    </button>
                  )}
                  {onSaveLocalFileAs && (
                    <button
                      type="button"
                      className="btn-ghost btn-xs"
                      onClick={() => onSaveLocalFileAs(art.path, art.name)}
                    >
                      Сохранить как…
                    </button>
                  )}
                </div>
              </div>
            ))}
          </div>
        )}

        {!isStreaming && cleanAssistantContent && (
          <div className="msg-actions-bar">
            <button
              type="button"
              className="msg-action-btn"
              title="Копировать ответ"
              onClick={copyWholeMessage}
            >
              {copied ? <Check size={12} color="var(--green)" /> : <Copy size={12} />}
              <span>{copied ? 'Скопировано' : 'Копировать'}</span>
            </button>

            <button
              type="button"
              className="msg-action-btn"
              title={speaking ? 'Остановить озвучку' : 'Озвучить ответ'}
              onClick={toggleSpeak}
            >
              {speaking ? <VolumeX size={12} /> : <Volume2 size={12} />}
              <span>{speaking ? 'Стоп' : 'Озвучить'}</span>
            </button>

            {canRegenerate && onRegenerate && (
              <button
                type="button"
                className="msg-action-btn"
                title="Перегенерировать ответ"
                onClick={onRegenerate}
              >
                <RotateCcw size={12} />
                <span>Повторить</span>
              </button>
            )}
          </div>
        )}
      </div>
    </div>
  );
};
