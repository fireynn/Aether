import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Check, ChevronDown, ChevronRight, Copy, Sparkles, Terminal } from 'lucide-react';
import type { ChatMessageRecord } from '@aether/ai-core';
import { hydrateMermaidBlocks, renderMarkdownHtml } from '../utils/markdown.js';

interface MessageBubbleProps {
  message: ChatMessageRecord;
  isStreaming?: boolean;
}

export const MessageBubble: React.FC<MessageBubbleProps> = ({ message, isStreaming }) => {
  const [thinkingOpen, setThinkingOpen] = useState(false);
  const [copied, setCopied] = useState(false);
  const contentRef = useRef<HTMLDivElement>(null);

  const renderedHtml = useMemo(() => {
    if (message.role === 'user') return '';
    return renderMarkdownHtml(message.content || '');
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

  return (
    <div className={`msg-row ${message.role === 'user' ? 'user' : 'assistant'}`}>
      <div className="msg-meta">
        <span>{message.role === 'user' ? 'Вы' : 'Aether'}</span>
        {message.provider && message.role === 'assistant' && (
          <span className="pill-badge" style={{ padding: '1px 7px', fontSize: 10.5 }}>
            {message.provider}
            {message.model ? ` • ${message.model}` : ''}
          </span>
        )}
        {message.role === 'assistant' && message.content && !isStreaming && (
          <button type="button" className="btn-icon" style={{ width: 22, height: 22 }} title="Копировать ответ" onClick={copyWholeMessage}>
            {copied ? <Check size={12} color="var(--green)" /> : <Copy size={12} />}
          </button>
        )}
      </div>

      <div className="msg-bubble">
        {message.images && message.images.length > 0 && (
          <div className="msg-images">
            {message.images.map((img) =>
              img.base64 ? (
                <img
                  key={img.id}
                  src={img.base64.startsWith('data:') ? img.base64 : `data:${img.mimeType || 'image/png'};base64,${img.base64}`}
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

        {message.role === 'user' ? (
          <div>{message.content}</div>
        ) : (
          <>
            {message.reasoning && (
              <div className="thinking-box">
                <button
                  type="button"
                  className="thinking-toggle"
                  onClick={() => setThinkingOpen((prev) => !prev)}
                >
                  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                    <Sparkles size={13} />
                    Рассуждения ({message.reasoning.length} симв.)
                  </span>
                  {thinkingOpen ? <ChevronDown size={14} /> : <ChevronRight size={14} />}
                </button>
                {thinkingOpen && <div className="thinking-body">{message.reasoning}</div>}
              </div>
            )}

            {message.toolCalls && message.toolCalls.length > 0 && (
              <div className="tool-cards">
                {message.toolCalls.map((tc) => (
                  <div key={tc.id} className="tool-card">
                    <div className="tool-card-head">
                      <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--cyan)' }}>
                        <Terminal size={13} />
                        {tc.name}
                      </span>
                      <span className={`pill-badge ${tc.status === 'completed' ? 'green' : tc.status === 'error' || tc.status === 'rejected' ? '' : 'accent'}`}>
                        {tc.status}
                      </span>
                    </div>
                    {(tc.diff || tc.result || tc.argumentsJson) && (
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
                ))}
              </div>
            )}

            <div
              ref={contentRef}
              className="aether-md"
              onClick={handleContainerClick}
              dangerouslySetInnerHTML={{
                __html: renderedHtml || (isStreaming ? '<span style="color:var(--text-muted)">Думаю...</span>' : ''),
              }}
            />
          </>
        )}
      </div>
    </div>
  );
};
