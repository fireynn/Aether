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
      securityLevel: 'loose',
      fontFamily: 'Inter, -apple-system, BlinkMacSystemFont, sans-serif',
    });
  } catch {
    // ignore initialization error in restricted environments
  }
}

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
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

  // Inline math: $...$ or \(...\)
  text = text.replace(/\\\((.+?)\\\)|(?<!\$)\$([^$\n]+?)\$(?!\$)/g, (_, a: string, b: string) => {
    const expr = (a ?? b ?? '').trim();
    if (!expr) return '';
    try {
      return katex.renderToString(expr, { displayMode: false, throwOnError: false });
    } catch {
      return `<code>${escapeHtml(expr)}</code>`;
    }
  });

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
  return `
    <div class="aether-code-block">
      <div class="aether-code-header">
        <span class="aether-code-lang">${escapeHtml(label)}</span>
        <button type="button" class="aether-code-copy" data-copy="${copyPayload}">Копировать</button>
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
  return marked.parse(withMath, { async: false }) as string;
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
