import type React from 'react';
import type { AetherDesktopAPI } from './desktopTypes.js';

declare global {
  interface Window {
    aetherDesktop?: AetherDesktopAPI;
  }

  namespace JSX {
    interface IntrinsicElements {
      webview: React.DetailedHTMLProps<
        React.HTMLAttributes<HTMLElement> & {
          src?: string;
          partition?: string;
          allowpopups?: string;
          webpreferences?: string;
          useragent?: string;
        },
        HTMLElement
      >;
    }
  }
}

export {};
