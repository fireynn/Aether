import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  FileCode,
  Image as ImageIcon,
  Layers,
  Mic,
  MicOff,
  Plus,
  Send,
  Square,
  X,
  Zap,
} from 'lucide-react';
import type { ImageAttachment, PluginDefinition, PromptTemplateItem, SkillDefinition } from '@aether/ai-core';

interface SlashEntry {
  cmd: string;
  label: string;
  desc: string;
  insertText?: string;
  action?: 'agent' | 'clear' | 'settings' | 'models' | 'arena' | 'plugins';
}

interface SpeechRecognitionLike {
  lang: string;
  interimResults: boolean;
  continuous: boolean;
  onresult: ((ev: { results: ArrayLike<{ 0?: { transcript?: string }; isFinal?: boolean }> }) => void) | null;
  onerror: (() => void) | null;
  onend: (() => void) | null;
  start(): void;
  stop(): void;
}

interface ComposerProps {
  isDesktop: boolean;
  isStreaming: boolean;
  agentMode: boolean;
  approvalPolicy: 'ask' | 'safe' | 'auto';
  onChangeApprovalPolicy: (next: 'ask' | 'safe' | 'auto') => void;
  modelPickerSlot: React.ReactNode;
  enterToSend: boolean;
  workspacePath: string;
  activeLabel: string;
  attachedFiles: string[];
  droppedImages: ImageAttachment[];
  promptTemplates: PromptTemplateItem[];
  skills: SkillDefinition[];
  plugins: PluginDefinition[];
  externalInsertText?: string;
  onConsumeExternalInsert?: () => void;
  onConsumeDroppedImages: () => void;
  onRemoveAttachedFile: (relPath: string) => void;
  onOpenFilesSidebar: () => void;
  onOpenPlugins: () => void;
  onOpenSettings: () => void;
  onOpenCatalog: () => void;
  onOpenArena: () => void;
  onToggleAgentMode: () => void;
  onNewChat: () => void;
  onSend: (text: string, images: ImageAttachment[]) => void;
  onAbort: () => void;
}

export const Composer: React.FC<ComposerProps> = ({
  isDesktop,
  isStreaming,
  agentMode,
  approvalPolicy,
  onChangeApprovalPolicy,
  modelPickerSlot,
  enterToSend,
  workspacePath,
  activeLabel,
  attachedFiles,
  droppedImages,
  promptTemplates,
  skills,
  plugins,
  externalInsertText,
  onConsumeExternalInsert,
  onConsumeDroppedImages,
  onRemoveAttachedFile,
  onOpenFilesSidebar,
  onOpenPlugins,
  onOpenSettings,
  onOpenCatalog,
  onOpenArena,
  onToggleAgentMode,
  onNewChat,
  onSend,
  onAbort,
}) => {
  const [text, setText] = useState('');
  const [images, setImages] = useState<ImageAttachment[]>([]);
  const [slashIdx, setSlashIdx] = useState(0);
  const [listening, setListening] = useState(false);
  const [plusMenuOpen, setPlusMenuOpen] = useState(false);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const textareaRef = useRef<HTMLTextAreaElement>(null);
  const plusRef = useRef<HTMLDivElement>(null);
  const recognitionRef = useRef<SpeechRecognitionLike | null>(null);

  useEffect(() => {
    if (!plusMenuOpen) return;
    const onDoc = (e: MouseEvent) => {
      if (plusRef.current && !plusRef.current.contains(e.target as Node)) {
        setPlusMenuOpen(false);
      }
    };
    document.addEventListener('mousedown', onDoc);
    return () => document.removeEventListener('mousedown', onDoc);
  }, [plusMenuOpen]);

  useEffect(() => {
    if (droppedImages.length > 0) {
      setImages((prev) => [...prev, ...droppedImages]);
      onConsumeDroppedImages();
    }
  }, [droppedImages, onConsumeDroppedImages]);

  useEffect(() => {
    if (externalInsertText) {
      setText((prev) => (prev.trim() ? `${externalInsertText} ${prev}` : `${externalInsertText} `));
      onConsumeExternalInsert?.();
      textareaRef.current?.focus();
    }
  }, [externalInsertText, onConsumeExternalInsert]);

  useEffect(() => {
    const el = textareaRef.current;
    if (!el) return;
    el.style.height = 'auto';
    el.style.height = `${Math.min(el.scrollHeight, 220)}px`;
  }, [text]);

  useEffect(() => {
    return () => {
      try {
        recognitionRef.current?.stop();
      } catch {
        // ignore
      }
    };
  }, []);

  const allSlashCommands = useMemo<SlashEntry[]>(() => {
    const fromSkills: SlashEntry[] = (skills || []).map((s) => ({
      cmd: `/${s.slug.toLowerCase()}`,
      label: `/${s.slug}`,
      desc: `Скилл: ${s.name}`,
      insertText: `/${s.slug} `,
    }));
    const fromPluginSkills: SlashEntry[] = (plugins || [])
      .filter((p) => p.enabled)
      .flatMap((p) =>
        (p.skills || []).map((s) => ({
          cmd: `/${s.slug.toLowerCase()}`,
          label: `/${s.slug}`,
          desc: `${p.name}: ${s.name}`,
          insertText: `/${s.slug} `,
        }))
      );
    const fromTemplates: SlashEntry[] = promptTemplates.map((t) => ({
      cmd: t.command.startsWith('/') ? t.command.toLowerCase() : `/${t.command.toLowerCase()}`,
      label: t.command.startsWith('/') ? t.command : `/${t.command}`,
      desc: t.title,
      insertText: t.content,
    }));

    const builtins: SlashEntry[] = [
      { cmd: '/models', label: '/models', desc: 'Все модели', action: 'models' },
      { cmd: '/plugins', label: '/plugins', desc: 'Плагины и Скиллы', action: 'plugins' },
      { cmd: '/skills', label: '/skills', desc: 'Плагины и Скиллы', action: 'plugins' },
      { cmd: '/arena', label: '/arena', desc: 'Сравнить модели (Арена)', action: 'arena' },
      { cmd: '/agent', label: '/agent', desc: 'Переключить режим Агента', action: 'agent' },
      { cmd: '/clear', label: '/clear', desc: 'Новый чат', action: 'clear' },
      { cmd: '/settings', label: '/settings', desc: 'Настройки', action: 'settings' },
    ];
    return [...fromSkills, ...fromPluginSkills, ...fromTemplates, ...builtins];
  }, [promptTemplates, skills, plugins]);

  const slashMatches = useMemo(() => {
    if (!text.startsWith('/') || text.includes('\n') || text.includes(' ')) return [];
    const firstToken = text.toLowerCase();
    return allSlashCommands.filter((c) => c.cmd.startsWith(firstToken));
  }, [text, allSlashCommands]);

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

  const toggleVoiceInput = () => {
    if (listening) {
      recognitionRef.current?.stop();
      setListening(false);
      return;
    }
    const w = window as unknown as {
      SpeechRecognition?: new () => SpeechRecognitionLike;
      webkitSpeechRecognition?: new () => SpeechRecognitionLike;
    };
    const Ctor = w.SpeechRecognition || w.webkitSpeechRecognition;
    if (!Ctor) return;

    const rec = new Ctor();
    rec.lang = 'ru-RU';
    rec.interimResults = false;
    rec.continuous = false;
    rec.onresult = (ev) => {
      const chunks: string[] = [];
      for (let i = 0; i < ev.results.length; i++) {
        const piece = ev.results[i]?.[0]?.transcript;
        if (piece) chunks.push(piece);
      }
      const spoken = chunks.join(' ').trim();
      if (spoken) {
        setText((prev) => (prev.trim() ? `${prev.trim()} ${spoken}` : spoken));
      }
    };
    rec.onerror = () => setListening(false);
    rec.onend = () => setListening(false);
    recognitionRef.current = rec;
    setListening(true);
    try {
      rec.start();
    } catch {
      setListening(false);
    }
  };

  const applySlashCommand = (entry: SlashEntry) => {
    if (entry.action === 'agent') {
      if (isDesktop) onToggleAgentMode();
      setText('');
      return;
    }
    if (entry.action === 'clear') {
      onNewChat();
      setText('');
      return;
    }
    if (entry.action === 'settings') {
      onOpenSettings();
      setText('');
      return;
    }
    if (entry.action === 'models') {
      onOpenCatalog();
      setText('');
      return;
    }
    if (entry.action === 'arena') {
      onOpenArena();
      setText('');
      return;
    }
    if (entry.action === 'plugins') {
      onOpenPlugins();
      setText('');
      return;
    }
    setText(entry.insertText || `${entry.label} `);
    textareaRef.current?.focus();
  };

  const submit = () => {
    if (isStreaming) return;
    const trimmed = text.trim();
    if (!trimmed && images.length === 0 && attachedFiles.length === 0) return;

    const exactAction = allSlashCommands.find((c) => c.action && c.cmd === trimmed.toLowerCase());
    if (exactAction) {
      applySlashCommand(exactAction);
      return;
    }

    onSend(trimmed, images);
    setText('');
    setImages([]);
  };

  const isTurbo = approvalPolicy === 'auto';

  return (
    <div className="composer-dock">
      <div className="composer-shell">
        {slashMatches.length > 0 && (
          <div className="slash-popover">
            {slashMatches.slice(0, 10).map((item, idx) => (
              <button
                key={`${item.cmd}_${idx}`}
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

          {(attachedFiles.length > 0 || images.length > 0) && (
            <div className="composer-attachments">
              {attachedFiles.map((relPath) => (
                <div key={relPath} className="file-context-chip" title={relPath}>
                  <FileCode size={11} />
                  <span>@{relPath.split('/').pop()}</span>
                  <button
                    type="button"
                    onClick={() => onRemoveAttachedFile(relPath)}
                    title="Убрать файл"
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
                    title="Удалить"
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
                  ? `Написать в ${activeLabel}...`
                  : `Спросите что угодно у ${activeLabel}...`
              }
              value={text}
              onChange={(e) => setText(e.target.value)}
              onPaste={handlePaste}
              onKeyDown={(e) => {
                if (slashMatches.length > 0) {
                  if (e.key === 'ArrowDown') {
                    e.preventDefault();
                    setSlashIdx((i) => Math.min(Math.min(slashMatches.length, 10) - 1, i + 1));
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
          </div>

          <div className="composer-bottom-bar">
            {/* LEFT: + (files/images) & right next to it: Unified Accordion Model List */}
            <div className="composer-bottom-left">
              <div className="plus-menu-wrap" ref={plusRef}>
                <button
                  type="button"
                  className="composer-icon-btn plus-btn"
                  onClick={() => setPlusMenuOpen((v) => !v)}
                  title="Добавить картинку, файл или скилл"
                >
                  <Plus size={16} />
                </button>
                {plusMenuOpen && (
                  <div className="plus-popover">
                    <button
                      type="button"
                      className="plus-popover-item"
                      onClick={() => {
                        setPlusMenuOpen(false);
                        fileInputRef.current?.click();
                      }}
                    >
                      <ImageIcon size={13} />
                      <span>Добавить картинку</span>
                    </button>
                    {isDesktop && (
                      <button
                        type="button"
                        className="plus-popover-item"
                        onClick={() => {
                          setPlusMenuOpen(false);
                          onOpenFilesSidebar();
                        }}
                      >
                        <FileCode size={13} />
                        <span>{workspacePath ? 'Прикрепить файл проекта' : 'Открыть папку проекта'}</span>
                      </button>
                    )}
                    <button
                      type="button"
                      className="plus-popover-item"
                      onClick={() => {
                        setPlusMenuOpen(false);
                        onOpenPlugins();
                      }}
                    >
                      <Layers size={13} />
                      <span>Плагины и Скиллы</span>
                    </button>
                  </div>
                )}
              </div>

              {modelPickerSlot}
            </div>

            {/* RIGHT: Turbo / Approve selector + Microphone + Send */}
            <div className="composer-bottom-right">
              {isDesktop && (
                <div className="mode-segment compact" role="group" title="Турбо: агент делает всё автоматически. Принимать: спрашивает разрешение перед каждым действием.">
                  <button
                    type="button"
                    className={isTurbo ? 'active' : ''}
                    onClick={() => onChangeApprovalPolicy('auto')}
                  >
                    <Zap size={11} /> Турбо
                  </button>
                  <button
                    type="button"
                    className={!isTurbo ? 'active' : ''}
                    onClick={() => onChangeApprovalPolicy('ask')}
                  >
                    Принимать
                  </button>
                </div>
              )}

              <button
                type="button"
                className={`composer-icon-btn ${listening ? 'recording' : ''}`}
                onClick={toggleVoiceInput}
                title="Голосовой ввод"
              >
                {listening ? <MicOff size={15} /> : <Mic size={15} />}
              </button>

              {isStreaming ? (
                <button
                  type="button"
                  className="composer-send-circle stop"
                  onClick={onAbort}
                  title="Остановить"
                >
                  <Square size={12} fill="currentColor" />
                </button>
              ) : (
                <button
                  type="button"
                  className="composer-send-circle"
                  onClick={submit}
                  disabled={!text.trim() && images.length === 0 && attachedFiles.length === 0}
                  title={enterToSend ? 'Отправить (Enter)' : 'Отправить (Ctrl+Enter)'}
                >
                  <Send size={13} />
                </button>
              )}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
