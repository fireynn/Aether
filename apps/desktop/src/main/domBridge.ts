import type { WebAccountProfile } from '@aether/ai-core';

/**
 * Generates an optional experimental DOM-bridge script for injecting a prompt into
 * an already logged-in web subscription tab (Gemini Pro, ChatGPT, Claude, DeepSeek, etc.).
 * Always returns { ok, message } so the UI gracefully falls back to clipboard Ctrl+V if site DOM changes.
 */
export function buildDomInjectScript(service: WebAccountProfile['service'], text: string): string {
  const serialized = JSON.stringify(text);
  const serviceKey = JSON.stringify(service);

  return `(() => {
    const text = ${serialized};
    const service = ${serviceKey};
    const selectorsByService = {
      gemini: ['rich-textarea div[contenteditable="true"]', 'div.ql-editor[contenteditable="true"]', 'div[contenteditable="true"]'],
      chatgpt: ['#prompt-textarea', 'div.ProseMirror[contenteditable="true"]', 'textarea'],
      claude: ['div.ProseMirror[contenteditable="true"]', 'div[contenteditable="true"]'],
      deepseek: ['textarea#chat-input', 'textarea'],
      mistral: ['textarea', 'div[contenteditable="true"]'],
      qwen: ['textarea', 'div[contenteditable="true"]'],
      perplexity: ['textarea', 'div[contenteditable="true"]'],
      custom: ['textarea', 'div[contenteditable="true"]']
    };

    const candidates = selectorsByService[service] || ['textarea', 'div[contenteditable="true"]'];
    let target = null;
    for (const sel of candidates) {
      const el = document.querySelector(sel);
      if (el) { target = el; break; }
    }

    if (!target) {
      return { ok: false, message: 'Поле ввода не найдено на странице' };
    }

    target.focus();
    if (target.tagName === 'TEXTAREA' || target.tagName === 'INPUT') {
      const proto = Object.getOwnPropertyDescriptor(window.HTMLTextAreaElement.prototype, 'value');
      if (proto && proto.set) proto.set.call(target, text);
      else target.value = text;
      target.dispatchEvent(new Event('input', { bubbles: true }));
    } else {
      document.execCommand('selectAll', false);
      document.execCommand('insertText', false, text);
      target.dispatchEvent(new InputEvent('input', { bubbles: true, data: text }));
    }

    setTimeout(() => {
      const sendButtons = [
        'button[data-testid="send-button"]',
        'button[aria-label*="Send"]',
        'button[aria-label*="Отправить"]',
        'button.send-button',
        'button[type="submit"]'
      ];
      for (const s of sendButtons) {
        const btn = document.querySelector(s);
        if (btn && !btn.disabled) {
          btn.click();
          return;
        }
      }
      target.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, bubbles: true }));
    }, 120);

    return { ok: true, message: 'OK' };
  })();`;
}

export function buildDomCaptureScript(service: WebAccountProfile['service']): string {
  const serviceKey = JSON.stringify(service);
  return `(() => {
    const service = ${serviceKey};
    const selectorsByService = {
      gemini: ['model-response .markdown', 'message-content', '.response-content'],
      chatgpt: ['[data-message-author-role="assistant"]', '.markdown'],
      claude: ['[data-is-streaming] .font-claude-message', '.font-claude-message', 'article'],
      deepseek: ['.ds-markdown', '.markdown-body'],
      mistral: ['.prose', 'article'],
      qwen: ['.markdown-body', '.prose'],
      perplexity: ['.prose', 'article'],
      custom: ['.markdown', '.prose', 'article']
    };
    const sels = selectorsByService[service] || ['.markdown', '.prose'];
    for (const sel of sels) {
      const nodes = document.querySelectorAll(sel);
      if (nodes.length > 0) {
        const last = nodes[nodes.length - 1];
        const txt = (last.innerText || last.textContent || '').trim();
        if (txt) return txt;
      }
    }
    return '';
  })();`;
}
