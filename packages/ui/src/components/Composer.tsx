import React, { useRef, useState } from 'react';
import {
  Bot,
  FolderOpen,
  Globe,
  Image as ImageIcon,
  RefreshCw,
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

interface ComposerProps {
  isDesktop: boolean;
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  provider: SelectableProvider;
  model: string;
  models: AIModelInfo[];
  loadingModels: boolean;
  isStreaming: boolean;
  agentMode: boolean;
  workspacePath: string;
  approvalPolicy: 'ask' | 'safe' | 'auto';
  onProviderChange: (p: SelectableProvider) => void;
  onModelChange: (m: string) => void;
  onRefreshModels: () => void;
  onOpenAccountWindow: (accountId: string) => void;
  onOpenAccountsSettings: () => void;
  onToggleAgentMode: () => void;
  onPickWorkspace: () => void;
  onApprovalPolicyChange: (p: 'ask' | 'safe' | 'auto') => void;
  onSend: (text: string, images: ImageAttachment[]) => void;
  onAbort: () => void;
}

export const Composer: React.FC<ComposerProps> = ({
  isDesktop,
  config,
  webAccounts,
  provider,
  model,
  models,
  loadingModels,
  isStreaming,
  agentMode,
  workspacePath,
  approvalPolicy,
  onProviderChange,
  onModelChange,
  onRefreshModels,
  onOpenAccountWindow,
  onOpenAccountsSettings,
  onToggleAgentMode,
  onPickWorkspace,
  onApprovalPolicyChange,
  onSend,
  onAbort,
}) => {
  const [text, setText] = useState('');
  const [images, setImages] = useState<ImageAttachment[]>([]);
  const [manualModel, setManualModel] = useState('');
  const fileInputRef = useRef<HTMLInputElement>(null);

  const isAccountMode = provider.startsWith('account:');
  const activeAccountId = isAccountMode ? provider.slice('account:'.length) : null;
  const activeAccount = activeAccountId ? webAccounts.find((a) => a.id === activeAccountId) ?? null : null;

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

  const submit = () => {
    if (isStreaming) return;
    const trimmed = text.trim();
    if (!trimmed && images.length === 0) return;
    if (!isAccountMode && manualModel.trim()) {
      onModelChange(manualModel.trim());
    }
    onSend(trimmed, images);
    setText('');
    setImages([]);
  };

  const providerOrder: ProviderId[] = config?.providerOrder ?? [
    'openrouter',
    'groq',
    'mistral',
    'cloudcompute',
    'github',
    'gemini',
    'cerebras',
    'sambanova',
    'huggingface',
    'nvidia',
    'custom',
  ];

  return (
    <div className="composer-dock">
      <div className="composer-box">
        <div className="composer-toolbar">
          <select
            className="composer-select"
            value={provider}
            onChange={(e) => {
              const val = e.target.value;
              if (val === '__add_account__') {
                onOpenAccountsSettings();
                return;
              }
              setManualModel('');
              onProviderChange(val as SelectableProvider);
            }}
            title="Выберите аккаунт (подписку) или API-провайдера прямо в чате"
          >
            <option value="auto">⚡ Авто (лучший доступный API)</option>

            {isDesktop && (
              <optgroup label="Аккаунты (подписки)">
                {webAccounts.map((acc) => (
                  <option key={acc.id} value={`account:${acc.id}`}>
                    {acc.signedIn ? '✦ ' : '○ '}
                    {acc.label}
                    {acc.signedIn ? '' : ' (нужен вход)'}
                  </option>
                ))}
                <option value="__add_account__">+ Добавить ChatGPT / Gemini аккаунт...</option>
              </optgroup>
            )}

            <optgroup label="API-провайдеры">
              {providerOrder.map((pid) => {
                const info = config?.providers?.[pid];
                const mark = info?.configured ? '● ' : '○ ';
                const keysTag = info && info.keyCount > 1 ? ` (${info.keyCount})` : '';
                return (
                  <option key={pid} value={pid}>
                    {mark}
                    {info?.name ?? pid}
                    {keysTag}
                  </option>
                );
              })}
            </optgroup>
          </select>

          {isAccountMode && activeAccount ? (
            <button
              type="button"
              className="btn-ghost"
              onClick={() => onOpenAccountWindow(activeAccount.id)}
              title="Открыть окно аккаунта для входа или просмотра"
            >
              <Globe size={13} />
              {activeAccount.signedIn ? 'Открыть окно аккаунта' : 'Войти в аккаунт'}
            </button>
          ) : provider !== 'auto' ? (
            <>
              <select
                className="composer-select"
                style={{ maxWidth: 310 }}
                value={model}
                onChange={(e) => {
                  setManualModel('');
                  onModelChange(e.target.value);
                }}
                title="Выберите модель"
              >
                {models.map((m) => (
                  <option key={m.id} value={m.id}>
                    {m.supportsVision ? '👁️ ' : '📝 '}
                    {m.name} [{m.id}]
                  </option>
                ))}
              </select>

              <button
                type="button"
                className="btn-icon"
                title="Обновить список моделей"
                disabled={loadingModels}
                onClick={onRefreshModels}
              >
                <RefreshCw size={13} />
              </button>

              <input
                type="text"
                placeholder="ID модели вручную..."
                value={manualModel}
                onChange={(e) => setManualModel(e.target.value)}
                style={{ padding: '4px 8px', fontSize: 11.5, width: 145 }}
              />
            </>
          ) : null}

          {isDesktop && !isAccountMode && (
            <>
              <button
                type="button"
                className={`btn-ghost ${agentMode ? 'pill-badge accent' : ''}`}
                onClick={onToggleAgentMode}
                title="Agent Mode: файлы, терминал и MCP-серверы"
              >
                <Bot size={13} />
                Agent {agentMode ? 'ON' : 'OFF'}
              </button>

              {agentMode && (
                <>
                  <button
                    type="button"
                    className="btn-ghost"
                    onClick={onPickWorkspace}
                    title={workspacePath || 'Выбрать папку проекта'}
                  >
                    <FolderOpen size={13} />
                    {workspacePath ? workspacePath.split(/[\\/]/).pop() : 'Папка...'}
                  </button>
                  <select
                    className="composer-select"
                    style={{ maxWidth: 115 }}
                    value={approvalPolicy}
                    onChange={(e) => onApprovalPolicyChange(e.target.value as 'ask' | 'safe' | 'auto')}
                    title="Политика подтверждения действий агента"
                  >
                    <option value="ask">Спрашивать</option>
                    <option value="safe">Авто-чтение</option>
                    <option value="auto">Полный авто</option>
                  </select>
                </>
              )}
            </>
          )}
        </div>

        {images.length > 0 && (
          <div className="composer-previews">
            {images.map((img) => (
              <div key={img.id} className="preview-chip">
                <img src={`data:${img.mimeType};base64,${img.base64}`} alt="preview" />
                <button
                  type="button"
                  onClick={() => setImages((prev) => prev.filter((x) => x.id !== img.id))}
                >
                  <X size={12} />
                </button>
              </div>
            ))}
          </div>
        )}

        <textarea
          className="composer-textarea"
          placeholder={
            isAccountMode && activeAccount
              ? `Написать в ${activeAccount.label} (Ctrl+V для скриншота)...`
              : 'Спросите что угодно, вставьте скриншот через Ctrl+V или смените модель выше...'
          }
          value={text}
          onChange={(e) => setText(e.target.value)}
          onPaste={handlePaste}
          onKeyDown={(e) => {
            if (e.key === 'Enter' && !e.shiftKey) {
              e.preventDefault();
              submit();
            }
          }}
        />

        <div className="composer-footer">
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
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
            <button type="button" className="btn-ghost" onClick={() => fileInputRef.current?.click()}>
              <ImageIcon size={13} />
              Фото / Ctrl+V
            </button>
            <span style={{ fontSize: 11, color: 'var(--text-muted)' }}>Enter — отправить • Shift+Enter — перенос</span>
          </div>

          {isStreaming ? (
            <button type="button" className="btn-ghost" style={{ borderColor: 'var(--red)', color: 'var(--red)' }} onClick={onAbort}>
              <Square size={12} />
              Стоп
            </button>
          ) : (
            <button type="button" className="btn-primary" onClick={submit} disabled={!text.trim() && images.length === 0}>
              <Send size={13} />
              Отправить
            </button>
          )}
        </div>
      </div>
    </div>
  );
};
