import fs from 'node:fs';
import path from 'node:path';
import { exec } from 'node:child_process';
import { BrowserWindow } from 'electron';
import type { FileRollbackSnapshot, ToolDefinition } from '@aether/ai-core';

export const BUILTIN_AGENT_TOOLS: ToolDefinition[] = [
  {
    type: 'function',
    function: {
      name: 'list_files',
      description: 'List files and directories inside the workspace folder.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string', description: 'Subfolder relative to workspace root (default ".")' },
        },
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'read_file',
      description: 'Read a UTF-8 text file inside the workspace.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string', description: 'File path relative to workspace root' },
        },
        required: ['relativePath'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'search_files',
      description: 'Search text substring across files in the workspace.',
      parameters: {
        type: 'object',
        properties: {
          query: { type: 'string', description: 'Text to search for (case-insensitive)' },
        },
        required: ['query'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'write_file',
      description: 'Create or overwrite a file in the workspace.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string', description: 'Target file path relative to workspace root' },
          content: { type: 'string', description: 'Full new contents of the file' },
        },
        required: ['relativePath', 'content'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'edit_file',
      description: 'Replace an exact text target in a workspace file.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string' },
          target: { type: 'string', description: 'Exact existing text to replace' },
          replacement: { type: 'string', description: 'New replacement text' },
        },
        required: ['relativePath', 'target', 'replacement'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'delete_file',
      description: 'Delete a single file inside the workspace.',
      parameters: {
        type: 'object',
        properties: {
          relativePath: { type: 'string', description: 'File path relative to workspace root' },
        },
        required: ['relativePath'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'run_command',
      description: 'Execute a shell command inside the workspace directory.',
      parameters: {
        type: 'object',
        properties: {
          command: { type: 'string', description: 'Command string to run' },
        },
        required: ['command'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'fetch_web_page',
      description: 'Fetch a public web URL (HTTP/HTTPS) and extract readable text for documentation or research.',
      parameters: {
        type: 'object',
        properties: {
          url: { type: 'string', description: 'Full http:// or https:// URL to fetch' },
        },
        required: ['url'],
      },
    },
  },
  {
    type: 'function',
    function: {
      name: 'browse_page',
      description: 'Open a public URL in an embedded headless browser to read JS-rendered page content, title, and links.',
      parameters: {
        type: 'object',
        properties: {
          url: { type: 'string', description: 'Full http:// or https:// URL to render and inspect' },
        },
        required: ['url'],
      },
    },
  },
];

export const READ_ONLY_TOOLS = new Set([
  'list_files',
  'read_file',
  'search_files',
  'fetch_web_page',
  'browse_page',
]);

export function getEnabledBuiltinTools(enabledMap?: Record<string, boolean>): ToolDefinition[] {
  if (!enabledMap) return BUILTIN_AGENT_TOOLS;
  return BUILTIN_AGENT_TOOLS.filter((t) => enabledMap[t.function.name] !== false);
}

export function resolveSafePath(workspaceRoot: string, rel: string): string {
  const root = path.resolve(workspaceRoot);
  const full = path.resolve(root, rel || '.');
  if (full !== root && !full.startsWith(root + path.sep)) {
    throw new Error(`Доступ за пределы workspace запрещён: ${rel}`);
  }
  return full;
}

export function captureRollbackSnapshot(
  toolName: string,
  args: Record<string, unknown>,
  workspaceRoot: string
): FileRollbackSnapshot | undefined {
  if (!workspaceRoot || !['write_file', 'edit_file', 'delete_file'].includes(toolName)) {
    return undefined;
  }
  const rel = String(args.relativePath || '').trim();
  if (!rel) return undefined;
  try {
    const full = resolveSafePath(workspaceRoot, rel);
    if (fs.existsSync(full) && fs.statSync(full).isFile()) {
      const prev = fs.readFileSync(full, 'utf8');
      if (prev.length <= 250_000) {
        return { relativePath: rel, existed: true, previousContent: prev };
      }
      return undefined;
    }
    return { relativePath: rel, existed: false, previousContent: '' };
  } catch {
    return undefined;
  }
}

export function applyRollbackSnapshot(workspaceRoot: string, snap: FileRollbackSnapshot): string {
  if (!workspaceRoot) throw new Error('Не выбрана рабочая папка');
  const full = resolveSafePath(workspaceRoot, snap.relativePath);
  if (snap.existed) {
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, snap.previousContent, 'utf8');
    return `Восстановлен файл: ${snap.relativePath}`;
  }
  if (fs.existsSync(full)) {
    fs.unlinkSync(full);
  }
  return `Удалён созданный файл: ${snap.relativePath}`;
}

export function buildDiffPreview(toolName: string, args: Record<string, unknown>, workspaceRoot: string): string | undefined {
  try {
    if (toolName === 'edit_file') {
      const target = String(args.target || '');
      const replacement = String(args.replacement || '');
      const rel = String(args.relativePath || '');
      const minus = target.split('\n').map((l) => `- ${l}`).join('\n');
      const plus = replacement.split('\n').map((l) => `+ ${l}`).join('\n');
      return `--- ${rel}\n+++ ${rel}\n${minus}\n${plus}`;
    }
    if (toolName === 'write_file') {
      const rel = String(args.relativePath || '');
      const nextContent = String(args.content || '');
      const full = resolveSafePath(workspaceRoot, rel);
      const existed = fs.existsSync(full);
      const lines = nextContent.split('\n').slice(0, 40).map((l) => `+ ${l}`).join('\n');
      return `${existed ? 'Overwrite' : 'Create'} ${rel}\n${lines}${nextContent.split('\n').length > 40 ? '\n... (обрезано в превью)' : ''}`;
    }
    if (toolName === 'delete_file') {
      return `DELETE ${String(args.relativePath || '')}`;
    }
    if (toolName === 'run_command') {
      return `$ ${String(args.command || '')}\n(cwd: ${workspaceRoot || 'home'})`;
    }
    if (toolName === 'fetch_web_page' || toolName === 'browse_page') {
      return `OPEN ${String(args.url || '')}`;
    }
  } catch {
    return undefined;
  }
  return undefined;
}

function htmlToPlainText(html: string): string {
  return html
    .replace(/<script[\s\S]*?<\/script>/gi, ' ')
    .replace(/<style[\s\S]*?<\/style>/gi, ' ')
    .replace(/<[^>]+>/g, ' ')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/\s+/g, ' ')
    .trim();
}

async function runHeadlessBrowse(rawUrl: string): Promise<string> {
  if (!/^https?:\/\//i.test(rawUrl)) {
    throw new Error('URL должен начинаться с http:// или https://');
  }

  const win = new BrowserWindow({
    width: 1200,
    height: 820,
    show: false,
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
    },
  });

  try {
    await Promise.race([
      win.loadURL(rawUrl),
      new Promise((_, reject) => setTimeout(() => reject(new Error('Timeout loading page (20s)')), 20_000)),
    ]);
    await new Promise((r) => setTimeout(r, 900));

    const result = (await win.webContents.executeJavaScript(`(() => {
      const title = document.title || '';
      const text = (document.body?.innerText || '').replace(/\\s+/g, ' ').trim();
      const lower = text.toLowerCase();
      const hasCaptcha = Boolean(
        document.querySelector('iframe[src*="turnstile"], iframe[src*="recaptcha"], iframe[src*="hcaptcha"]') ||
        lower.includes('verify you are human')
      );
      if (hasCaptcha) return { blocked: true, title, text: '', links: [] };
      const links = Array.from(document.querySelectorAll('a[href]'))
        .slice(0, 15)
        .map(a => ({ text: (a.innerText || '').trim().slice(0, 60), href: a.href }))
        .filter(x => x.text && x.href.startsWith('http'));
      return { blocked: false, title, text: text.slice(0, 20000), links };
    })()`)) as {
      blocked: boolean;
      title: string;
      text: string;
      links: Array<{ text: string; href: string }>;
    };

    if (result.blocked) {
      return `Страница защищена антибот-проверкой (CAPTCHA): ${rawUrl}. Агент не обходит проверки безопасности.`;
    }

    const linkLines = result.links.map((l) => `- ${l.text}: ${l.href}`).join('\n');
    return `Title: ${result.title}\nURL: ${rawUrl}\n\n${result.text}${linkLines ? `\n\nLinks:\n${linkLines}` : ''}`;
  } finally {
    if (!win.isDestroyed()) win.destroy();
  }
}

export async function executeBuiltinTool(
  toolName: string,
  args: Record<string, unknown>,
  workspaceRoot: string
): Promise<string> {
  if (toolName === 'fetch_web_page') {
    const rawUrl = String(args.url || '').trim();
    if (!/^https?:\/\//i.test(rawUrl)) {
      throw new Error('URL должен начинаться с http:// или https://');
    }
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 18_000);
    try {
      const res = await fetch(rawUrl, {
        signal: ctrl.signal,
        headers: { 'User-Agent': 'Aether-Agent/2.0' },
      });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const ctype = res.headers.get('content-type') || '';
      const text = await res.text();
      const cleaned = ctype.includes('html') ? htmlToPlainText(text) : text;
      return cleaned.length > 24_000 ? `${cleaned.slice(0, 24_000)}\n... [truncated]` : cleaned || '(пустая страница)';
    } finally {
      clearTimeout(timer);
    }
  }

  if (toolName === 'browse_page') {
    return await runHeadlessBrowse(String(args.url || '').trim());
  }

  if (!workspaceRoot) {
    throw new Error('Не выбрана рабочая папка (Workspace). Выберите папку проекта в верхней панели.');
  }

  switch (toolName) {
    case 'list_files': {
      const target = resolveSafePath(workspaceRoot, String(args.relativePath || '.'));
      const entries = fs.readdirSync(target, { withFileTypes: true }).slice(0, 200);
      return entries.map((e) => `${e.isDirectory() ? '[DIR] ' : '      '}${e.name}`).join('\n') || '(пусто)';
    }

    case 'read_file': {
      const target = resolveSafePath(workspaceRoot, String(args.relativePath || ''));
      const raw = fs.readFileSync(target, 'utf8');
      return raw.length > 40_000 ? `${raw.slice(0, 40_000)}\n... [truncated]` : raw;
    }

    case 'search_files': {
      const query = String(args.query || '').toLowerCase();
      if (!query) return 'Пустой поисковый запрос.';
      const hits: string[] = [];
      const walk = (dir: string, depth: number) => {
        if (depth > 5 || hits.length >= 60) return;
        for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
          if (['node_modules', '.git', 'dist', 'build', 'release'].includes(entry.name)) continue;
          const full = path.join(dir, entry.name);
          if (entry.isDirectory()) {
            walk(full, depth + 1);
          } else {
            const stat = fs.statSync(full);
            if (stat.size > 300_000) continue;
            const text = fs.readFileSync(full, 'utf8');
            const lines = text.split(/\r?\n/);
            lines.forEach((line, idx) => {
              if (hits.length < 60 && line.toLowerCase().includes(query)) {
                hits.push(`${path.relative(workspaceRoot, full)}:${idx + 1}: ${line.trim().slice(0, 140)}`);
              }
            });
          }
        }
      };
      walk(path.resolve(workspaceRoot), 0);
      return hits.length > 0 ? hits.join('\n') : 'Совпадений не найдено.';
    }

    case 'write_file': {
      const target = resolveSafePath(workspaceRoot, String(args.relativePath || ''));
      const content = String(args.content ?? '');
      fs.mkdirSync(path.dirname(target), { recursive: true });
      fs.writeFileSync(target, content, 'utf8');
      return `Файл записан: ${args.relativePath} (${content.length} симв.)`;
    }

    case 'edit_file': {
      const targetPath = resolveSafePath(workspaceRoot, String(args.relativePath || ''));
      const targetText = String(args.target ?? '');
      const replacement = String(args.replacement ?? '');
      const existing = fs.readFileSync(targetPath, 'utf8');
      if (!existing.includes(targetText)) {
        throw new Error(`Фрагмент target не найден в файле ${args.relativePath}`);
      }
      const next = existing.split(targetText).join(replacement);
      fs.writeFileSync(targetPath, next, 'utf8');
      return `Файл обновлён: ${args.relativePath}`;
    }

    case 'delete_file': {
      const targetPath = resolveSafePath(workspaceRoot, String(args.relativePath || ''));
      if (!fs.existsSync(targetPath)) {
        return `Файл не найден: ${args.relativePath}`;
      }
      const stat = fs.statSync(targetPath);
      if (stat.isDirectory()) {
        throw new Error('delete_file удаляет только файлы, не папки.');
      }
      fs.unlinkSync(targetPath);
      return `Файл удалён: ${args.relativePath}`;
    }

    case 'run_command': {
      const cmd = String(args.command || '').trim();
      if (!cmd) throw new Error('Пустая команда.');
      return await new Promise<string>((resolve) => {
        exec(cmd, { cwd: workspaceRoot, timeout: 45_000, maxBuffer: 2 * 1024 * 1024 }, (err, stdout, stderr) => {
          const combined = [stdout, stderr].filter(Boolean).join('\n').trim();
          if (err) {
            resolve(`Exit code ${err.code ?? 1}:\n${combined || err.message}`);
          } else {
            resolve(combined || '(команда завершилась успешно, вывод пуст)');
          }
        });
      });
    }

    default:
      throw new Error(`Неизвестный встроенный инструмент: ${toolName}`);
  }
}
