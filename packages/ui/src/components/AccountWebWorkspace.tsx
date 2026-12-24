import React, { useEffect, useRef, useState } from 'react';
import {
  ArrowLeft,
  ArrowRight,
  Download,
  RotateCw,
  Send,
  Smartphone,
  Trash2,
  Upload,
} from 'lucide-react';
import type { WebAccountProfile } from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';

interface WebviewHandle extends HTMLElement {
  loadURL?: (url: string) => void;
  goBack?: () => void;
  goForward?: () => void;
  reload?: () => void;
  executeJavaScript?: (code: string) => Promise<unknown>;
}

interface AccountWebWorkspaceProps {
  bridge: AetherBridge;
  account: WebAccountProfile;
  phoneConnected: boolean;
  onUpdateAccount: (profile: WebAccountProfile) => void;
  onDeleteAccount: (id: string) => void;
  onGetActiveChatTranscript: () => string;
  onImportAnswerToChat: (sourceLabel: string, text: string) => void;
}

export const AccountWebWorkspace: React.FC<AccountWebWorkspaceProps> = ({
  bridge,
  account,
  phoneConnected,
  onUpdateAccount,
  onDeleteAccount,
  onGetActiveChatTranscript,
  onImportAnswerToChat,
}) => {
  const webviewRef = useRef<WebviewHandle | null>(null);
  const [domPrompt, setDomPrompt] = useState('');
  const [statusNote, setStatusNote] = useState('');

  useEffect(() => {
    if (!bridge.isDesktop) return;
    void bridge.configureAccountProxy(account.partition, account.usePhoneProxy);
  }, [bridge, account.partition, account.usePhoneProxy]);

  const sendViaDomBridge = async (textToSend: string) => {
    const clean = textToSend.trim();
    if (!clean) return;
    if (!bridge.isDesktop || !webviewRef.current?.executeJavaScript) {
      setStatusNote('DOM-мост работает в десктоп-версии Aether (Electron).');
      return;
    }
    try {
      const script = await bridge.getDomBridgeScript(account.service, clean);
      const res = (await webviewRef.current.executeJavaScript(script)) as { ok?: boolean; message?: string } | undefined;
      if (res?.ok) {
        setStatusNote('Отправлено через DOM-мост');
        setDomPrompt('');
      } else {
        await navigator.clipboard?.writeText(clean).catch(() => {});
        setStatusNote(
          (res?.message || 'Сайт изменил вёрстку') + ' — текст скопирован в буфер (нажмите Ctrl+V в поле сайта).'
        );
      }
    } catch {
      await navigator.clipboard?.writeText(clean).catch(() => {});
      setStatusNote('Не удалось вставить напрямую — текст скопирован в буфер обмена (Ctrl+V).');
    }
  };

  const handleHandoffToWeb = () => {
    const transcript = onGetActiveChatTranscript();
    if (!transcript) {
      setStatusNote('В активном API-чате пока нет сообщений для передачи.');
      return;
    }
    const prompt = `Продолжи наш диалог на основе контекста ниже:\n\n${transcript}\n\nПодтверди, что контекст понятен, и жди следующий вопрос (или продолжи решение).`;
    if (account.domBridgeEnabled) {
      void sendViaDomBridge(prompt);
    } else {
      navigator.clipboard?.writeText(prompt).catch(() => {});
      setStatusNote('Контекст API-чата скопирован — нажмите Ctrl+V в окне чата.');
    }
  };

  const handleCaptureToChat = async () => {
    if (!bridge.isDesktop || !webviewRef.current?.executeJavaScript) {
      setStatusNote('Захват ответа доступен в десктоп-версии Aether.');
      return;
    }
    try {
      const script = await bridge.getDomCaptureScript(account.service);
      const text = (await webviewRef.current.executeJavaScript(script)) as string | undefined;
      if (text && text.trim()) {
        onImportAnswerToChat(account.label, text.trim());
        setStatusNote(`Последний ответ (${text.trim().length} симв.) сохранён в активный API-чат!`);
      } else {
        setStatusNote('Не удалось автоматически прочитать ответ — скопируйте его вручную.');
      }
    } catch {
      setStatusNote('Ошибка захвата DOM — скопируйте текст вручную.');
    }
  };

  if (!bridge.isDesktop) {
    return (
      <div className="empty-state">
        <h1>{account.label}</h1>
        <p>
          Веб-подписки ({account.url}) встраиваются в <strong>десктоп-приложении Aether (.exe)</strong> с изолированными профилями и авто-прокси через телефон, а также доступны во вкладке <strong>«Веб-чаты»</strong> на самом iPhone.
        </p>
        <p>
          В обычном браузере ПК вы можете открыть сайт напрямую через встроенный прокси телефона <code>172.20.10.1:8081</code>:
        </p>
        <a
          href={account.url}
          target="_blank"
          rel="noopener noreferrer"
          className="btn-primary"
          style={{ textDecoration: 'none' }}
        >
          Открыть {account.label} в новой вкладке ↗
        </a>
      </div>
    );
  }

  return (
    <div className="web-workspace">
      <div className="web-toolbar">
        <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
          <button type="button" className="btn-icon" onClick={() => webviewRef.current?.goBack?.()}>
            <ArrowLeft size={14} />
          </button>
          <button type="button" className="btn-icon" onClick={() => webviewRef.current?.goForward?.()}>
            <ArrowRight size={14} />
          </button>
          <button type="button" className="btn-icon" onClick={() => webviewRef.current?.reload?.()}>
            <RotateCw size={14} />
          </button>
          <span style={{ fontWeight: 600, marginLeft: 4 }}>{account.label}</span>
          <span className="pill-badge" style={{ fontSize: 10.5 }}>
            {account.partition}
          </span>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
          <button
            type="button"
            className={`btn-ghost ${account.usePhoneProxy ? 'pill-badge green' : ''}`}
            onClick={() => onUpdateAccount({ ...account, usePhoneProxy: !account.usePhoneProxy })}
            title="Маршрутизировать именно эту вкладку через прокси телефона :8081"
          >
            <Smartphone size={12} />
            Прокси iPhone: {account.usePhoneProxy ? (phoneConnected ? 'ВКЛ' : 'ждёт') : 'ВЫКЛ'}
          </button>

          <button
            type="button"
            className={`btn-ghost ${account.domBridgeEnabled ? 'pill-badge accent' : ''}`}
            onClick={() => onUpdateAccount({ ...account, domBridgeEnabled: !account.domBridgeEnabled })}
            title="Экспериментальная общая строка ввода с фоллбэком на буфер обмена"
          >
            🧪 DOM-мост: {account.domBridgeEnabled ? 'ВКЛ' : 'ВЫКЛ'}
          </button>

          <button type="button" className="btn-ghost" onClick={handleHandoffToWeb} title="Передать контекст активного API-чата сюда">
            <Upload size={12} />
            Контекст сюда
          </button>

          <button type="button" className="btn-ghost" onClick={handleCaptureToChat} title="Импортировать последний ответ отсюда в API-чат">
            <Download size={12} />
            Ответ в чат
          </button>

          <button
            type="button"
            className="btn-icon"
            title="Удалить профиль аккаунта"
            onClick={() => onDeleteAccount(account.id)}
          >
            <Trash2 size={14} />
          </button>
        </div>
      </div>

      {statusNote && (
        <div style={{ padding: '6px 14px', fontSize: 12, color: 'var(--cyan)', background: 'rgba(56,189,248,0.08)', borderBottom: '1px solid var(--border)' }}>
          {statusNote}
        </div>
      )}

      <div className="webview-host">
        <webview
          key={`${account.id}_${account.partition}`}
          ref={(el) => {
            webviewRef.current = el as WebviewHandle | null;
          }}
          src={account.url}
          partition={account.partition}
          allowpopups={true}
        />
      </div>

      {account.domBridgeEnabled && (
        <div className="dom-bridge-bar">
          <input
            type="text"
            style={{ flex: 1, padding: '8px 11px' }}
            placeholder={`🧪 DOM-мост → отправить промпт в ${account.label} (при смене вёрстки сработает фоллбэк в Ctrl+V)...`}
            value={domPrompt}
            onChange={(e) => setDomPrompt(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                void sendViaDomBridge(domPrompt);
              }
            }}
          />
          <button type="button" className="btn-primary" onClick={() => void sendViaDomBridge(domPrompt)}>
            <Send size={13} />
            Отправить
          </button>
        </div>
      )}
    </div>
  );
};
