import { safeStorage } from 'electron';
import { PROVIDER_ORDER, type ProviderCredentialsSource, type ProviderId } from '@aether/ai-core';
import type { AetherDatabase } from './db';

export class SecretVault implements ProviderCredentialsSource {
  constructor(private readonly db: AetherDatabase) {}

  private encrypt(plain: string): string {
    if (!plain) return '';
    if (safeStorage.isEncryptionAvailable()) {
      return `enc:${safeStorage.encryptString(plain).toString('base64')}`;
    }
    return `plain:${Buffer.from(plain, 'utf8').toString('base64')}`;
  }

  private decrypt(stored: string | null): string {
    if (!stored) return '';
    if (stored.startsWith('enc:')) {
      try {
        if (safeStorage.isEncryptionAvailable()) {
          return safeStorage.decryptString(Buffer.from(stored.slice(4), 'base64'));
        }
      } catch {
        return '';
      }
    }
    if (stored.startsWith('plain:')) {
      return Buffer.from(stored.slice(6), 'base64').toString('utf8');
    }
    return stored;
  }

  getRawKeys(provider: ProviderId): string {
    return this.decrypt(this.db.getSetting(`secret.key.${provider}`));
  }

  setRawKeys(provider: ProviderId, raw: string): void {
    const clean = raw.trim();
    if (!clean) {
      this.db.deleteSetting(`secret.key.${provider}`);
    } else {
      this.db.setSetting(`secret.key.${provider}`, this.encrypt(clean));
    }
  }

  getCustomBaseURL(): string {
    return this.db.getSetting('custom.baseURL') || '';
  }

  getCustomDefaultModel(): string {
    return this.db.getSetting('custom.defaultModel') || '';
  }

  setCustomEndpoint(baseURL: string, defaultModel: string): void {
    this.db.setSetting('custom.baseURL', baseURL.trim());
    this.db.setSetting('custom.defaultModel', defaultModel.trim());
  }

  exportAllKeys(): Record<string, string> {
    const map: Record<string, string> = {};
    for (const p of PROVIDER_ORDER) {
      const val = this.getRawKeys(p);
      if (val) map[p] = val;
    }
    return map;
  }
}
