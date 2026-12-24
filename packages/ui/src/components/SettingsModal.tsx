import React, { useEffect, useState } from 'react';
import { Globe, Plus, RefreshCw, Trash2, X } from 'lucide-react';
import type { GatewayConfigPayload, ProviderId, WebAccountProfile } from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';
import type { McpServerStatus, PhoneGatewayStatus } from '../desktopTypes.js';

interface SettingsModalProps {
  open: boolean;
  initialTab: 'accounts' | 'keys' | 'mcp' | 'phone';
  bridge: AetherBridge;
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  phoneStatus: PhoneGatewayStatus;
  onClose: () => void;
  onConfigUpdated: (cfg: GatewayConfigPayload) => void;
  onAccountsUpdated: (list: WebAccountProfile[]) => void;
  onPhoneStatusUpdated: (st: PhoneGatewayStatus) => void;
}

const ACCOUNT_TEMPLATES: Array<{ service: WebAccountProfile['service']; name: string; url: string }> = [
  { service: 'chatgpt', name: 'ChatGPT', url: 'https://chatgpt.com' },
  { service: 'gemini', name: 'Gemini', url: 'https://gemini.google.com' },
  { service: 'claude', name: 'Claude', url: 'https://claude.ai' },
  { service: 'deepseek', name: 'DeepSeek', url: 'https://chat.deepseek.com' },
  { service: 'mistral', name: 'Le Chat', url: 'https://chat.mistral.ai' },
  { service: 'perplexity', name: 'Perplexity', url: 'https://www.perplexity.ai' },
];

export const SettingsModal: React.FC<SettingsModalProps> = ({
  open,
  initialTab,
  bridge,
  config,
  webAccounts,
  phoneStatus,
  onClose,
  onConfigUpdated,
  onAccountsUpdated,
  onPhoneStatusUpdated,
}) => {
  const [tab, setTab] = useState<'accounts' | 'keys' | 'mcp' | 'phone'>(initialTab);
  const [keyDrafts, setKeyDrafts] = useState<Record<string, string>>({});
  const [customBaseURL, setCustomBaseURL] = useState('');
  const [customDefaultModel, setCustomDefaultModel] = useState('');
  const [pinInput, setPinInput] = useState('');

  const [phoneHost, setPhoneHost] = useState(phoneStatus.host || '172.20.10.1');
  const [phoneApiPort, setPhoneApiPort] = useState(String(phoneStatus.apiPort || 8080));
  const [phoneProxyPort, setPhoneProxyPort] = useState(String(phoneStatus.proxyPort || 8081));
  const [phonePin, setPhonePin] = useState(phoneStatus.pin || '');

  const [mcpJson, setMcpJson] = useState('{\n  "mcpServers": {}\n}');
  const [mcpServers, setMcpServers] = useState<McpServerStatus[]>([]);

  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');

  useEffect(() => {
    setTab(bridge.isDesktop ? initialTab : 'keys');
  }, [initialTab, open, bridge.isDesktop]);

  useEffect(() => {
    if (!open) return;
    setNotice('');
    setKeyDrafts({});
    setCustomBaseURL(config?.customBaseURL || '');
    setCustomDefaultModel(config?.customDefaultModel || '');
    setPinInput(bridge.getPin());
    setPhoneHost(phoneStatus.host || '172.20.10.1');
    setPhoneApiPort(String(phoneStatus.apiPort || 8080));
    setPhoneProxyPort(String(phoneStatus.proxyPort || 8081));
    setPhonePin(phoneStatus.pin || '');

    if (bridge.isDesktop) {
      void bridge.listWebAccounts().then(onAccountsUpdated).catch(() => {});
      void bridge.getMcpConfig().then((res) => {
        setMcpJson(res.rawJson);
        setMcpServers(res.servers);
      });
    }
  }, [open, config, phoneStatus, bridge, onAccountsUpdated]);

  if (!open) return null;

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

  const handleAddAccount = async (tpl: { service: WebAccountProfile['service']; name: string; url: string }) => {
    const existingCount = webAccounts.filter((a) => a.service === tpl.service).length;
    const suffix = existingCount > 0 ? ` #${existingCount + 1}` : '';
    const id = `acc_${tpl.service}_${Date.now().toString(36)}`;
    const profile: WebAccountProfile = {
      id,
      service: tpl.service,
      label: `${tpl.name} (Аккаунт${suffix})`,
      url: tpl.url,
      partition: `persist:aether_${id}`,
      usePhoneProxy: phoneStatus.enabled,
      domBridgeEnabled: true,
    };
    const updated = await bridge.saveWebAccount(profile);
    onAccountsUpdated(updated);
    await bridge.openAccountWindow(id);
    setNotice(`Открыто окно входа для ${profile.label}. После входа выберите его прямо в поле ввода чата.`);
  };

  const handleSaveKeys = async () => {
    setBusy(true);
    setNotice('');
    try {
      const keysPayload: Record<string, string> = {};
      for (const [pid, raw] of Object.entries(keyDrafts)) {
        const trimmed = raw.trim();
        if (!trimmed) continue;
        keysPayload[pid] = trimmed === 'CLEAR' ? '' : trimmed;
      }
      if (!bridge.isDesktop && pinInput.trim()) {
        bridge.setPin(pinInput.trim());
      }
      const updated = await bridge.saveSettings({
        keys: keysPayload,
        customBaseURL: customBaseURL.trim(),
        customDefaultModel: customDefaultModel.trim(),
      });
      onConfigUpdated(updated);
      setKeyDrafts({});
      setNotice('Ключи сохранены!');
    } catch (err) {
      setNotice(`Ошибка сохранения: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const handleSavePhone = async (enabled: boolean) => {
    setBusy(true);
    setNotice('');
    try {
      const st = await bridge.setPhoneGateway({
        enabled,
        host: phoneHost.trim() || '172.20.10.1',
        apiPort: Number(phoneApiPort) || 8080,
        proxyPort: Number(phoneProxyPort) || 8081,
        pin: phonePin.trim(),
      });
      onPhoneStatusUpdated(st);
      setNotice(enabled ? (st.connected ? 'Шлюз телефона включён и подключён!' : 'Включён (ожидание телефона)') : 'Шлюз телефона отключён (прямое соединение ПК).');
    } catch (err) {
      setNotice(`Ошибка шлюза: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const handleLanSync = async (dir: 'both' | 'push' | 'pull') => {
    setBusy(true);
    setNotice('Синхронизация по LAN...');
    try {
      const res = await bridge.syncWithPhone(dir);
      setNotice(res.message);
      const freshCfg = await bridge.getConfig();
      onConfigUpdated(freshCfg);
    } catch (err) {
      setNotice(`Ошибка синхронизации: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const handleSaveMcp = async () => {
    setBusy(true);
    setNotice('');
    try {
      const res = await bridge.saveMcpConfig(mcpJson);
      setMcpServers(res.servers);
      setNotice(res.ok ? 'Конфигурация MCP применена!' : res.error || 'Ошибка MCP');
    } catch (err) {
      setNotice(`Ошибка MCP: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <strong>Настройки Aether</strong>
          <button type="button" className="btn-icon" onClick={onClose}>
            <X size={16} />
          </button>
        </div>

        <div className="modal-tabs">
          {bridge.isDesktop && (
            <button type="button" className={`modal-tab ${tab === 'accounts' ? 'active' : ''}`} onClick={() => setTab('accounts')}>
              Аккаунты (подписки)
            </button>
          )}
          <button type="button" className={`modal-tab ${tab === 'keys' ? 'active' : ''}`} onClick={() => setTab('keys')}>
            Ключи API
          </button>
          {bridge.isDesktop && (
            <>
              <button type="button" className={`modal-tab ${tab === 'mcp' ? 'active' : ''}`} onClick={() => setTab('mcp')}>
                MCP-серверы
              </button>
              <button type="button" className={`modal-tab ${tab === 'phone' ? 'active' : ''}`} onClick={() => setTab('phone')}>
                Телефон (доп.)
              </button>
            </>
          )}
        </div>

        <div className="modal-body">
          {tab === 'accounts' && bridge.isDesktop && (
            <>
              <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
                Войдите в свои аккаунты <strong>ChatGPT</strong>, <strong>Gemini Pro</strong>, <strong>Claude</strong> или <strong>DeepSeek</strong> один раз — после этого их можно выбирать прямо в списке моделей в поле ввода чата наравне с API. Можно добавить несколько аккаунтов одного сервиса.
              </p>

              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                {ACCOUNT_TEMPLATES.map((tpl) => (
                  <button
                    key={tpl.service}
                    type="button"
                    className="btn-ghost"
                    onClick={() => void handleAddAccount(tpl)}
                  >
                    <Plus size={12} />
                    {tpl.name}
                  </button>
                ))}
              </div>

              <div className="keys-grid">
                {webAccounts.map((acc) => (
                  <div key={acc.id} className="key-card">
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 6 }}>
                      <strong style={{ fontSize: 13 }}>{acc.label}</strong>
                      <span className={`pill-badge ${acc.signedIn ? 'green' : ''}`} style={{ fontSize: 10.5, padding: '2px 7px' }}>
                        {acc.signedIn ? 'Вошёл ✓' : 'Нужен вход'}
                      </span>
                    </div>
                    <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>{acc.url}</div>
                    <div style={{ display: 'flex', gap: 6, marginTop: 4, flexWrap: 'wrap' }}>
                      <button
                        type="button"
                        className="btn-primary"
                        style={{ padding: '5px 10px', fontSize: 11.5 }}
                        onClick={async () => {
                          await bridge.openAccountWindow(acc.id);
                          setNotice(`Открыто окно ${acc.label}. Войдите в аккаунт и закройте окно.`);
                        }}
                      >
                        <Globe size={12} />
                        {acc.signedIn ? 'Открыть окно' : 'Войти'}
                      </button>

                      <button
                        type="button"
                        className="btn-ghost"
                        style={{ padding: '5px 8px', fontSize: 11.5 }}
                        onClick={async () => {
                          const list = await bridge.clearAccountSession(acc.id);
                          onAccountsUpdated(list);
                          setNotice(`Сессия ${acc.label} очищена.`);
                        }}
                      >
                        Выйти
                      </button>

                      <button
                        type="button"
                        className="btn-icon"
                        style={{ width: 26, height: 26 }}
                        title="Удалить аккаунт"
                        onClick={async () => {
                          const list = await bridge.deleteWebAccount(acc.id);
                          onAccountsUpdated(list);
                        }}
                      >
                        <Trash2 size={13} />
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            </>
          )}

          {tab === 'keys' && (
            <>
              <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
                Оставьте поле пустым, чтобы не менять сохранённый ключ. Можно вставить несколько ключей с новой строки для авторотации при лимите 429. Для удаления введите <code>CLEAR</code>.
              </p>

              {!bridge.isDesktop && (
                <div className="key-card">
                  <div style={{ fontSize: 12, fontWeight: 600 }}>PIN-код шлюза iPhone (если включён)</div>
                  <input
                    type="password"
                    placeholder="Пусто, если без PIN"
                    value={pinInput}
                    onChange={(e) => setPinInput(e.target.value)}
                    style={{ padding: '6px 9px', fontSize: 12.5 }}
                  />
                </div>
              )}

              <div className="keys-grid">
                {providerOrder.map((pid) => {
                  const st = config?.providers?.[pid];
                  return (
                    <div key={pid} className="key-card">
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12.5, fontWeight: 600 }}>
                        <span>{st?.name ?? pid}</span>
                        {st?.signupURL && (
                          <a href={st.signupURL} target="_blank" rel="noopener noreferrer" style={{ color: 'var(--accent)', fontSize: 11, textDecoration: 'none' }}>
                            Ключ ↗
                          </a>
                        )}
                      </div>
                      <div style={{ fontSize: 11, color: st?.configured ? 'var(--green)' : 'var(--text-muted)' }}>
                        {st?.configured
                          ? st.keyCount > 0
                            ? `Активен (${st.keyCount} шт., ${st.maskedKey ?? '****'})`
                            : 'Активен'
                          : 'Не настроен'}
                      </div>
                      {pid === 'custom' && (
                        <>
                          <input
                            type="url"
                            placeholder="Base URL (https://api.deepseek.com/v1)"
                            value={customBaseURL}
                            onChange={(e) => setCustomBaseURL(e.target.value)}
                            style={{ padding: '5px 8px', fontSize: 11.5 }}
                          />
                          <input
                            type="text"
                            placeholder="Модель (deepseek-chat)"
                            value={customDefaultModel}
                            onChange={(e) => setCustomDefaultModel(e.target.value)}
                            style={{ padding: '5px 8px', fontSize: 11.5 }}
                          />
                        </>
                      )}
                      <textarea
                        rows={2}
                        placeholder={st?.keyHint || 'API key...'}
                        value={keyDrafts[pid] ?? ''}
                        onChange={(e) => setKeyDrafts((prev) => ({ ...prev, [pid]: e.target.value }))}
                        style={{ padding: '6px 8px', fontSize: 11.5, resize: 'vertical', fontFamily: 'ui-monospace, monospace' }}
                      />
                    </div>
                  );
                })}
              </div>
            </>
          )}

          {tab === 'mcp' && bridge.isDesktop && (
            <>
              <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
                Укажите MCP-серверы в стандартном JSON-формате (`command` + `args` для stdio или `url` для HTTP/SSE). Инструменты автоматически подключатся к Agent Mode.
              </p>
              <textarea
                rows={11}
                value={mcpJson}
                onChange={(e) => setMcpJson(e.target.value)}
                style={{ width: '100%', padding: 10, fontFamily: 'ui-monospace, monospace', fontSize: 12 }}
              />
              {mcpServers.length > 0 && (
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                  {mcpServers.map((s) => (
                    <span key={s.name} className={`pill-badge ${s.connected ? 'green' : ''}`}>
                      {s.name} ({s.transport}) • {s.connected ? `${s.toolCount} tools` : s.error || 'offline'}
                    </span>
                  ))}
                </div>
              )}
            </>
          )}

          {tab === 'phone' && bridge.isDesktop && (
            <>
              <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
                <strong>Дополнительная функция (по умолчанию выключена):</strong> если на ПК нет VPN, вы можете пустить запросы и аккаунты Aether через ваш iPhone с установленным Aether iOS.
              </p>

              <div style={{ display: 'grid', gridTemplateColumns: '2fr 1fr 1fr', gap: 10 }}>
                <div>
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)', marginBottom: 4 }}>IP-адрес iPhone</div>
                  <input value={phoneHost} onChange={(e) => setPhoneHost(e.target.value)} style={{ width: '100%', padding: '7px 10px' }} />
                </div>
                <div>
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)', marginBottom: 4 }}>API порт</div>
                  <input value={phoneApiPort} onChange={(e) => setPhoneApiPort(e.target.value)} style={{ width: '100%', padding: '7px 10px' }} />
                </div>
                <div>
                  <div style={{ fontSize: 12, color: 'var(--text-secondary)', marginBottom: 4 }}>Прокси порт</div>
                  <input value={phoneProxyPort} onChange={(e) => setPhoneProxyPort(e.target.value)} style={{ width: '100%', padding: '7px 10px' }} />
                </div>
              </div>

              <div>
                <div style={{ fontSize: 12, color: 'var(--text-secondary)', marginBottom: 4 }}>PIN-код iPhone (если задан на телефоне)</div>
                <input type="password" value={phonePin} onChange={(e) => setPhonePin(e.target.value)} placeholder="Пусто, если без PIN" style={{ width: '100%', padding: '7px 10px' }} />
              </div>

              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                <button
                  type="button"
                  className="btn-ghost"
                  onClick={async () => {
                    const st = await bridge.scanPhoneDevices();
                    onPhoneStatusUpdated(st);
                    if (st.discoveredDevices[0]) {
                      setPhoneHost(st.discoveredDevices[0].host);
                    }
                  }}
                >
                  <RefreshCw size={13} />
                  Найти iPhone по Bonjour
                </button>
                <button type="button" className="btn-primary" disabled={busy} onClick={() => void handleSavePhone(true)}>
                  Включить шлюз iPhone
                </button>
                <button type="button" className="btn-ghost" disabled={busy} onClick={() => void handleSavePhone(false)}>
                  Отключить (прямой интернет ПК)
                </button>
              </div>

              <div className="key-card">
                <div style={{ fontSize: 13, fontWeight: 600 }}>LAN Sync (синхронизация ключей и чатов ПК ↔ iPhone)</div>
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                  <button type="button" className="btn-primary" disabled={busy} onClick={() => void handleLanSync('both')}>
                    Синхронизировать ↔
                  </button>
                  <button type="button" className="btn-ghost" disabled={busy} onClick={() => void handleLanSync('push')}>
                    На iPhone →
                  </button>
                  <button type="button" className="btn-ghost" disabled={busy} onClick={() => void handleLanSync('pull')}>
                    С iPhone ←
                  </button>
                </div>
              </div>
            </>
          )}
        </div>

        <div className="modal-footer">
          <span style={{ fontSize: 12, color: notice.includes('Ошибка') ? 'var(--red)' : 'var(--green)' }}>
            {notice}
          </span>
          <div style={{ display: 'flex', gap: 8 }}>
            <button type="button" className="btn-ghost" onClick={onClose}>
              Закрыть
            </button>
            {tab === 'keys' && (
              <button type="button" className="btn-primary" disabled={busy} onClick={() => void handleSaveKeys()}>
                Сохранить ключи
              </button>
            )}
            {tab === 'mcp' && bridge.isDesktop && (
              <button type="button" className="btn-primary" disabled={busy} onClick={() => void handleSaveMcp()}>
                Применить MCP
              </button>
            )}
          </div>
        </div>
      </div>
    </div>
  );
};
