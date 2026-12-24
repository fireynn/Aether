import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Bot,
  FileCode,
  FolderOpen,
  Globe,
  Image as ImageIcon,
  Send,
  Square,
  X,
} from 'lucide-react';
import type {
  AIModelInfo,
  GatewayConfigPayload,
  ImageAttachment,
  ProviderId,
  SelectableProvider,
  WebAccountProfile,
} from '@aether/ai-core';
import { ModelPickerPopover } from './ModelPickerPopover.js';

interface SlashCommand {
  cmd: string;
  label: string;
  desc: string;
  mode: 'prefix' | 'action';
}

const SLASH_COMMANDS: SlashCommand[] = [
  { cmd: '/fix', label: '/fix', desc: 'Найти и исправить ошибку в коде', mode: 'prefix' },
  { cmd: '/explain', label: '/explain', desc: 'Подробно объяснить код или задачу', mode: 'prefix' },
  { cmd: '/review', label: '/review', desc: 'Сделать код-ревью и найти уязвимости', mode: 'prefix' },
  { cmd: '/agent', label: '/agent', desc: 'Переключить Agent Mode (файлы + терминал)', mode: 'action' },
  { cmd: '/clear', label: '/clear', desc: 'Создать новый чистый чат', mode: 'action' },
  { cmd: '/settings', label: '/settings', desc: 'Открыть настройки аккаунтов и API', mode: 'action' },
];

interface ComposerProps {
  isDesktop: boolean;
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  modelsByProvider: Record<string, AIModelInfo[]>;
  provider: SelectableProvider;
  model: string;
  loadingModels: boolean;
  isStreaming: boolean;
  agentMode: boolean;
  workspacePath: string;
  approvalPolicy: 'ask' | 'safe' | 'auto';
  attachedFiles: string[];
  onRemoveAttachedFile: (relPath: string) => void;
  onSelectProviderAndModel: (provider: SelectableProvider, model: string) => void;
  onRefreshProvider: (provider: ProviderId) => void;
  onOpenAccountWindow: (accountId: string) => void;
  onOpenAccountsSettings: () => void;
  onOpenFilesSidebar: () => void;
  onToggleAgentMode: () => void;
  onPickWorkspace: () => void;
  onApprovalPolicyChange: (p: 'ask' | 'safe' | 'auto') => void;
  onNewChat: () => void;
  onSend: (text: string, images: ImageAttachment[]) => void;
  onAbort: () => void;
}

const APPROVAL_LABELS: Record<'ask' | 'safe' | 'auto', string> = {
  ask: 'Подтверждать всё',
  safe: 'Авто-чтение',
  auto: 'Полный авто',
};

const APPROVAL_NEXT: Record<'ask' | 'safe' | 'auto', 'ask' | 'safe' | 'auto'> = {
  ask: 'safe',
  safe: 'auto',
  auto: 'ask',
};

export const Composer: React.FC<ComposerProps> = ({
  isDesktop,
  config,
  webAccounts,
  modelsByProvider,
  provider,
  model,
  loadingModels,
  isStreaming,
  agentMode,
  workspacePath,
  approvalPolicy,
  attachedFiles,
  onRemoveAttachedFile,
  onSelectProviderAndModel,
  onRefreshProvider,
  onOpenAccountWindow,
  onOpenAccountsSettings,
  onOpenFilesSidebar,
  onToggleAgentMode,
  onPickWorkspace,
  onApprovalPolicyChange,
  onNewChat,
  onSend,
  onAbort,
}) => {
  const [text, setText] = useState('');
  const [images, setImages] = useState<ImageAttachment[]>([]);
  const [slashIdx, setSlashIdx] = useState(0);
  const fileInputRef = useRef<HTMLInputElement>(null);
  const textareaRef = useRef<HTMLTextAreaElement>(null);

  const isAccountMode = provider.startsWith('account:');
  const activeAccountId = isAccountMode ? provider.slice('account:'.length) : null;
  const activeAccount = activeAccountId ? webAccounts.find((a) => a.id === activeAccountId) ?? null : null;

  useEffect(() => {
    const el = textareaRef.current;
    if (!el) return;
    el.style.height = 'auto';
    el.style.height = `${Math.min(el.scrollHeight, 220)}px`;
  }, [text]);

  const slashMatches = useMemo(() => {
    if (!text.startsWith('/') || text.includes('\n')) return [];
    const firstToken = text.split(' ')[0].toLowerCase();
    if (text.includes(' ')) return [];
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
      if (isDesktop && !isAccountMode) onToggleAgentMode();
      setText('');
      return;
    }
    if (cmd.cmd === '/clear') {
      onNewChat();
      setText('');
      return;
    }
    if (cmd.cmd === '/settings') {
      onOpenAccountsSettings();
      setText('');
      return;
    }
    const templates: Record<string, string> = {
      '/fix': 'Найди и исправь ошибку в этом коде: ',
      '/explain': 'Подробно и простыми словами объясни, как это работает: ',
      '/review': 'Проведи код-ревью, найди потенциальные баги и предложи улучшения: ',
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
    if (trimmed === '/agent' && isDesktop && !isAccountMode) {
      onToggleAgentMode();
      setText('');
      return;
    }
    if (trimmed === '/settings') {
      onOpenAccountsSettings();
      setText('');
      return;
    }

    onSend(trimmed, images);
    setText('');
    setImages([]);
  };

  const workspaceShort = workspacePath ? workspacePath.split(/[\\/]/).filter(Boolean).pop() : '';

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
          {(attachedFiles.length > 0 || images.length > 0) && (
            <div className="composer-attachments">
              {attachedFiles.map((relPath) => (
                <div key={relPath} className="file-context-chip" title={relPath}>
                  <FileCode size={12} color="var(--cyan)" />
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

          <textarea
            ref={textareaRef}
            rows={1}
            className="composer-textarea"
            placeholder={
              isAccountMode && activeAccount
                ? `Написать в ${activeAccount.label}... (Ctrl+V — скриншот, / — команды)`
                : 'Спросите что угодно, введите / для команд или вставьте скриншот (Ctrl+V)...'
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

              if (e.key === 'Enter' && !e.shiftKey) {
                e.preventDefault();
                submit();
              }
            }}
          />

          <div className="composer-footer">
            <div className="composer-controls-left">
              <ModelPickerPopover
                isDesktop={isDesktop}
                config={config}
                webAccounts={webAccounts}
                modelsByProvider={modelsByProvider}
                provider={provider}
                model={model}
                loadingModels={loadingModels}
                onSelect={onSelectProviderAndModel}
                onRefreshProvider={onRefreshProvider}
                onOpenAccountsSettings={onOpenAccountsSettings}
              />

              {isAccountMode && activeAccount && (
                <button
                  type="button"
                  className="composer-chip-btn"
                  onClick={() => onOpenAccountWindow(activeAccount.id)}
                  title="Открыть окно браузера аккаунта для входа или проверки"
                >
                  <Globe size={12} />
                  <span>{activeAccount.signedIn ? 'Окно аккаунта' : 'Войти'}</span>
                </button>
              )}

              {isDesktop && !isAccountMode && (
                <>
                  <button
                    type="button"
                    className={`composer-chip-btn ${agentMode ? 'active' : ''}`}
                    onClick={onToggleAgentMode}
                    title="Agent Mode: чтение/правка файлов, терминал и MCP-серверы"
                  >
                    <Bot size={12} />
                    <span>Agent</span>
                  </button>

                  {agentMode && (
                    <>
                      <button
                        type="button"
                        className="composer-chip-btn"
                        onClick={onPickWorkspace}
                        title={workspacePath || 'Выбрать рабочую папку проекта'}
                      >
                        <FolderOpen size={12} />
                        <span>{workspaceShort || 'Папка'}</span>
                      </button>

                      <button
                        type="button"
                        className="composer-chip-btn"
                        onClick={() => onApprovalPolicyChange(APPROVAL_NEXT[approvalPolicy])}
                        title="Нажмите, чтобы переключить политику подтверждения инструментов агента"
                      >
                        <span>{APPROVAL_LABELS[approvalPolicy]}</span>
                      </button>
                    </>
                  )}
                </>
              )}
            </div>

            <div className="composer-controls-right">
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

              {isDesktop && workspacePath && (
                <button
                  type="button"
                  className="btn-icon"
                  style={{ width: 30, height: 30 }}
                  title="Прикрепить @файл из проекта"
                  onClick={onOpenFilesSidebar}
                >
                  <FileCode size={14} />
                </button>
              )}

              <button
                type="button"
                className="btn-icon"
                style={{ width: 30, height: 30 }}
                title="Прикрепить изображение (или Ctrl+V)"
                onClick={() => fileInputRef.current?.click()}
              >
                <ImageIcon size={14} />
              </button>

              {isStreaming ? (
                <button
                  type="button"
                  className="composer-send-btn stop"
                  title="Остановить генерацию"
                  onClick={onAbort}
                >
                  <Square size={12} fill="currentColor" />
                </button>
              ) : (
                <button
                  type="button"
                  className="composer-send-btn"
                  title="Отправить (Enter)"
                  onClick={submit}
                  disabled={!text.trim() && images.length === 0 && attachedFiles.length === 0}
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
