import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Check,
  ChevronDown,
  ChevronRight,
  Copy,
  FileCode,
  RotateCcw,
  Sparkles,
  Terminal,
} from 'lucide-react';
import type { ChatMessageRecord, ToolCallRecord } from '@aether/ai-core';
import { hydrateMermaidBlocks, renderMarkdownHtml } from '../utils/markdown.js';

interface MessageBubbleProps {
  message: ChatMessageRecord;
  isStreaming?: boolean;
  thinkingDefaultOpen?: boolean;
  canRegenerate?: boolean;
  onRegenerate?: () => void;
}

const FILE_CTX_MARKER = '\n\n---\n[Контекст файла: ';

function splitUserContentAndFiles(raw: string): { text: string; files: string[] } {
  const idx = raw.indexOf(FILE_CTX_MARKER);
  if (idx === -1) return { text: raw, files: [] };
  const text = raw.slice(0, idx).trim();
  const rest = raw.slice(idx);
  const files: string[] = [];
  const regex = /\[Контекст файла:\s*([^\]]+)\]/g;
  let match: RegExpExecArray | null = regex.exec(rest);
  while (match) {
    files.push(match[1].trim());
    match = regex.exec(rest);
  }
  return { text, files };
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

const AgentStepBox: React.FC<{ tc: ToolCallRecord; index: number; total: number }> = ({
  tc,
  index,
  total,
}) => {
  const [expanded, setExpanded] = useState(Boolean(tc.diff) || tc.status === 'error');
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

  return (
    <div className="agent-step-box">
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

      <div className="agent-step-meta">
        {argPreview && <div className="agent-step-pipe">│ {argPreview}</div>}
        <div className="agent-step-pipe">│ Status: {statusLabel}</div>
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
  isStreaming,
  thinkingDefaultOpen = false,
  canRegenerate,
  onRegenerate,
}) => {
  const [thinkingOpen, setThinkingOpen] = useState(thinkingDefaultOpen);
  const [copied, setCopied] = useState(false);
  const contentRef = useRef<HTMLDivElement>(null);

  const renderedHtml = useMemo(() => {
    if (message.role === 'user') return '';
    return renderMarkdownHtml(message.content || '');
  }, [message.content, message.role]);

  const userParsed = useMemo(() => {
    if (message.role !== 'user') return { text: '', files: [] as string[] };
    return splitUserContentAndFiles(message.content || '');
  }, [message.content, message.role]);

  useEffect(() => {
    if (!contentRef.current || message.role === 'user' || isStreaming) return;
    void hydrateMermaidBlocks(contentRef.current);
  }, [renderedHtml, isStreaming, message.role]);

  const handleContainerClick = (e: React.MouseEvent<HTMLDivElement>) => {
    const target = e.target as HTMLElement | null;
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
    navigator.clipboard?.writeText(message.content || '').catch(() => {});
    setCopied(true);
    setTimeout(() => setCopied(false), 1200);
  };

  if (message.role === 'user') {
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

          {userParsed.text && <div>{userParsed.text}</div>}
        </div>
      </div>
    );
  }

  const providerBadge =
    message.provider && message.model
      ? `${message.provider} · ${message.model}`
      : message.provider || message.model || '';

  return (
    <div className="msg-row assistant">
      <div className="assistant-avatar" aria-hidden="true">
        <Sparkles size={12} />
      </div>

      <div className="assistant-body">
        <div className="msg-meta">
          <span className="msg-author">Aether</span>
          {providerBadge && <span className="msg-model-tag">{providerBadge}</span>}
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

        {!isStreaming && message.content && (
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
