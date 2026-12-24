import fs from 'node:fs';
import path from 'node:path';
import { app } from 'electron';
import initSqlJs, { type Database } from 'sql.js';
import type {
  ChatMessageRecord,
  ConversationRecord,
  ImageAttachment,
  SelectableProvider,
  ToolCallRecord,
  WebAccountProfile,
} from '@aether/ai-core';

function uid(): string {
  return `${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 9)}`;
}

const DEFAULT_WEB_ACCOUNTS: WebAccountProfile[] = [
  {
    id: 'acc_gemini_1',
    service: 'gemini',
    label: 'Gemini (Аккаунт)',
    url: 'https://gemini.google.com',
    partition: 'persist:aether_gemini_1',
    usePhoneProxy: false,
    domBridgeEnabled: true,
  },
  {
    id: 'acc_chatgpt_1',
    service: 'chatgpt',
    label: 'ChatGPT (Аккаунт)',
    url: 'https://chatgpt.com',
    partition: 'persist:aether_chatgpt_1',
    usePhoneProxy: false,
    domBridgeEnabled: true,
  },
  {
    id: 'acc_claude_1',
    service: 'claude',
    label: 'Claude (Аккаунт)',
    url: 'https://claude.ai',
    partition: 'persist:aether_claude_1',
    usePhoneProxy: false,
    domBridgeEnabled: true,
  },
  {
    id: 'acc_deepseek_1',
    service: 'deepseek',
    label: 'DeepSeek (Аккаунт)',
    url: 'https://chat.deepseek.com',
    partition: 'persist:aether_deepseek_1',
    usePhoneProxy: false,
    domBridgeEnabled: true,
  },
];

export class AetherDatabase {
  private db!: Database;
  private dbPath = '';

  async init(): Promise<void> {
    const wasmPath = path.join(__dirname, 'sql-wasm.wasm').replace('app.asar', 'app.asar.unpacked');
    const SQL = await initSqlJs({
      locateFile: () => wasmPath,
    });

    this.dbPath = path.join(app.getPath('userData'), 'aether.sqlite');
    if (fs.existsSync(this.dbPath)) {
      const buf = fs.readFileSync(this.dbPath);
      this.db = new SQL.Database(buf);
    } else {
      this.db = new SQL.Database();
    }

    this.db.run(`
      CREATE TABLE IF NOT EXISTS conversations (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        folder TEXT,
        pinned INTEGER DEFAULT 0,
        system_prompt TEXT DEFAULT '',
        provider TEXT NOT NULL,
        model TEXT NOT NULL,
        agent_mode INTEGER DEFAULT 0,
        workspace_path TEXT DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS messages (
        id TEXT PRIMARY KEY,
        conversation_id TEXT NOT NULL,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        reasoning TEXT,
        images_json TEXT,
        provider TEXT,
        model TEXT,
        tool_calls_json TEXT,
        created_at INTEGER NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_messages_conv ON messages(conversation_id, created_at);

      CREATE TABLE IF NOT EXISTS web_accounts (
        id TEXT PRIMARY KEY,
        service TEXT NOT NULL,
        label TEXT NOT NULL,
        url TEXT NOT NULL,
        partition TEXT NOT NULL,
        use_phone_proxy INTEGER DEFAULT 1,
        dom_bridge_enabled INTEGER DEFAULT 1,
        sort_order INTEGER DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS kv_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    `);

    const countStmt = this.db.prepare('SELECT COUNT(*) as cnt FROM web_accounts');
    countStmt.step();
    const row = countStmt.getAsObject() as { cnt?: number };
    countStmt.free();
    if (!row.cnt) {
      DEFAULT_WEB_ACCOUNTS.forEach((acc, idx) => this.saveWebAccount(acc, idx));
    }
    this.flush();
  }

  private flush(): void {
    const data = this.db.export();
    fs.mkdirSync(path.dirname(this.dbPath), { recursive: true });
    fs.writeFileSync(this.dbPath, Buffer.from(data));
  }

  getSetting(key: string): string | null {
    const stmt = this.db.prepare('SELECT value FROM kv_settings WHERE key = ?');
    stmt.bind([key]);
    const val = stmt.step() ? (stmt.getAsObject().value as string) : null;
    stmt.free();
    return val;
  }

  setSetting(key: string, value: string): void {
    this.db.run('INSERT OR REPLACE INTO kv_settings (key, value) VALUES (?, ?)', [key, value]);
    this.flush();
  }

  deleteSetting(key: string): void {
    this.db.run('DELETE FROM kv_settings WHERE key = ?', [key]);
    this.flush();
  }

  listConversations(search?: string): ConversationRecord[] {
    const q = search?.trim();
    const stmt = q
      ? this.db.prepare(`
          SELECT DISTINCT c.* FROM conversations c
          LEFT JOIN messages m ON m.conversation_id = c.id
          WHERE c.title LIKE ? OR m.content LIKE ?
          ORDER BY c.pinned DESC, c.updated_at DESC
        `)
      : this.db.prepare('SELECT * FROM conversations ORDER BY pinned DESC, updated_at DESC');

    if (q) {
      const pattern = `%${q}%`;
      stmt.bind([pattern, pattern]);
    }

    const list: ConversationRecord[] = [];
    while (stmt.step()) {
      const r = stmt.getAsObject() as Record<string, unknown>;
      list.push(this.rowToConversation(r));
    }
    stmt.free();
    return list;
  }

  getConversation(id: string): ConversationRecord | null {
    const stmt = this.db.prepare('SELECT * FROM conversations WHERE id = ?');
    stmt.bind([id]);
    const out = stmt.step() ? this.rowToConversation(stmt.getAsObject() as Record<string, unknown>) : null;
    stmt.free();
    return out;
  }

  createConversation(input: Partial<ConversationRecord>): ConversationRecord {
    const now = Date.now();
    const conv: ConversationRecord = {
      id: input.id || uid(),
      title: input.title || 'Новый чат',
      folder: input.folder || '',
      pinned: Boolean(input.pinned),
      systemPrompt: input.systemPrompt || '',
      provider: (input.provider || 'auto') as SelectableProvider,
      model: input.model || '',
      agentMode: Boolean(input.agentMode),
      workspacePath: input.workspacePath || '',
      createdAt: input.createdAt || now,
      updatedAt: input.updatedAt || now,
    };
    this.db.run(
      `INSERT OR REPLACE INTO conversations
       (id, title, folder, pinned, system_prompt, provider, model, agent_mode, workspace_path, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        conv.id,
        conv.title,
        conv.folder || '',
        conv.pinned ? 1 : 0,
        conv.systemPrompt || '',
        conv.provider,
        conv.model,
        conv.agentMode ? 1 : 0,
        conv.workspacePath || '',
        conv.createdAt,
        conv.updatedAt,
      ]
    );
    this.flush();
    return conv;
  }

  updateConversation(id: string, patch: Partial<ConversationRecord>): ConversationRecord {
    const existing = this.getConversation(id);
    if (!existing) throw new Error('Conversation not found');
    const updated: ConversationRecord = {
      ...existing,
      ...patch,
      id,
      updatedAt: Date.now(),
    };
    return this.createConversation(updated);
  }

  deleteConversation(id: string): void {
    this.db.run('DELETE FROM messages WHERE conversation_id = ?', [id]);
    this.db.run('DELETE FROM conversations WHERE id = ?', [id]);
    this.flush();
  }

  deleteMessage(id: string): void {
    this.db.run('DELETE FROM messages WHERE id = ?', [id]);
    this.flush();
  }

  deleteMessagesFrom(conversationId: string, createdAtInclusive: number): void {
    this.db.run('DELETE FROM messages WHERE conversation_id = ? AND created_at >= ?', [
      conversationId,
      createdAtInclusive,
    ]);
    this.flush();
  }

  listMessages(conversationId: string): ChatMessageRecord[] {
    const stmt = this.db.prepare('SELECT * FROM messages WHERE conversation_id = ? ORDER BY created_at ASC');
    stmt.bind([conversationId]);
    const list: ChatMessageRecord[] = [];
    while (stmt.step()) {
      list.push(this.rowToMessage(stmt.getAsObject() as Record<string, unknown>));
    }
    stmt.free();
    return list;
  }

  listAllMessages(): ChatMessageRecord[] {
    const stmt = this.db.prepare('SELECT * FROM messages ORDER BY created_at ASC');
    const list: ChatMessageRecord[] = [];
    while (stmt.step()) {
      list.push(this.rowToMessage(stmt.getAsObject() as Record<string, unknown>));
    }
    stmt.free();
    return list;
  }

  insertMessage(input: Omit<ChatMessageRecord, 'id' | 'createdAt'> & { id?: string; createdAt?: number }): ChatMessageRecord {
    const msg: ChatMessageRecord = {
      id: input.id || uid(),
      conversationId: input.conversationId,
      role: input.role,
      content: input.content,
      reasoning: input.reasoning,
      images: input.images,
      provider: input.provider,
      model: input.model,
      toolCalls: input.toolCalls,
      createdAt: input.createdAt || Date.now(),
    };

    this.db.run(
      `INSERT OR REPLACE INTO messages
       (id, conversation_id, role, content, reasoning, images_json, provider, model, tool_calls_json, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        msg.id,
        msg.conversationId,
        msg.role,
        msg.content,
        msg.reasoning ?? null,
        msg.images ? JSON.stringify(msg.images) : null,
        msg.provider ?? null,
        msg.model ?? null,
        msg.toolCalls ? JSON.stringify(msg.toolCalls) : null,
        msg.createdAt,
      ]
    );
    this.db.run('UPDATE conversations SET updated_at = ? WHERE id = ?', [Date.now(), msg.conversationId]);
    this.flush();
    return msg;
  }

  updateMessage(
    id: string,
    patch: Partial<Pick<ChatMessageRecord, 'content' | 'reasoning' | 'provider' | 'model' | 'toolCalls'>>
  ): void {
    const stmt = this.db.prepare('SELECT * FROM messages WHERE id = ?');
    stmt.bind([id]);
    const row = stmt.step() ? this.rowToMessage(stmt.getAsObject() as Record<string, unknown>) : null;
    stmt.free();
    if (!row) return;
    this.insertMessage({
      ...row,
      ...patch,
      id,
      createdAt: row.createdAt,
    });
  }

  listWebAccounts(): WebAccountProfile[] {
    const stmt = this.db.prepare('SELECT * FROM web_accounts ORDER BY sort_order ASC, label ASC');
    const out: WebAccountProfile[] = [];
    while (stmt.step()) {
      const r = stmt.getAsObject() as Record<string, unknown>;
      out.push({
        id: String(r.id),
        service: String(r.service) as WebAccountProfile['service'],
        label: String(r.label),
        url: String(r.url),
        partition: String(r.partition),
        usePhoneProxy: Number(r.use_phone_proxy) === 1,
        domBridgeEnabled: Number(r.dom_bridge_enabled) === 1,
      });
    }
    stmt.free();
    return out;
  }

  saveWebAccount(profile: WebAccountProfile, order = 50): WebAccountProfile[] {
    this.db.run(
      `INSERT OR REPLACE INTO web_accounts
       (id, service, label, url, partition, use_phone_proxy, dom_bridge_enabled, sort_order)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        profile.id,
        profile.service,
        profile.label,
        profile.url,
        profile.partition,
        profile.usePhoneProxy ? 1 : 0,
        profile.domBridgeEnabled ? 1 : 0,
        order,
      ]
    );
    this.flush();
    return this.listWebAccounts();
  }

  deleteWebAccount(id: string): WebAccountProfile[] {
    this.db.run('DELETE FROM web_accounts WHERE id = ?', [id]);
    this.flush();
    return this.listWebAccounts();
  }

  private rowToConversation(r: Record<string, unknown>): ConversationRecord {
    return {
      id: String(r.id),
      title: String(r.title),
      folder: r.folder ? String(r.folder) : undefined,
      pinned: Number(r.pinned) === 1,
      systemPrompt: r.system_prompt ? String(r.system_prompt) : '',
      provider: String(r.provider) as SelectableProvider,
      model: String(r.model || ''),
      agentMode: Number(r.agent_mode) === 1,
      workspacePath: r.workspace_path ? String(r.workspace_path) : '',
      createdAt: Number(r.created_at),
      updatedAt: Number(r.updated_at),
    };
  }

  private rowToMessage(r: Record<string, unknown>): ChatMessageRecord {
    let images: ImageAttachment[] | undefined;
    let toolCalls: ToolCallRecord[] | undefined;
    if (typeof r.images_json === 'string' && r.images_json) {
      try {
        images = JSON.parse(r.images_json) as ImageAttachment[];
      } catch {
        images = undefined;
      }
    }
    if (typeof r.tool_calls_json === 'string' && r.tool_calls_json) {
      try {
        toolCalls = JSON.parse(r.tool_calls_json) as ToolCallRecord[];
      } catch {
        toolCalls = undefined;
      }
    }
    return {
      id: String(r.id),
      conversationId: String(r.conversation_id),
      role: String(r.role) as ChatMessageRecord['role'],
      content: String(r.content || ''),
      reasoning: typeof r.reasoning === 'string' ? r.reasoning : undefined,
      images,
      provider: typeof r.provider === 'string' ? r.provider : undefined,
      model: typeof r.model === 'string' ? r.model : undefined,
      toolCalls,
      createdAt: Number(r.created_at),
    };
  }
}
