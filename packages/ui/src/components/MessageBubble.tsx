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

const ToolCallRow: React.FC<{ tc: ToolCallRecord }> = ({ tc }) => {
  const [expanded, setExpanded] = useState(Boolean(tc.diff) || tc.status === 'error');
  const hasDetails = Boolean(tc.diff || tc.result || tc.argumentsJson);

  return (
    <div className="tool-card">
      <button
        type="button"
        className="tool-card-head"
        onClick={() => hasDetails && setExpanded((v) => !v)}
      >
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 7, color: 'var(--cyan)', minWidth: 0 }}>
          {hasDetails ? (expanded ? <ChevronDown size={12} /> : <ChevronRight size={12} />) : null}
          <Terminal size={12} />
          <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
            {tc.name}
          </span>
        </span>
        <span
          className={`mini-chip ${
            tc.status === 'completed' ? 'green' : tc.status === 'error' || tc.status === 'rejected' ? 'red' : ''
          }`}
        >
          {tc.status}
        </span>
      </button>
      {expanded && hasDetails && (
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
            <>
              <div style={{ color: 'var(--text-muted)', marginBottom: tc.result ? 6 : 0 }}>
                args: {tc.argumentsJson}
              </div>
              {tc.result && <div>{tc.result}</div>}
            </>
          )}
        </div>
      )}
    </div>
  );
};

export const MessageBubble: React.FC<MessageBubbleProps> = ({
  message,
  isStreaming,
  canRegenerate,
  onRegenerate,
}) => {
  const [thinkingOpen, setThinkingOpen] = useState(false);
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
                  <FileCode size={11} color="var(--cyan)" />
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
        <Sparkles size={13} />
      </div>

      <div className="assistant-body">
        <div className="msg-meta">
          <span className="msg-author">Aether</span>
          {providerBadge && <span className="msg-model-tag">{providerBadge}</span>}
          {isStreaming && <span className="streaming-dot" title="Генерация ответа..." />}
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
          <div className="tool-cards">
            {message.toolCalls.map((tc) => (
              <ToolCallRow key={tc.id} tc={tc} />
            ))}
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
                ? '<span class="thinking-pulse">Генерирую ответ...</span>'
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
                title="Перегенерировать ответ текущей моделью"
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
