import React, { useMemo, useState } from 'react';
import { Check, Layers, Plus, Search, Sparkles, Trash2, X, Zap } from 'lucide-react';
import type { AppPreferences, PluginDefinition, SkillDefinition } from '@aether/ai-core';

interface PluginsSkillsModalProps {
  open: boolean;
  onClose: () => void;
  preferences: AppPreferences;
  onSavePreferences: (prefs: AppPreferences) => Promise<void>;
  onInsertSlashCommand: (slug: string) => void;
}

export const PluginsSkillsModal: React.FC<PluginsSkillsModalProps> = ({
  open,
  onClose,
  preferences,
  onSavePreferences,
  onInsertSlashCommand,
}) => {
  const [tab, setTab] = useState<'plugins' | 'skills'>('plugins');
  const [query, setQuery] = useState('');
  const [creatingSkill, setCreatingSkill] = useState(false);
  const [creatingPlugin, setCreatingPlugin] = useState(false);

  // Skill draft
  const [skillName, setSkillName] = useState('');
  const [skillSlug, setSkillSlug] = useState('');
  const [skillDesc, setSkillDesc] = useState('');
  const [skillInstructions, setSkillInstructions] = useState('');
  const [skillCategory, setSkillCategory] = useState<SkillDefinition['category']>('coding');

  // Plugin draft
  const [pluginName, setPluginName] = useState('');
  const [pluginDesc, setPluginDesc] = useState('');
  const [pluginRules, setPluginRules] = useState('');
  const [pluginCategory, setPluginCategory] = useState<PluginDefinition['category']>('dev');

  const plugins = preferences.plugins || [];
  const skills = preferences.skills || [];

  const filteredPlugins = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return plugins;
    return plugins.filter(
      (p) =>
        p.name.toLowerCase().includes(q) ||
        p.description.toLowerCase().includes(q) ||
        p.skills.some((s) => s.name.toLowerCase().includes(q) || s.slug.toLowerCase().includes(q))
    );
  }, [plugins, query]);

  const filteredSkills = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return skills;
    return skills.filter(
      (s) =>
        s.name.toLowerCase().includes(q) ||
        s.slug.toLowerCase().includes(q) ||
        s.description.toLowerCase().includes(q)
    );
  }, [skills, query]);

  if (!open) return null;

  const activePluginsCount = plugins.filter((p) => p.enabled).length;
  const activeSkillsCount = skills.filter((s) => s.enabled).length;

  const togglePlugin = async (id: string) => {
    const next = plugins.map((p) => (p.id === id ? { ...p, enabled: !p.enabled } : p));
    await onSavePreferences({ ...preferences, plugins: next });
  };

  const deletePlugin = async (id: string) => {
    const next = plugins.filter((p) => p.id !== id);
    await onSavePreferences({ ...preferences, plugins: next });
  };

  const toggleSkill = async (id: string) => {
    const next = skills.map((s) => (s.id === id ? { ...s, enabled: !s.enabled } : s));
    await onSavePreferences({ ...preferences, skills: next });
  };

  const deleteSkill = async (id: string) => {
    const next = skills.filter((s) => s.id !== id);
    await onSavePreferences({ ...preferences, skills: next });
  };

  const handleCreateSkill = async () => {
    const cleanName = skillName.trim();
    const cleanInstr = skillInstructions.trim();
    if (!cleanName || !cleanInstr) return;
    const rawSlug = (skillSlug.trim() || cleanName)
      .toLowerCase()
      .replace(/^\/+/, '')
      .replace(/[^a-z0-9а-яё_-]+/gi, '-')
      .replace(/^-+|-+$/g, '');
    const item: SkillDefinition = {
      id: `skill_${Date.now()}`,
      slug: rawSlug || `skill-${Date.now()}`,
      name: cleanName,
      description: skillDesc.trim() || 'Пользовательский скилл',
      category: skillCategory,
      instructions: cleanInstr,
      enabled: true,
      source: 'user',
    };
    await onSavePreferences({ ...preferences, skills: [item, ...skills] });
    setSkillName('');
    setSkillSlug('');
    setSkillDesc('');
    setSkillInstructions('');
    setCreatingSkill(false);
  };

  const handleCreatePlugin = async () => {
    const cleanName = pluginName.trim();
    if (!cleanName) return;
    const item: PluginDefinition = {
      id: `plugin_${Date.now()}`,
      name: cleanName,
      version: '1.0.0',
      description: pluginDesc.trim() || 'Пользовательский плагин',
      category: pluginCategory,
      enabled: true,
      builtin: false,
      rulesPrompt: pluginRules.trim() || undefined,
      skills: [],
    };
    await onSavePreferences({ ...preferences, plugins: [item, ...plugins] });
    setPluginName('');
    setPluginDesc('');
    setPluginRules('');
    setCreatingPlugin(false);
  };

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-panel modal-panel-wide" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div>
            <h2>Плагины и Скиллы</h2>
            <p className="muted-sm">
              Подключайте модули возможностей и вызывайте скиллы через <code>/команда</code>.
              Скиллы из папки проекта (<code>.aether/skills/*.md</code>) подхватываются автоматически.
            </p>
          </div>
          <button className="icon-btn" onClick={onClose}>
            <X size={16} />
          </button>
        </div>

        <div className="catalog-toolbar">
          <div className="catalog-filters">
            <button
              className={`filter-pill ${tab === 'plugins' ? 'active' : ''}`}
              onClick={() => setTab('plugins')}
            >
              <Layers size={13} /> Плагины ({activePluginsCount}/{plugins.length})
            </button>
            <button
              className={`filter-pill ${tab === 'skills' ? 'active' : ''}`}
              onClick={() => setTab('skills')}
            >
              <Sparkles size={13} /> Скиллы ({activeSkillsCount}/{skills.length})
            </button>
          </div>

          <div className="catalog-search-row">
            <div className="search-box" style={{ flex: 1 }}>
              <Search size={14} />
              <input
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder={tab === 'plugins' ? 'Поиск плагинов...' : 'Поиск скиллов...'}
              />
            </div>
            {tab === 'plugins' ? (
              <button
                className="btn-primary btn-sm"
                onClick={() => setCreatingPlugin((v) => !v)}
              >
                <Plus size={13} /> Новый плагин
              </button>
            ) : (
              <button
                className="btn-primary btn-sm"
                onClick={() => setCreatingSkill((v) => !v)}
              >
                <Plus size={13} /> Новый скилл
              </button>
            )}
          </div>
        </div>

        <div className="modal-body">
          {tab === 'plugins' && creatingPlugin && (
            <div className="card-box" style={{ marginBottom: 14 }}>
              <div className="card-box-head">
                <strong>Создать свой плагин</strong>
                <button className="icon-btn" onClick={() => setCreatingPlugin(false)}>
                  <X size={14} />
                </button>
              </div>
              <div className="form-grid-2">
                <input
                  value={pluginName}
                  onChange={(e) => setPluginName(e.target.value)}
                  placeholder="Название плагина (напр. Rust Systems)"
                />
                <select
                  value={pluginCategory}
                  onChange={(e) => setPluginCategory(e.target.value as PluginDefinition['category'])}
                >
                  <option value="dev">Разработка</option>
                  <option value="research">Исследования</option>
                  <option value="productivity">Продуктивность</option>
                  <option value="custom">Другое</option>
                </select>
              </div>
              <input
                value={pluginDesc}
                onChange={(e) => setPluginDesc(e.target.value)}
                placeholder="Короткое описание"
              />
              <textarea
                rows={3}
                value={pluginRules}
                onChange={(e) => setPluginRules(e.target.value)}
                placeholder="Системные правила и инструкции плагина..."
              />
              <div className="row-end">
                <button className="btn-primary btn-sm" onClick={() => void handleCreatePlugin()}>
                  <Check size={13} /> Сохранить плагин
                </button>
              </div>
            </div>
          )}

          {tab === 'skills' && creatingSkill && (
            <div className="card-box" style={{ marginBottom: 14 }}>
              <div className="card-box-head">
                <strong>Создать свой скилл</strong>
                <button className="icon-btn" onClick={() => setCreatingSkill(false)}>
                  <X size={14} />
                </button>
              </div>
              <div className="form-grid-2">
                <input
                  value={skillName}
                  onChange={(e) => setSkillName(e.target.value)}
                  placeholder="Название (напр. SQL Optimizer)"
                />
                <input
                  value={skillSlug}
                  onChange={(e) => setSkillSlug(e.target.value)}
                  placeholder="Команда (напр. sql-opt)"
                />
              </div>
              <div className="form-grid-2">
                <input
                  value={skillDesc}
                  onChange={(e) => setSkillDesc(e.target.value)}
                  placeholder="Что делает скилл"
                />
                <select
                  value={skillCategory}
                  onChange={(e) => setSkillCategory(e.target.value as SkillDefinition['category'])}
                >
                  <option value="coding">Код</option>
                  <option value="agent">Агент</option>
                  <option value="research">Аналитика</option>
                  <option value="writing">Текст</option>
                  <option value="custom">Другое</option>
                </select>
              </div>
              <textarea
                rows={3}
                value={skillInstructions}
                onChange={(e) => setSkillInstructions(e.target.value)}
                placeholder="Точные инструкции для модели при активации этого скилла..."
              />
              <div className="row-end">
                <button className="btn-primary btn-sm" onClick={() => void handleCreateSkill()}>
                  <Check size={13} /> Сохранить скилл
                </button>
              </div>
            </div>
          )}

          {tab === 'plugins' ? (
            <div className="catalog-grid">
              {filteredPlugins.map((plg) => (
                <div key={plg.id} className={`ext-card ${plg.enabled ? 'active' : ''}`}>
                  <div className="ext-card-top">
                    <div>
                      <div className="ext-card-title">
                        <span>{plg.name}</span>
                        <span className="ext-version">v{plg.version}</span>
                      </div>
                      <p className="ext-card-desc">{plg.description}</p>
                    </div>
                    <button
                      className={`toggle-pill ${plg.enabled ? 'on' : ''}`}
                      onClick={() => void togglePlugin(plg.id)}
                    >
                      {plg.enabled ? 'Вкл' : 'Выкл'}
                    </button>
                  </div>

                  {plg.skills.length > 0 && (
                    <div className="ext-chips">
                      {plg.skills.map((s) => (
                        <button
                          key={s.id}
                          className="ext-skill-chip"
                          title={s.description}
                          onClick={() => {
                            onInsertSlashCommand(s.slug);
                            onClose();
                          }}
                        >
                          /{s.slug}
                        </button>
                      ))}
                    </div>
                  )}

                  {!plg.builtin && (
                    <div className="ext-card-foot">
                      <button className="btn-ghost btn-xs" onClick={() => void deletePlugin(plg.id)}>
                        <Trash2 size={12} /> Удалить
                      </button>
                    </div>
                  )}
                </div>
              ))}
            </div>
          ) : (
            <div className="catalog-grid">
              {filteredSkills.map((sk) => (
                <div key={sk.id} className={`ext-card ${sk.enabled ? 'active' : ''}`}>
                  <div className="ext-card-top">
                    <div>
                      <div className="ext-card-title">
                        <span>{sk.name}</span>
                        <code className="ext-slug">/{sk.slug}</code>
                      </div>
                      <p className="ext-card-desc">{sk.description}</p>
                    </div>
                    <button
                      className={`toggle-pill ${sk.enabled ? 'on' : ''}`}
                      onClick={() => void toggleSkill(sk.id)}
                      title="Всегда активен в контексте"
                    >
                      {sk.enabled ? 'Всегда вкл' : 'По /'}
                    </button>
                  </div>

                  <div className="ext-card-foot">
                    <button
                      className="btn-ghost btn-xs"
                      onClick={() => {
                        onInsertSlashCommand(sk.slug);
                        onClose();
                      }}
                    >
                      <Zap size={12} /> Вставить /{sk.slug}
                    </button>
                    {sk.source === 'user' && (
                      <button className="btn-ghost btn-xs" onClick={() => void deleteSkill(sk.id)}>
                        <Trash2 size={12} /> Удалить
                      </button>
                    )}
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
