import { marked } from 'marked';
import hljs from 'highlight.js/lib/common';
import katex from 'katex';
import mermaid from 'mermaid';

let mermaidInitialized = false;

export function ensureMermaidInit(): void {
  if (mermaidInitialized) return;
  mermaidInitialized = true;
  try {
    mermaid.initialize({
      startOnLoad: false,
      theme: 'dark',
      securityLevel: 'strict',
      fontFamily: 'Inter, -apple-system, BlinkMacSystemFont, sans-serif',
    });
  } catch {
    // ignore
  }
}

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

// Sanitize raw HTML tags/handlers from model output while keeping safe KaTeX/hljs/marked markup
function sanitizeHtmlOutput(html: string): string {
  return html
    .replace(/<script[\s\S]*?<\/script>/gi, '')
    .replace(/<iframe[\s\S]*?<\/iframe>/gi, '')
    .replace(/<object[\s\S]*?<\/object>/gi, '')
    .replace(/<embed[^>]*>/gi, '')
    .replace(/\son[a-z]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)/gi, '')
    .replace(/(href|src)\s*=\s*(['"])\s*javascript:[^'"]*\2/gi, '$1="#"');
}

function renderLatexExpressions(source: string): string {
  const codeBlocks: string[] = [];
  let text = source.replace(/```[\s\S]*?```|`[^`\n]+`/g, (match) => {
    const idx = codeBlocks.length;
    codeBlocks.push(match);
    return `@@CODE_BLOCK_${idx}@@`;
  });

  // Display math: $$...$$ or \[...\]
  text = text.replace(/\$\$([\s\S]+?)\$\$|\\\[([\s\S]+?)\\\]/g, (_, a: string, b: string) => {
    const expr = (a ?? b ?? '').trim();
    try {
      return `<div class="aether-math-display">${katex.renderToString(expr, { displayMode: true, throwOnError: false })}</div>`;
    } catch {
      return `<code>${escapeHtml(expr)}</code>`;
    }
  });

  // Inline math: \(...\) or $...$ (tightened so currency like "$100 and $200" is NOT turned into math!)
  text = text.replace(
    /\\\((.+?)\\\)|(?<![\\\w$])\$(?!\s)(?!\d+(?:[.,]\d+)?(?:\s|$))([^$\n]+?)(?<!\s)\$(?!\d)/g,
    (_, a: string, b: string) => {
      const expr = (a ?? b ?? '').trim();
      if (!expr) return '';
      // Require at least one math symbol/letter if matched via $...$ to avoid accidental currency spans
      if (b && !/[\\^_={}()+\-*/<>a-zA-Z]/.test(expr)) {
        return `$${b}$`;
      }
      try {
        return katex.renderToString(expr, { displayMode: false, throwOnError: false });
      } catch {
        return `<code>${escapeHtml(expr)}</code>`;
      }
    }
  );

  return text.replace(/@@CODE_BLOCK_(\d+)@@/g, (_, idxStr: string) => codeBlocks[Number(idxStr)] ?? '');
}

const renderer = new marked.Renderer();

renderer.code = (code: string, infostring?: string) => {
  const lang = (infostring || '').trim().split(/\s+/)[0]?.toLowerCase() || '';
  if (lang === 'mermaid') {
    const encoded = encodeURIComponent(code);
    return `<div class="aether-mermaid-wrap" data-mermaid="${encoded}"><pre class="aether-mermaid-fallback">${escapeHtml(code)}</pre></div>`;
  }

  let highlighted: string;
  if (lang && hljs.getLanguage(lang)) {
    highlighted = hljs.highlight(code, { language: lang }).value;
  } else {
    highlighted = hljs.highlightAuto(code).value;
  }

  const label = lang || 'code';
  const copyPayload = encodeURIComponent(code);
  const pdfBtn =
    lang === 'html'
      ? `<button type="button" class="aether-code-pdf" data-pdf="${copyPayload}">Скачать PDF</button>`
      : '';
  return `
    <div class="aether-code-block">
      <div class="aether-code-header">
        <span class="aether-code-lang">${escapeHtml(label)}</span>
        <div class="aether-code-actions">${pdfBtn}<button type="button" class="aether-code-copy" data-copy="${copyPayload}">Копировать</button></div>
      </div>
      <pre><code class="hljs">${highlighted}</code></pre>
    </div>
  `;
};

marked.setOptions({
  renderer,
  gfm: true,
  breaks: true,
});

export function renderMarkdownHtml(markdown: string): string {
  if (!markdown) return '';
  const withMath = renderLatexExpressions(markdown);
  const rawHtml = marked.parse(withMath, { async: false }) as string;
  return sanitizeHtmlOutput(rawHtml);
}

export async function hydrateMermaidBlocks(container: HTMLElement): Promise<void> {
  const nodes = container.querySelectorAll<HTMLElement>('.aether-mermaid-wrap[data-mermaid]');
  if (nodes.length === 0) return;
  ensureMermaidInit();

  for (let i = 0; i < nodes.length; i++) {
    const el = nodes[i];
    if (el.dataset.rendered === '1') continue;
    const raw = decodeURIComponent(el.dataset.mermaid || '');
    if (!raw.trim()) continue;
    try {
      const id = `aether_mmd_${Date.now()}_${i}_${Math.floor(Math.random() * 10000)}`;
      const { svg } = await mermaid.render(id, raw);
      el.innerHTML = svg;
      el.dataset.rendered = '1';
    } catch {
      el.dataset.rendered = 'err';
    }
  }
}
