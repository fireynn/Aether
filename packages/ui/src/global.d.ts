import type { AetherDesktopAPI } from './desktopTypes.js';

declare global {
  interface Window {
    aetherDesktop?: AetherDesktopAPI;
  }
}

export {};
