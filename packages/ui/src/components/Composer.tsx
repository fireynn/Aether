import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  FileCode,
  Image as ImageIcon,
  Plus,
  Send,
  Square,
  X,
  Zap,
} from 'lucide-react';
import type { ImageAttachment } from '@aether/ai-core';

interface SlashCommand {
  cmd: string;
  label: string;
  desc: string;
}

const SLASH_COMMANDS: SlashCommand[] = [
  { cmd: '/fix', label: '/fix', desc: 'Найти и исправить ошибку в коде' },
  { cmd: '/explain', label: '/explain', desc: 'Подробно объяснить код или задачу' },
  { cmd: '/review', label: '/review', desc: 'Сделать код-ревью и найти уязвимости' },
  { cmd: '/agent', label: '/agent', desc: 'Переключить Autonomous Agent Mode' },
  { cmd: '/clear', label: '/clear', desc: 'Создать новый чистый чат' },
  { cmd: '/settings', label: '/settings', desc: 'Открыть настройки Aether' },
];

interface ComposerProps {
  isDesktop: boolean;
  isStreaming: boolean;
  agentMode: boolean;
  enterToSend: boolean;
  workspacePath: string;
  activeLabel: string;
  mcpToolCount: number;
  attachedFiles: string[];
  onRemoveAttachedFile: (relPath: string) => void;
  onOpenFilesSidebar: () => void;
  onOpenMcpSettings: () => void;
  onOpenSettings: () => void;
  onToggleAgentMode: () => void;
  onNewChat: () => void;
  onSend: (text: string, images: ImageAttachment[]) => void;
  onAbort: () => void;
}

export const Composer: React.FC<ComposerProps> = ({
  isDesktop,
  isStreaming,
  agentMode,
  enterToSend,
  workspacePath,
  activeLabel,
  mcpToolCount,
  attachedFiles,
  onRemoveAttachedFile,
  onOpenFilesSidebar,
  onOpenMcpSettings,
  onOpenSettings,
  onToggleAgentMode,
  onNewChat,
  onSend,
  onAbort,
}) => {
  const [text, setText] = useState('');
  const [images, setImages] = useState<ImageAttachment[]>([]);
  const [slashIdx, setSlashIdx] = useState(0);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const textareaRef = useRef<HTMLTextAreaElement>(null);

  useEffect(() => {
    const el = textareaRef.current;
    if (!el) return;
    el.style.height = 'auto';
    el.style.height = `${Math.min(el.scrollHeight, 220)}px`;
  }, [text]);

  const slashMatches = useMemo(() => {
    if (!text.startsWith('/') || text.includes('\n') || text.includes(' ')) return [];
    const firstToken = text.toLowerCase();
    return SLASH_COMMANDS.filter((c) => c.cmd.startsWith(firstToken));
  }, [text]);

  useEffect(() => {
    setSlashIdx(0);
  }, [slashMatches.length]);

  const attachFile = (file: File) => {
    if (!file.type.startsWith('image/')) return;
    const reader = new FileReader();
    reader.onload = (ev) => {
      const dataUrl = ev.target?.result;
      if (typeof dataUrl !== 'string') return;
      const comma = dataUrl.indexOf(',');
      const base64 = comma >= 0 ? dataUrl.slice(comma + 1) : dataUrl;
      setImages((prev) => [
        ...prev,
        {
          id: `${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
          base64,
          mimeType: file.type || 'image/png',
          name: file.name,
          sizeBytes: file.size,
        },
      ]);
    };
    reader.readAsDataURL(file);
  };

  const handlePaste = (e: React.ClipboardEvent<HTMLTextAreaElement>) => {
    const items = e.clipboardData?.items;
    if (!items) return;
    for (let i = 0; i < items.length; i++) {
      if (items[i].type.startsWith('image/')) {
        const f = items[i].getAsFile();
        if (f) {
          attachFile(f);
          e.preventDefault();
          break;
        }
      }
    }
  };

  const applySlashCommand = (cmd: SlashCommand) => {
    if (cmd.cmd === '/agent') {
      if (isDesktop) onToggleAgentMode();
      setText('');
      return;
    }
    if (cmd.cmd === '/clear') {
      onNewChat();
      setText('');
      return;
    }
    if (cmd.cmd === '/settings') {
      onOpenSettings();
      setText('');
      return;
    }
    const templates: Record<string, string> = {
      '/fix': 'Найди и исправь ошибку в этом коде: ',
      '/explain': 'Подробно и понятно объясни, как это работает: ',
      '/review': 'Проведи код-ревью, найди риски и предложи улучшения: ',
    };
    setText(templates[cmd.cmd] || `${cmd.cmd} `);
    textareaRef.current?.focus();
  };

  const submit = () => {
    if (isStreaming) return;
    const trimmed = text.trim();
    if (!trimmed && images.length === 0 && attachedFiles.length === 0) return;

    if (trimmed === '/clear') {
      onNewChat();
      setText('');
      return;
    }
    if (trimmed === '/agent' && isDesktop) {
      onToggleAgentMode();
      setText('');
      return;
    }
    if (trimmed === '/settings') {
      onOpenSettings();
      setText('');
      return;
    }

    onSend(trimmed, images);
    setText('');
    setImages([]);
  };

  return (
    <div className="composer-dock">
      <div className="composer-shell">
        {slashMatches.length > 0 && (
          <div className="slash-popover">
            {slashMatches.map((item, idx) => (
              <button
                key={item.cmd}
                type="button"
                className={`slash-item ${idx === slashIdx ? 'active' : ''}`}
                onMouseEnter={() => setSlashIdx(idx)}
                onClick={() => applySlashCommand(item)}
              >
                <span className="slash-cmd">{item.label}</span>
                <span className="slash-desc">{item.desc}</span>
              </button>
            ))}
          </div>
        )}

        <div className="composer-box">
          <div className="composer-action-strip">
            <input
              ref={fileInputRef}
              type="file"
              accept="image/*"
              multiple
              hidden
              onChange={(e) => {
                const files = e.target.files;
                if (!files) return;
                for (let i = 0; i < files.length; i++) attachFile(files[i]);
                e.target.value = '';
              }}
            />

            {isDesktop && (
              <button
                type="button"
                className="composer-chip-btn"
                onClick={onOpenFilesSidebar}
                title={workspacePath ? 'Прикрепить @файл из проекта' : 'Открыть папку проекта'}
              >
                <Plus size={12} />
                <span>Контекст / Файл</span>
              </button>
            )}

            {isDesktop && (
              <button
                type="button"
                className="composer-chip-btn"
                onClick={onOpenMcpSettings}
                title="Управление MCP-инструментами"
              >
                <Zap size={12} />
                <span>MCP ({mcpToolCount})</span>
              </button>
            )}

            <button
              type="button"
              className="composer-chip-btn"
              onClick={() => fileInputRef.current?.click()}
              title="Прикрепить скриншот или фото (Ctrl+V)"
            >
              <ImageIcon size={12} />
              <span>Фото / Ctrl+V</span>
            </button>

            <span className="composer-hint-right">
              {enterToSend ? 'Enter — отправка' : 'Ctrl+Enter — отправка'}
            </span>
          </div>

          {(attachedFiles.length > 0 || images.length > 0) && (
            <div className="composer-attachments">
              {attachedFiles.map((relPath) => (
                <div key={relPath} className="file-context-chip" title={relPath}>
                  <FileCode size={11} />
                  <span>@{relPath.split('/').pop()}</span>
                  <button
                    type="button"
                    onClick={() => onRemoveAttachedFile(relPath)}
                    title="Убрать файл из контекста"
                  >
                    <X size={11} />
                  </button>
                </div>
              ))}
              {images.map((img) => (
                <div key={img.id} className="preview-chip">
                  <img src={`data:${img.mimeType};base64,${img.base64}`} alt="preview" />
                  <button
                    type="button"
                    onClick={() => setImages((prev) => prev.filter((x) => x.id !== img.id))}
                    title="Удалить изображение"
                  >
                    <X size={11} />
                  </button>
                </div>
              ))}
            </div>
          )}

          <div className="composer-input-row">
            <textarea
              ref={textareaRef}
              rows={1}
              className="composer-textarea"
              placeholder={
                agentMode
                  ? `Инструкция для Aether Agent (${activeLabel})...`
                  : `Написать в ${activeLabel} (или / для команд, Ctrl+V — фото)...`
              }
              value={text}
              onChange={(e) => setText(e.target.value)}
              onPaste={handlePaste}
              onKeyDown={(e) => {
                if (slashMatches.length > 0) {
                  if (e.key === 'ArrowDown') {
                    e.preventDefault();
                    setSlashIdx((i) => Math.min(slashMatches.length - 1, i + 1));
                    return;
                  }
                  if (e.key === 'ArrowUp') {
                    e.preventDefault();
                    setSlashIdx((i) => Math.max(0, i - 1));
                    return;
                  }
                  if (e.key === 'Tab' || (e.key === 'Enter' && !e.shiftKey)) {
                    e.preventDefault();
                    const chosen = slashMatches[slashIdx];
                    if (chosen) applySlashCommand(chosen);
                    return;
                  }
                  if (e.key === 'Escape') {
                    e.preventDefault();
                    setText('');
                    return;
                  }
                }

                if (enterToSend && e.key === 'Enter' && !e.shiftKey) {
                  e.preventDefault();
                  submit();
                } else if (!enterToSend && e.key === 'Enter' && (e.ctrlKey || e.metaKey)) {
                  e.preventDefault();
                  submit();
                }
              }}
            />

            {isStreaming ? (
              <button
                type="button"
                className="composer-deploy-btn stop"
                onClick={onAbort}
                title="Остановить выполнение"
              >
                <Square size={11} fill="currentColor" />
                <span>Стоп</span>
              </button>
            ) : (
              <button
                type="button"
                className="composer-deploy-btn"
                onClick={submit}
                disabled={!text.trim() && images.length === 0 && attachedFiles.length === 0}
              >
                <span>{agentMode ? 'Запустить' : 'Отправить'}</span>
                <Send size={12} />
              </button>
            )}
          </div>
        </div>
      </div>
    </div>
  );
};
