import React, { useEffect, useState } from 'react';
import { RefreshCw, X } from 'lucide-react';
import type { GatewayConfigPayload, ProviderId } from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';
import type { McpServerStatus, PhoneGatewayStatus } from '../desktopTypes.js';

interface SettingsModalProps {
  open: boolean;
  initialTab: 'keys' | 'phone' | 'mcp';
  bridge: AetherBridge;
  config: GatewayConfigPayload | null;
  phoneStatus: PhoneGatewayStatus;
  onClose: () => void;
  onConfigUpdated: (cfg: GatewayConfigPayload) => void;
  onPhoneStatusUpdated: (st: PhoneGatewayStatus) => void;
}

export const SettingsModal: React.FC<SettingsModalProps> = ({
  open,
  initialTab,
  bridge,
  config,
  phoneStatus,
  onClose,
  onConfigUpdated,
  onPhoneStatusUpdated,
}) => {
  const [tab, setTab] = useState<'keys' | 'phone' | 'mcp'>(initialTab);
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
    setTab(initialTab);
  }, [initialTab, open]);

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
      void bridge.getMcpConfig().then((res) => {
        setMcpJson(res.rawJson);
        setMcpServers(res.servers);
      });
    }
  }, [open, config, phoneStatus, bridge]);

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
      setNotice('Ключи безопасно сохранены!');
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
      setNotice(st.connected ? 'Телефон подключён!' : 'Настройки шлюза сохранены.');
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
          <button type="button" className={`modal-tab ${tab === 'keys' ? 'active' : ''}`} onClick={() => setTab('keys')}>
            Ключи API (11 провайдеров)
          </button>
          {bridge.isDesktop && (
            <>
              <button type="button" className={`modal-tab ${tab === 'phone' ? 'active' : ''}`} onClick={() => setTab('phone')}>
                iPhone VPN-шлюз и LAN Sync
              </button>
              <button type="button" className={`modal-tab ${tab === 'mcp' ? 'active' : ''}`} onClick={() => setTab('mcp')}>
                MCP-серверы
              </button>
            </>
          )}
        </div>

        <div className="modal-body">
          {tab === 'keys' && (
            <>
              <p style={{ fontSize: 12.5, color: 'var(--text-secondary)' }}>
                Оставьте поле пустым, чтобы не менять сохранённый ключ. Можно вставить несколько ключей с новой строки для авторотации при лимите 429. Для удаления ключа введите <code>CLEAR</code>.
              </p>

              {!bridge.isDesktop && (
                <div className="key-card">
                  <div style={{ fontSize: 12, fontWeight: 600 }}>PIN-код шлюза iPhone (если включён на телефоне)</div>
                  <input
                    type="password"
                    placeholder="Оставьте пустым, если PIN выключен"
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

          {tab === 'phone' && bridge.isDesktop && (
            <>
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
                <div style={{ fontSize: 12, color: 'var(--text-secondary)', marginBottom: 4 }}>PIN-код iPhone (если включён в приложении на iOS)</div>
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
                  Включить шлюз через iPhone
                </button>
                <button type="button" className="btn-ghost" disabled={busy} onClick={() => void handleSavePhone(false)}>
                  Отключить шлюз
                </button>
              </div>

              {phoneStatus.discoveredDevices.length > 0 && (
                <div className="key-card">
                  <div style={{ fontSize: 12, fontWeight: 600 }}>Найденные устройства Aether в локальной сети:</div>
                  {phoneStatus.discoveredDevices.map((d) => (
                    <button
                      key={`${d.host}:${d.port}`}
                      type="button"
                      className="btn-ghost"
                      style={{ justifyContent: 'space-between' }}
                      onClick={() => {
                        setPhoneHost(d.host);
                        setPhoneApiPort(String(d.port));
                      }}
                    >
                      <span>{d.name}</span>
                      <code>
                        {d.host}:{d.port}
                      </code>
                    </button>
                  ))}
                </div>
              )}

              <div className="key-card">
                <div style={{ fontSize: 13, fontWeight: 600 }}>LAN Sync (синхронизация ключей и чатов ПК ↔ iPhone)</div>
                <p style={{ fontSize: 12, color: 'var(--text-secondary)' }}>
                  В 1 клик синхронизирует сохранённые API-ключи и историю диалогов между Windows и iPhone напрямую по локальной сети без облачных серверов.
                </p>
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                  <button type="button" className="btn-primary" disabled={busy} onClick={() => void handleLanSync('both')}>
                    Синхронизировать оба ↔
                  </button>
                  <button type="button" className="btn-ghost" disabled={busy} onClick={() => void handleLanSync('push')}>
                    Отправить на iPhone →
                  </button>
                  <button type="button" className="btn-ghost" disabled={busy} onClick={() => void handleLanSync('pull')}>
                    Забрать с iPhone ←
                  </button>
                </div>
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
