import { session } from 'electron';
import { Bonjour } from 'bonjour-service';
import type { ChatMessageRecord, ConversationRecord, ProviderId } from '@aether/ai-core';
import type { AetherDatabase } from './db';
import type { SecretVault } from './secrets';

export interface DiscoveredDevice {
  name: string;
  host: string;
  port: number;
}

export interface PhoneGatewayState {
  enabled: boolean;
  connected: boolean;
  host: string;
  apiPort: number;
  proxyPort: number;
  discoveredDevices: DiscoveredDevice[];
  pin: string;
}

export class PhoneBridge {
  private bonjour: Bonjour | null = null;
  private state: PhoneGatewayState = {
    enabled: false,
    connected: false,
    host: '172.20.10.1',
    apiPort: 8080,
    proxyPort: 8081,
    discoveredDevices: [],
    pin: '',
  };
  private listeners = new Set<(st: PhoneGatewayState) => void>();

  constructor(
    private readonly db: AetherDatabase,
    private readonly vault: SecretVault
  ) {
    this.state.enabled = db.getSetting('phone.enabled') === '1';
    this.state.host = db.getSetting('phone.host') || '172.20.10.1';
    this.state.apiPort = Number(db.getSetting('phone.apiPort') || 8080);
    this.state.proxyPort = Number(db.getSetting('phone.proxyPort') || 8081);
    this.state.pin = db.getSetting('phone.pin') || '';
  }

  getStatus(): PhoneGatewayState {
    return { ...this.state, discoveredDevices: [...this.state.discoveredDevices] };
  }

  onChange(fn: (st: PhoneGatewayState) => void): () => void {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private emit(): void {
    const snap = this.getStatus();
    for (const fn of this.listeners) fn(snap);
  }

  startDiscovery(): void {
    try {
      this.bonjour?.destroy();
      this.bonjour = new Bonjour();
      for (const serviceType of ['aether', 'solver']) {
        this.bonjour.find({ type: serviceType }, (svc) => {
          const refAddr = (svc as unknown as { referer?: { address?: string } }).referer?.address;
          const ipv4 = (svc.addresses || []).find((a) => /^\d+\.\d+\.\d+\.\d+$/.test(a)) || refAddr;
          if (!ipv4) return;
          const entry: DiscoveredDevice = {
            name: svc.name || 'iPhone Aether',
            host: ipv4,
            port: svc.port || 8080,
          };
          const exists = this.state.discoveredDevices.some((d) => d.host === entry.host && d.port === entry.port);
          if (!exists) {
            this.state.discoveredDevices.push(entry);
            this.emit();
          }
        });
      }
    } catch {
      // mDNS optional when firewall restricts UDP 5353
    }
    void this.checkHealth();
  }

  stop(): void {
    this.bonjour?.destroy();
    this.bonjour = null;
  }

  async checkHealth(): Promise<boolean> {
    try {
      const ctrl = new AbortController();
      const t = setTimeout(() => ctrl.abort(), 2500);
      const res = await fetch(`http://${this.state.host}:${this.state.apiPort}/health`, { signal: ctrl.signal });
      clearTimeout(t);
      const ok = res.ok;
      if (this.state.connected !== ok) {
        this.state.connected = ok;
        this.emit();
      }
      return ok;
    } catch {
      if (this.state.connected) {
        this.state.connected = false;
        this.emit();
      }
      return false;
    }
  }

  async configure(patch: {
    enabled: boolean;
    host?: string;
    apiPort?: number;
    proxyPort?: number;
    pin?: string;
  }): Promise<PhoneGatewayState> {
    this.state.enabled = patch.enabled;
    if (patch.host !== undefined) this.state.host = patch.host.trim() || '172.20.10.1';
    if (patch.apiPort !== undefined) this.state.apiPort = patch.apiPort || 8080;
    if (patch.proxyPort !== undefined) this.state.proxyPort = patch.proxyPort || 8081;
    if (patch.pin !== undefined) this.state.pin = patch.pin.trim();

    this.db.setSetting('phone.enabled', this.state.enabled ? '1' : '0');
    this.db.setSetting('phone.host', this.state.host);
    this.db.setSetting('phone.apiPort', String(this.state.apiPort));
    this.db.setSetting('phone.proxyPort', String(this.state.proxyPort));
    this.db.setSetting('phone.pin', this.state.pin);

    await this.checkHealth();

    // Update all saved web account sessions with new proxy settings
    for (const acc of this.db.listWebAccounts()) {
      await this.applyPartitionProxy(acc.partition, acc.usePhoneProxy);
    }

    this.emit();
    return this.getStatus();
  }

  async applyPartitionProxy(partition: string, accountWantsProxy: boolean): Promise<void> {
    const ses = session.fromPartition(partition);
    if (this.state.enabled && accountWantsProxy) {
      await ses.setProxy({
        proxyRules: `http=${this.state.host}:${this.state.proxyPort};https=${this.state.host}:${this.state.proxyPort}`,
        proxyBypassRules: `${this.state.host},localhost,127.0.0.1`,
      });
    } else {
      await ses.setProxy({ mode: 'system' });
    }
  }

  authHeaders(): Record<string, string> {
    const h: Record<string, string> = {};
    if (this.state.pin) h['X-Aether-Pin'] = this.state.pin;
    return h;
  }

  getApiBaseUrl(): string {
    return `http://${this.state.host}:${this.state.apiPort}`;
  }

  async syncWithPhone(direction: 'push' | 'pull' | 'both'): Promise<{ ok: boolean; message: string }> {
    const base = this.getApiBaseUrl();
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      ...this.authHeaders(),
    };

    try {
      let remoteData: {
        keys?: Record<string, string>;
        customBaseURL?: string;
        customDefaultModel?: string;
        conversations?: ConversationRecord[];
        messages?: ChatMessageRecord[];
      } = {};

      if (direction === 'push' || direction === 'both') {
        const localPayload = {
          exportedAt: Date.now(),
          keys: this.vault.exportAllKeys(),
          customBaseURL: this.vault.getCustomBaseURL(),
          customDefaultModel: this.vault.getCustomDefaultModel(),
          conversations: this.db.listConversations(),
          messages: this.db.listAllMessages().map((m) => ({ ...m, images: undefined })),
        };
        const res = await fetch(`${base}/sync`, {
          method: 'POST',
          headers,
          body: JSON.stringify(localPayload),
        });
        if (!res.ok) throw new Error(`HTTP ${res.status}: ${await res.text()}`);
        remoteData = (await res.json()) as typeof remoteData;
      } else {
        const res = await fetch(`${base}/sync`, { method: 'GET', headers });
        if (!res.ok) throw new Error(`HTTP ${res.status}: ${await res.text()}`);
        remoteData = (await res.json()) as typeof remoteData;
      }

      if (direction === 'pull' || direction === 'both') {
        if (remoteData.keys) {
          for (const [pid, rawKey] of Object.entries(remoteData.keys)) {
            if (rawKey.trim()) {
              this.vault.setRawKeys(pid as ProviderId, rawKey);
            }
          }
        }
        if (remoteData.customBaseURL) {
          this.vault.setCustomEndpoint(remoteData.customBaseURL, remoteData.customDefaultModel || '');
        }
        for (const c of remoteData.conversations || []) {
          if (c && c.id && !this.db.getConversation(c.id)) {
            this.db.createConversation(c);
          }
        }
        for (const m of remoteData.messages || []) {
          if (m && m.id && m.conversationId) {
            this.db.insertMessage(m);
          }
        }
      }

      this.state.connected = true;
      this.emit();
      return { ok: true, message: 'LAN Sync выполнен успешно!' };
    } catch (err) {
      return {
        ok: false,
        message: `Не удалось синхронизироваться с ${base}: ${err instanceof Error ? err.message : String(err)}`,
      };
    }
  }
}
