import React, { useEffect, useState } from 'react';
import {
  Bot,
  Check,
  Globe,
  Plus,
  RefreshCw,
  Trash2,
  X,
  Zap,
} from 'lucide-react';
import {
  DEFAULT_APP_PREFERENCES,
  SYSTEM_PROMPT_PRESETS,
  type AetherThemeId,
  type AppPreferences,
  type GatewayConfigPayload,
  type PromptTemplateItem,
  type ProviderId,
  type SystemPromptPresetId,
  type WebAccountProfile,
} from '@aether/ai-core';
import type { AetherBridge } from '../adapters/bridge.js';
import type { McpServerStatus, PhoneGatewayStatus } from '../desktopTypes.js';
import { AetherMarkSprite, ProviderSprite } from './BrandSprites.js';

export type SettingsTabId = 'accounts' | 'keys' | 'agent' | 'model' | 'prompts' | 'mcp' | 'system';

interface SettingsModalProps {
  open: boolean;
  initialTab: SettingsTabId;
  bridge: AetherBridge;
  config: GatewayConfigPayload | null;
  webAccounts: WebAccountProfile[];
  preferences: AppPreferences;
  phoneStatus: PhoneGatewayStatus;
  onClose: () => void;
  onConfigUpdated: (cfg: GatewayConfigPayload) => void;
  onAccountsUpdated: (list: WebAccountProfile[]) => void;
  onPreferencesUpdated: (prefs: AppPreferences) => void;
  onPhoneStatusUpdated: (st: PhoneGatewayStatus) => void;
  onConversationsCleared: () => void;
}

const ACCOUNT_TEMPLATES: Array<{ service: WebAccountProfile['service']; name: string; url: string }> = [
  { service: 'gemini', name: 'Google (Gemini)', url: 'https://gemini.google.com' },
  { service: 'chatgpt', name: 'OpenAI (ChatGPT)', url: 'https://chatgpt.com' },
  { service: 'claude', name: 'Anthropic (Claude)', url: 'https://claude.ai' },
  { service: 'deepseek', name: 'DeepSeek', url: 'https://chat.deepseek.com' },
  { service: 'mistral', name: 'Le Chat', url: 'https://chat.mistral.ai' },
  { service: 'perplexity', name: 'Perplexity', url: 'https://www.perplexity.ai' },
];

const MCP_TEMPLATES: Record<string, { label: string; entry: Record<string, unknown> }> = {
  filesystem: {
    label: '+ Filesystem',
    entry: { command: 'npx', args: ['-y', '@modelcontextprotocol/server-filesystem', '.'] },
  },
  github: {
    label: '+ GitHub',
    entry: { command: 'npx', args: ['-y', '@modelcontextprotocol/server-github'] },
  },
  fetch: {
    label: '+ Web Fetch',
    entry: { command: 'uvx', args: ['mcp-server-fetch'] },
  },
  memory: {
    label: '+ Memory',
    entry: { command: 'npx', args: ['-y', '@modelcontextprotocol/server-memory'] },
  },
};

const TOOL_LABELS: Array<{ id: string; title: string; desc: string }> = [
  { id: 'list_files', title: 'list_files', desc: 'Просмотр файлов и директорий проекта' },
  { id: 'read_file', title: 'read_file', desc: 'Чтение исходного кода и конфигов' },
  { id: 'search_files', title: 'search_files', desc: 'Поиск подстрок по всему проекту' },
  { id: 'edit_file', title: 'edit_file', desc: 'Точечное редактирование файлов (с откатом)' },
  { id: 'write_file', title: 'write_file', desc: 'Создание и перезапись файлов (с откатом)' },
  { id: 'delete_file', title: 'delete_file', desc: 'Удаление файлов внутри workspace' },
  { id: 'run_command', title: 'run_command', desc: 'Запуск команд сборки, тестов и git' },
  { id: 'fetch_web_page', title: 'fetch_web_page', desc: 'Быстрая HTTP-загрузка страниц и API' },
  { id: 'browse_page', title: 'browse_page', desc: 'Встроенный headless-браузер для JS-страниц и доки' },
];

export const SettingsModal: React.FC<SettingsModalProps> = ({
  open,
  initialTab,
  bridge,
  config,
  webAccounts,
  preferences,
  phoneStatus,
  onClose,
  onConfigUpdated,
  onAccountsUpdated,
  onPreferencesUpdated,
  onPhoneStatusUpdated,
  onConversationsCleared,
}) => {
  const [tab, setTab] = useState<SettingsTabId>(initialTab);
  const [keyDrafts, setKeyDrafts] = useState<Record<string, string>>({});
  const [expandedProviders, setExpandedProviders] = useState<ProviderId[]>([]);
  const [addProviderSelect, setAddProviderSelect] = useState<ProviderId>('gemini');
  const [customBaseURL, setCustomBaseURL] = useState('');
  const [customDefaultModel, setCustomDefaultModel] = useState('');
  const [pinInput, setPinInput] = useState('');
  const [testResults, setTestResults] = useState<Record<string, { ok: boolean; msg: string }>>({});

  const [prefsDraft, setPrefsDraft] = useState<AppPreferences>(preferences);
  const [newTplCmd, setNewTplCmd] = useState('');
  const [newTplTitle, setNewTplTitle] = useState('');
  const [newTplBody, setNewTplBody] = useState('');

  const [phoneHost, setPhoneHost] = useState(phoneStatus.host || '172.20.10.1');
  const [phoneApiPort, setPhoneApiPort] = useState(String(phoneStatus.apiPort || 8080));
  const [phoneProxyPort, setPhoneProxyPort] = useState(String(phoneStatus.proxyPort || 8081));
  const [phonePin, setPhonePin] = useState(phoneStatus.pin || '');

  const [mcpJson, setMcpJson] = useState('{\n  "mcpServers": {}\n}');
  const [mcpServers, setMcpServers] = useState<McpServerStatus[]>([]);

  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');

  useEffect(() => {
    setTab(bridge.isDesktop ? initialTab : initialTab === 'accounts' || initialTab === 'mcp' ? 'keys' : initialTab);
  }, [initialTab, open, bridge.isDesktop]);

  useEffect(() => {
    if (!open) return;
    setNotice('');
    setKeyDrafts({});
    setTestResults({});
    setPrefsDraft(preferences);
    setCustomBaseURL(config?.customBaseURL || '');
    setCustomDefaultModel(config?.customDefaultModel || '');
    setPinInput(bridge.getPin());
    setPhoneHost(phoneStatus.host || '172.20.10.1');
    setPhoneApiPort(String(phoneStatus.apiPort || 8080));
    setPhoneProxyPort(String(phoneStatus.proxyPort || 8081));
    setPhonePin(phoneStatus.pin || '');

    const configured = (config?.providerOrder || []).filter((p) => Boolean(config?.providers[p]?.configured));
    setExpandedProviders(configured);

    if (bridge.isDesktop) {
      void bridge.listWebAccounts().then(onAccountsUpdated).catch(() => {});
      void bridge.getMcpConfig().then((res) => {
        setMcpJson(res.rawJson);
        setMcpServers(res.servers);
      });
    }
  }, [open, config, preferences, phoneStatus, bridge, onAccountsUpdated]);

  if (!open) return null;

  const providerOrder: ProviderId[] = config?.providerOrder ?? [
    'gemini',
    'cloudcompute',
    'github',
    'mistral',
    'groq',
    'openrouter',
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
      label: `${tpl.name}${suffix}`,
      url: tpl.url,
      partition: `persist:aether_${id}`,
      usePhoneProxy: phoneStatus.enabled,
      domBridgeEnabled: true,
    };
    const updated = await bridge.saveWebAccount(profile);
    onAccountsUpdated(updated);
    await bridge.openAccountWindow(id);
    setNotice(`Открыто отдельное окно Chrome / Edge для входа в ${profile.label}. После входа оно закроется само, а аккаунт подключится в Aether.`);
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
      setNotice('Подключения API сохранены. В выборе моделей видны только активные.');
    } catch (err) {
      setNotice(`Ошибка сохранения: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const handleRemoveProvider = async (pid: ProviderId) => {
    setBusy(true);
    try {
      const updated = await bridge.saveSettings(
        pid === 'custom'
          ? { keys: { custom: '' }, customBaseURL: '', customDefaultModel: '' }
          : { keys: { [pid]: '' } }
      );
      onConfigUpdated(updated);
      setExpandedProviders((prev) => prev.filter((x) => x !== pid));
      setNotice(`Провайдер ${config?.providers[pid]?.name || pid} отключён.`);
    } finally {
      setBusy(false);
    }
  };

  const handleTestProvider = async (pid: ProviderId) => {
    setTestResults((prev) => ({ ...prev, [pid]: { ok: true, msg: 'Проверка...' } }));
    const res = await bridge.testProviderConnection(pid);
    setTestResults((prev) => ({ ...prev, [pid]: { ok: res.ok, msg: res.message } }));
  };

  const handleSavePreferences = async () => {
    setBusy(true);
    setNotice('');
    try {
      const saved = await bridge.savePreferences(prefsDraft);
      onPreferencesUpdated(saved);
      setNotice('Параметры сохранены и применены!');
    } catch (err) {
      setNotice(`Ошибка: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const handleAddTemplate = () => {
    const rawCmd = newTplCmd.trim();
    const title = newTplTitle.trim();
    const content = newTplBody.trim();
    if (!rawCmd || !content) return;
    const cmd = rawCmd.startsWith('/') ? rawCmd : `/${rawCmd}`;
    const item: PromptTemplateItem = {
      id: `tpl_${Date.now().toString(36)}`,
      command: cmd,
      title: title || cmd,
      content,
    };
    setPrefsDraft((p) => ({ ...p, promptTemplates: [...p.promptTemplates, item] }));
    setNewTplCmd('');
    setNewTplTitle('');
    setNewTplBody('');
    setNotice('Шаблон добавлен — нажмите «Сохранить параметры».');
  };

  const handleApplyOllamaPreset = () => {
    if (!expandedProviders.includes('custom')) {
      setExpandedProviders((prev) => [...prev, 'custom']);
    }
    setCustomBaseURL('http://localhost:11434/v1');
    setCustomDefaultModel('llama3.2');
    setNotice('Подставлен шаблон Local Ollama (localhost:11434/v1). Нажмите «Сохранить API».');
  };

  const handleInsertMcpTemplate = (key: string) => {
    const tpl = MCP_TEMPLATES[key];
    if (!tpl) return;
    try {
      const parsed = JSON.parse(mcpJson) as { mcpServers?: Record<string, unknown> };
      const next = { mcpServers: { ...(parsed.mcpServers || {}), [key]: tpl.entry } };
      setMcpJson(JSON.stringify(next, null, 2));
    } catch {
      setMcpJson(JSON.stringify({ mcpServers: { [key]: tpl.entry } }, null, 2));
    }
  };

  const handleSaveMcp = async () => {
    setBusy(true);
    setNotice('');
    try {
      const res = await bridge.saveMcpConfig(mcpJson);
      setMcpServers(res.servers);
      setNotice(res.ok ? 'MCP-серверы обновлены!' : res.error || 'Ошибка MCP');
    } catch (err) {
      setNotice(`Ошибка MCP: ${err instanceof Error ? err.message : String(err)}`);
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
      setNotice(
        enabled
          ? st.connected
            ? 'Шлюз iPhone подключён!'
            : 'Включён (ожидание телефона)'
          : 'Шлюз iPhone выключен.'
      );
    } catch (err) {
      setNotice(`Ошибка шлюза: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const handleLanSync = async (dir: 'both' | 'push' | 'pull') => {
    setBusy(true);
    setNotice('Двусторонняя синхронизация ПК ↔ iPhone...');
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

  const handleExportJson = async () => {
    const data = await bridge.exportAllData();
    const blob = new Blob([data], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `aether-backup-${new Date().toISOString().slice(0, 10)}.json`;
    a.click();
    URL.revokeObjectURL(url);
    setNotice('Резервная копия чатов экспортирована в JSON.');
  };

  const remainingProviders = providerOrder.filter((p) => !expandedProviders.includes(p));

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <AetherMarkSprite size={20} />
            <strong>Настройки Aether</strong>
            <span className="mini-chip mono">v2.8</span>
          </div>
          <button type="button" className="btn-icon" onClick={onClose}>
            <X size={15} />
          </button>
        </div>

        <div className="modal-tabs">
          {bridge.isDesktop && (
            <button type="button" className={`modal-tab ${tab === 'accounts' ? 'active' : ''}`} onClick={() => setTab('accounts')}>
              Аккаунты
            </button>
          )}
          <button type="button" className={`modal-tab ${tab === 'keys' ? 'active' : ''}`} onClick={() => setTab('keys')}>
            API
          </button>
          <button type="button" className={`modal-tab ${tab === 'agent' ? 'active' : ''}`} onClick={() => setTab('agent')}>
            Агент и Память
          </button>
          <button type="button" className={`modal-tab ${tab === 'model' ? 'active' : ''}`} onClick={() => setTab('model')}>
            Модель
          </button>
          <button type="button" className={`modal-tab ${tab === 'prompts' ? 'active' : ''}`} onClick={() => setTab('prompts')}>
            Промпты
          </button>
          {bridge.isDesktop && (
            <button type="button" className={`modal-tab ${tab === 'mcp' ? 'active' : ''}`} onClick={() => setTab('mcp')}>
              MCP
            </button>
          )}
          <button type="button" className={`modal-tab ${tab === 'system' ? 'active' : ''}`} onClick={() => setTab('system')}>
            Система
          </button>
        </div>

        <div className="modal-body">
          {/* TAB 1: ACCOUNTS */}
          {tab === 'accounts' && bridge.isDesktop && (
            <>
              <p className="settings-desc">
                Подключите <strong>Google (Gemini)</strong>, <strong>OpenAI (ChatGPT)</strong>, <strong>Anthropic (Claude)</strong> или <strong>DeepSeek</strong>. После закрытия окна входа Aether автоматически проверит сессию и считает доступные модели аккаунта.
              </p>

              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Начинать новый веб-чат на сайте для каждого нового диалога</div>
                  <div className="settings-row-sub">Если выключено — сообщения продолжают текущий открытый тред аккаунта.</div>
                </div>
                <input
                  type="checkbox"
                  checked={prefsDraft.accountNewChatMode}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, accountNewChatMode: e.target.checked }))}
                />
              </div>

              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                {ACCOUNT_TEMPLATES.map((tpl) => (
                  <button key={tpl.service} type="button" className="btn-ghost" onClick={() => void handleAddAccount(tpl)}>
                    <ProviderSprite id={tpl.service} size={13} />
                    <Plus size={11} />
                    {tpl.name}
                  </button>
                ))}
              </div>

              <div className="keys-grid">
                {webAccounts.map((acc) => (
                  <div key={acc.id} className="key-card">
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 6 }}>
                      <strong style={{ fontSize: 13 }}>{acc.label}</strong>
                      <span className={`mini-chip ${acc.signedIn ? 'green' : ''}`}>
                        {acc.signedIn ? 'Подтверждён' : 'Не выполнен вход'}
                      </span>
                    </div>
                    <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>
                      Моделей: {(acc.availableModels || []).length}
                    </div>
                    <div style={{ display: 'flex', gap: 5, marginTop: 4, flexWrap: 'wrap' }}>
                      <button
                        type="button"
                        className="btn-primary"
                        style={{ padding: '4px 9px', fontSize: 11.5 }}
                        onClick={async () => {
                          await bridge.openAccountWindow(acc.id);
                          setNotice(`Открыто окно ${acc.label}. Войдите и закройте окно.`);
                        }}
                      >
                        <Globe size={11} />
                        {acc.signedIn ? 'Окно' : 'Войти'}
                      </button>
                      {acc.signedIn && (
                        <button
                          type="button"
                          className="btn-ghost"
                          style={{ padding: '4px 8px', fontSize: 11.5 }}
                          onClick={async () => {
                            setNotice(`Считываю модели из ${acc.label}...`);
                            const list = await bridge.refreshAccountModels(acc.id);
                            onAccountsUpdated(list);
                            setNotice(`Модели ${acc.label} обновлены!`);
                          }}
                        >
                          <RefreshCw size={11} />
                          Модели
                        </button>
                      )}
                      <button
                        type="button"
                        className="btn-ghost"
                        style={{ padding: '4px 7px', fontSize: 11.5 }}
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
                        style={{ width: 25, height: 25 }}
                        title="Удалить аккаунт"
                        onClick={async () => {
                          const list = await bridge.deleteWebAccount(acc.id);
                          onAccountsUpdated(list);
                        }}
                      >
                        <Trash2 size={12} />
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            </>
          )}

          {/* TAB 2: API PROVIDERS */}
          {tab === 'keys' && (
            <>
              <p className="settings-desc">
                Добавляйте только нужные API-провайдеры — неподключённые скрыты из списка моделей. Несколько ключей через перенос строки автоматически ротируются при лимите 429.
              </p>

              <div className="add-provider-bar">
                <select
                  value={remainingProviders.includes(addProviderSelect) ? addProviderSelect : remainingProviders[0] || 'custom'}
                  onChange={(e) => setAddProviderSelect(e.target.value as ProviderId)}
                  style={{ flex: 1, padding: '6px 9px', fontSize: 12.5 }}
                >
                  {(remainingProviders.length > 0 ? remainingProviders : providerOrder).map((pid) => (
                    <option key={pid} value={pid}>
                      {config?.providers[pid]?.name || pid}
                    </option>
                  ))}
                </select>
                <button
                  type="button"
                  className="btn-primary"
                  onClick={() => {
                    const target = remainingProviders.includes(addProviderSelect)
                      ? addProviderSelect
                      : remainingProviders[0];
                    if (target && !expandedProviders.includes(target)) {
                      setExpandedProviders((prev) => [...prev, target]);
                    }
                  }}
                >
                  <Plus size={13} />
                  Добавить
                </button>
                <button type="button" className="btn-ghost" onClick={handleApplyOllamaPreset}>
                  + Local Ollama
                </button>
              </div>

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

              {expandedProviders.length === 0 ? (
                <div className="settings-empty-box">
                  Пока нет добавленных API-провайдеров. Выберите сервис выше и нажмите «Добавить».
                </div>
              ) : (
                <div className="keys-grid">
                  {expandedProviders.map((pid) => {
                    const st = config?.providers?.[pid];
                    const tr = testResults[pid];
                    return (
                      <div key={pid} className="key-card">
                        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 6 }}>
                          <strong style={{ fontSize: 12.5 }}>{st?.name ?? pid}</strong>
                          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                            {st?.signupURL && (
                              <a href={st.signupURL} target="_blank" rel="noopener noreferrer" style={{ color: 'var(--text-secondary)', fontSize: 11, textDecoration: 'underline' }}>
                                Ключ ↗
                              </a>
                            )}
                            <button type="button" className="btn-icon" style={{ width: 22, height: 22 }} onClick={() => void handleRemoveProvider(pid)}>
                              <Trash2 size={12} />
                            </button>
                          </div>
                        </div>

                        <div style={{ fontSize: 11, color: st?.configured ? 'var(--green)' : 'var(--text-muted)' }}>
                          {st?.configured
                            ? st.keyCount > 0
                              ? `Подключён (${st.keyCount} кл., ${st.maskedKey ?? '****'})`
                              : 'Подключён'
                            : 'Введите ключ и нажмите «Сохранить API»'}
                        </div>

                        {pid === 'custom' && (
                          <>
                            <input
                              type="url"
                              placeholder="Base URL (https://api.openai.com/v1 или http://localhost:11434/v1)"
                              value={customBaseURL}
                              onChange={(e) => setCustomBaseURL(e.target.value)}
                              style={{ padding: '5px 8px', fontSize: 11.5 }}
                            />
                            <input
                              type="text"
                              placeholder="Модель (gpt-4o / llama3.2)"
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
                          style={{ padding: '6px 8px', fontSize: 11.5, resize: 'vertical' }}
                          className="mono"
                        />

                        {st?.configured && (
                          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6 }}>
                            <button type="button" className="btn-ghost" style={{ padding: '3px 8px', fontSize: 11 }} onClick={() => void handleTestProvider(pid)}>
                              <Zap size={10} />
                              Тест
                            </button>
                            {tr && <span style={{ fontSize: 10.5, color: tr.ok ? 'var(--green)' : 'var(--red)' }}>{tr.msg}</span>}
                          </div>
                        )}
                      </div>
                    );
                  })}
                </div>
              )}
            </>
          )}

          {/* TAB 3: AGENT & MEMORY */}
          {tab === 'agent' && (
            <>
              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Автономный Agent Mode для аккаунтов подписок</div>
                  <div className="settings-row-sub">
                    Запуск файловых инструментов, браузера, терминала и MCP прямо через подписки Google / ChatGPT / Claude.
                  </div>
                </div>
                <input
                  type="checkbox"
                  checked={prefsDraft.accountAgentBridge}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, accountAgentBridge: e.target.checked }))}
                />
              </div>

              <div className="settings-row-card">
                <div style={{ flex: 1 }}>
                  <div className="settings-row-title">
                    Максимум автономных шагов: <span className="mono">{prefsDraft.maxAgentSteps}</span>
                  </div>
                  <div className="settings-row-sub">Лимит цепочки вызовов инструментов за один запуск (5–35).</div>
                </div>
                <input
                  type="range"
                  min={5}
                  max={35}
                  step={1}
                  value={prefsDraft.maxAgentSteps}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, maxAgentSteps: Number(e.target.value) }))}
                  style={{ width: 140 }}
                />
              </div>

              <div className="key-card">
                <div className="settings-row-title">Память агента (Memory) + авто-чтение .aetherrules</div>
                <div style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
                  Добавляется во все диалоги и задачи агента. Если в корне проекта есть файл <code>.aetherrules</code> или <code>AGENTS.md</code>, агент читает его автоматически.
                </div>
                <textarea
                  rows={3}
                  placeholder="Например: Всегда пиши на TypeScript strict, отвечай кратко на русском, после правок запускай npm run typecheck..."
                  value={prefsDraft.userMemory}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, userMemory: e.target.value }))}
                  style={{ padding: 8, fontSize: 12 }}
                />
              </div>

              <div className="key-card">
                <div className="settings-row-title" style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                  <Bot size={13} />
                  Персона и системный промпт по умолчанию
                </div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(150px, 1fr))', gap: 6 }}>
                  {(Object.keys(SYSTEM_PROMPT_PRESETS) as Array<Exclude<SystemPromptPresetId, 'custom'>>).map((key) => {
                    const item = SYSTEM_PROMPT_PRESETS[key];
                    const active = prefsDraft.systemPromptPreset === key;
                    return (
                      <button
                        key={key}
                        type="button"
                        className={`preset-pill-card ${active ? 'active' : ''}`}
                        onClick={() => setPrefsDraft((p) => ({ ...p, systemPromptPreset: key }))}
                      >
                        <div style={{ fontWeight: 600, fontSize: 12 }}>{item.name}</div>
                        <div style={{ fontSize: 10.5, color: 'var(--text-muted)' }}>{item.description}</div>
                      </button>
                    );
                  })}
                  <button
                    type="button"
                    className={`preset-pill-card ${prefsDraft.systemPromptPreset === 'custom' ? 'active' : ''}`}
                    onClick={() => setPrefsDraft((p) => ({ ...p, systemPromptPreset: 'custom' }))}
                  >
                    <div style={{ fontWeight: 600, fontSize: 12 }}>Свой промпт</div>
                    <div style={{ fontSize: 10.5, color: 'var(--text-muted)' }}>Свои инструкции</div>
                  </button>
                </div>

                {prefsDraft.systemPromptPreset === 'custom' && (
                  <textarea
                    rows={3}
                    placeholder="Введите системные инструкции..."
                    value={prefsDraft.customSystemPrompt}
                    onChange={(e) => setPrefsDraft((p) => ({ ...p, customSystemPrompt: e.target.value }))}
                    style={{ padding: 8, fontSize: 12, marginTop: 4 }}
                  />
                )}
              </div>

              <div className="key-card">
                <div className="settings-row-title">Встроенные инструменты агента</div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(220px, 1fr))', gap: 8, marginTop: 4 }}>
                  {TOOL_LABELS.map((t) => (
                    <label key={t.id} className="tool-toggle-card">
                      <input
                        type="checkbox"
                        checked={prefsDraft.enabledTools[t.id] !== false}
                        onChange={(e) =>
                          setPrefsDraft((p) => ({
                            ...p,
                            enabledTools: { ...p.enabledTools, [t.id]: e.target.checked },
                          }))
                        }
                      />
                      <div>
                        <div className="mono" style={{ fontSize: 12, fontWeight: 600 }}>{t.title}</div>
                        <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>{t.desc}</div>
                      </div>
                    </label>
                  ))}
                </div>
              </div>
            </>
          )}

          {/* TAB 4: MODEL */}
          {tab === 'model' && (
            <>
              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">
                    Температура: <span className="mono">{prefsDraft.temperature.toFixed(1)}</span>
                  </div>
                  <div className="settings-row-sub">0.0 — строгий код, 0.4 — баланс, 1.0+ — креатив.</div>
                </div>
                <input
                  type="range"
                  min={0}
                  max={1.5}
                  step={0.1}
                  value={prefsDraft.temperature}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, temperature: Number(e.target.value) }))}
                  style={{ width: 150 }}
                />
              </div>

              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Максимум токенов (Max Tokens)</div>
                  <div className="settings-row-sub">Ограничение длины ответа API-модели.</div>
                </div>
                <select
                  value={prefsDraft.maxTokens}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, maxTokens: Number(e.target.value) }))}
                  style={{ padding: '5px 10px', fontSize: 12 }}
                >
                  <option value={2048}>2 048</option>
                  <option value={4096}>4 096 (Стандарт)</option>
                  <option value={8192}>8 192</option>
                  <option value={16384}>16 384 (Максимум)</option>
                </select>
              </div>

              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Глубина контекста истории</div>
                  <div className="settings-row-sub">Сколько последних сообщений отправлять в контекст.</div>
                </div>
                <select
                  value={prefsDraft.historyLimit}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, historyLimit: Number(e.target.value) }))}
                  style={{ padding: '5px 10px', fontSize: 12 }}
                >
                  <option value={0}>Вся история</option>
                  <option value={10}>Последние 10</option>
                  <option value={20}>Последние 20</option>
                  <option value={50}>Последние 50</option>
                </select>
              </div>

              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Потоковый вывод (Streaming)</div>
                  <div className="settings-row-sub">Выводить ответ слово за словом в реальном времени.</div>
                </div>
                <input
                  type="checkbox"
                  checked={prefsDraft.streamingEnabled}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, streamingEnabled: e.target.checked }))}
                />
              </div>

              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Авто-раскрытие блока «Размышления»</div>
                  <div className="settings-row-sub">Показывать Thinking-цепочку сразу открытой.</div>
                </div>
                <input
                  type="checkbox"
                  checked={prefsDraft.thinkingDefaultOpen}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, thinkingDefaultOpen: e.target.checked }))}
                />
              </div>
            </>
          )}

          {/* TAB 5: PROMPT LIBRARY */}
          {tab === 'prompts' && (
            <>
              <p className="settings-desc">
                Библиотека ваших шаблонов промптов. Любой шаблон можно мгновенно вставить в чате через слэш-команду (например <code>/fix</code> или <code>/refactor</code>).
              </p>

              <div className="key-card">
                <div className="settings-row-title">Добавить шаблон</div>
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 2fr', gap: 8 }}>
                  <input
                    placeholder="/команда (напр. /refactor)"
                    value={newTplCmd}
                    onChange={(e) => setNewTplCmd(e.target.value)}
                    style={{ padding: '6px 8px', fontSize: 12 }}
                    className="mono"
                  />
                  <input
                    placeholder="Краткое название"
                    value={newTplTitle}
                    onChange={(e) => setNewTplTitle(e.target.value)}
                    style={{ padding: '6px 8px', fontSize: 12 }}
                  />
                </div>
                <textarea
                  rows={2}
                  placeholder="Текст шаблона, который подставится в поле ввода..."
                  value={newTplBody}
                  onChange={(e) => setNewTplBody(e.target.value)}
                  style={{ padding: '6px 8px', fontSize: 12 }}
                />
                <button
                  type="button"
                  className="btn-ghost"
                  style={{ alignSelf: 'flex-start' }}
                  disabled={!newTplCmd.trim() || !newTplBody.trim()}
                  onClick={handleAddTemplate}
                >
                  <Plus size={12} />
                  Добавить шаблон
                </button>
              </div>

              <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                {prefsDraft.promptTemplates.map((tpl) => (
                  <div key={tpl.id} className="settings-row-card">
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                        <span className="mini-chip mono">{tpl.command}</span>
                        <strong style={{ fontSize: 12.5 }}>{tpl.title}</strong>
                      </div>
                      <div style={{ fontSize: 11.5, color: 'var(--text-muted)', marginTop: 3 }}>{tpl.content}</div>
                    </div>
                    <button
                      type="button"
                      className="btn-icon"
                      title="Удалить шаблон"
                      onClick={() =>
                        setPrefsDraft((p) => ({
                          ...p,
                          promptTemplates: p.promptTemplates.filter((x) => x.id !== tpl.id),
                        }))
                      }
                    >
                      <Trash2 size={13} />
                    </button>
                  </div>
                ))}
              </div>
            </>
          )}

          {/* TAB 6: MCP */}
          {tab === 'mcp' && bridge.isDesktop && (
            <>
              <p className="settings-desc">
                Подключайте MCP-серверы (`npx` / `uvx` на Windows теперь работают напрямую через shell). Все инструменты автоматически появятся в Agent Mode и Инспекторе.
              </p>

              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                {Object.entries(MCP_TEMPLATES).map(([k, v]) => (
                  <button key={k} type="button" className="btn-ghost" style={{ fontSize: 11.5 }} onClick={() => handleInsertMcpTemplate(k)}>
                    {v.label}
                  </button>
                ))}
              </div>

              <textarea
                rows={10}
                value={mcpJson}
                onChange={(e) => setMcpJson(e.target.value)}
                className="mono"
                style={{ width: '100%', padding: 10, fontSize: 12 }}
              />

              {mcpServers.length > 0 && (
                <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                  {mcpServers.map((s) => (
                    <span key={s.name} className={`mini-chip ${s.connected ? 'green' : 'red'}`}>
                      {s.name} ({s.transport}) · {s.connected ? `${s.toolCount} tools` : s.error || 'offline'}
                    </span>
                  ))}
                </div>
              )}
            </>
          )}

          {/* TAB 7: SYSTEM, THEMES & IPHONE SYNC */}
          {tab === 'system' && (
            <>
              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Тема оформления</div>
                  <div className="settings-row-sub">Переключение палитры интерфейса в реальном времени.</div>
                </div>
                <div style={{ display: 'flex', gap: 4 }}>
                  {(
                    [
                      ['carbon', 'Карбон'],
                      ['graphite', 'Графит'],
                      ['oled', 'OLED'],
                    ] as Array<[AetherThemeId, string]>
                  ).map(([id, label]) => (
                    <button
                      key={id}
                      type="button"
                      className={prefsDraft.theme === id ? 'btn-primary' : 'btn-ghost'}
                      style={{ padding: '4px 10px', fontSize: 11.5 }}
                      onClick={() => setPrefsDraft((p) => ({ ...p, theme: id }))}
                    >
                      {label}
                    </button>
                  ))}
                </div>
              </div>

              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Валюта цен и расходов</div>
                  <div className="settings-row-sub">Отображение примерной стоимости моделей и трат в чате.</div>
                </div>
                <div style={{ display: 'flex', gap: 4 }}>
                  {(
                    [
                      ['RUB', '₽ Рубли'],
                      ['USD', '$ Доллары'],
                    ] as const
                  ).map(([code, label]) => (
                    <button
                      key={code}
                      type="button"
                      className={(prefsDraft.currency || 'RUB') === code ? 'btn-primary' : 'btn-ghost'}
                      style={{ padding: '4px 10px', fontSize: 11.5 }}
                      onClick={() => setPrefsDraft((p) => ({ ...p, currency: code }))}
                    >
                      {label}
                    </button>
                  ))}
                </div>
              </div>

              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Размер шрифта в чате</div>
                  <div className="settings-row-sub">Комфортная плотность текста.</div>
                </div>
                <div style={{ display: 'flex', gap: 4 }}>
                  {(['sm', 'md', 'lg'] as const).map((sz) => (
                    <button
                      key={sz}
                      type="button"
                      className={prefsDraft.fontSize === sz ? 'btn-primary' : 'btn-ghost'}
                      style={{ padding: '4px 10px', fontSize: 11.5 }}
                      onClick={() => setPrefsDraft((p) => ({ ...p, fontSize: sz }))}
                    >
                      {sz === 'sm' ? 'Компакт' : sz === 'md' ? 'Стандарт' : 'Крупный'}
                    </button>
                  ))}
                </div>
              </div>

              <div className="settings-row-card">
                <div>
                  <div className="settings-row-title">Отправка по клавише Enter</div>
                  <div className="settings-row-sub">Если выключено — отправка по Ctrl+Enter.</div>
                </div>
                <input
                  type="checkbox"
                  checked={prefsDraft.enterToSend}
                  onChange={(e) => setPrefsDraft((p) => ({ ...p, enterToSend: e.target.checked }))}
                />
              </div>

              <div className="key-card">
                <div className="settings-row-title">Резервное копирование и очистка</div>
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginTop: 4 }}>
                  <button type="button" className="btn-ghost" onClick={() => void handleExportJson()}>
                    Экспорт всех чатов (JSON)
                  </button>
                  <button
                    type="button"
                    className="btn-ghost"
                    onClick={() => {
                      setPrefsDraft({
                        ...DEFAULT_APP_PREFERENCES,
                        enabledTools: { ...DEFAULT_APP_PREFERENCES.enabledTools },
                      });
                      setNotice('Сброшено — нажмите «Сохранить параметры».');
                    }}
                  >
                    Сбросить настройки
                  </button>
                  <button
                    type="button"
                    className="btn-ghost"
                    style={{ color: 'var(--red)', borderColor: 'rgba(239,68,68,0.35)' }}
                    onClick={async () => {
                      await bridge.clearAllConversations();
                      onConversationsCleared();
                      setNotice('Все чаты очищены.');
                    }}
                  >
                    Очистить чаты
                  </button>
                </div>
              </div>

              {bridge.isDesktop && (
                <div className="key-card">
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                    <div className="settings-row-title">Двусторонняя синхронизация ПК ↔ iPhone (LAN Sync / VPN)</div>
                    <span className={`mini-chip ${phoneStatus.enabled ? 'green' : ''}`}>
                      {phoneStatus.enabled ? (phoneStatus.connected ? 'Подключён' : 'Включён') : 'Выключен'}
                    </span>
                  </div>
                  <div style={{ display: 'grid', gridTemplateColumns: '2fr 1fr 1fr', gap: 8, marginTop: 4 }}>
                    <input value={phoneHost} onChange={(e) => setPhoneHost(e.target.value)} placeholder="IP iPhone" style={{ padding: '5px 8px', fontSize: 12 }} />
                    <input value={phoneApiPort} onChange={(e) => setPhoneApiPort(e.target.value)} placeholder="8080" style={{ padding: '5px 8px', fontSize: 12 }} />
                    <input value={phoneProxyPort} onChange={(e) => setPhoneProxyPort(e.target.value)} placeholder="8081" style={{ padding: '5px 8px', fontSize: 12 }} />
                  </div>
                  <input
                    type="password"
                    value={phonePin}
                    onChange={(e) => setPhonePin(e.target.value)}
                    placeholder="PIN-код iPhone (опционально)"
                    style={{ padding: '5px 8px', fontSize: 12 }}
                  />
                  <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                    <button
                      type="button"
                      className="btn-ghost"
                      style={{ fontSize: 11.5 }}
                      onClick={async () => {
                        const st = await bridge.scanPhoneDevices();
                        onPhoneStatusUpdated(st);
                        if (st.discoveredDevices[0]) setPhoneHost(st.discoveredDevices[0].host);
                      }}
                    >
                      <RefreshCw size={11} />
                      Найти iPhone
                    </button>
                    <button type="button" className="btn-primary" style={{ fontSize: 11.5 }} disabled={busy} onClick={() => void handleSavePhone(true)}>
                      Включить шлюз
                    </button>
                    <button type="button" className="btn-ghost" style={{ fontSize: 11.5 }} disabled={busy} onClick={() => void handleSavePhone(false)}>
                      Выключить
                    </button>
                    <button type="button" className="btn-ghost" style={{ fontSize: 11.5 }} disabled={busy} onClick={() => void handleLanSync('both')}>
                      Синхронизация чатов и ключей ↔
                    </button>
                  </div>
                </div>
              )}
            </>
          )}
        </div>

        <div className="modal-footer">
          <span style={{ fontSize: 11.5, color: notice.includes('Ошибка') ? 'var(--red)' : 'var(--green)' }}>
            {notice}
          </span>
          <div style={{ display: 'flex', gap: 8 }}>
            <button type="button" className="btn-ghost" onClick={onClose}>
              Закрыть
            </button>
            {tab === 'keys' && (
              <button type="button" className="btn-primary" disabled={busy} onClick={() => void handleSaveKeys()}>
                <Check size={12} />
                Сохранить API
              </button>
            )}
            {(tab === 'accounts' || tab === 'agent' || tab === 'model' || tab === 'prompts' || tab === 'system') && (
              <button type="button" className="btn-primary" disabled={busy} onClick={() => void handleSavePreferences()}>
                <Check size={12} />
                Сохранить параметры
              </button>
            )}
            {tab === 'mcp' && bridge.isDesktop && (
              <button type="button" className="btn-primary" disabled={busy} onClick={() => void handleSaveMcp()}>
                <Check size={12} />
                Применить MCP
              </button>
            )}
          </div>
        </div>
      </div>
    </div>
  );
};
