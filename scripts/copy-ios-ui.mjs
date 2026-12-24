import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const src = path.join(root, 'packages', 'ui', 'dist', 'index.html');
const dst = path.join(root, 'apps', 'ios', 'Resources', 'webui.html');

if (!fs.existsSync(src)) {
  console.error(`Built UI not found at: ${src}`);
  process.exit(1);
}

fs.mkdirSync(path.dirname(dst), { recursive: true });
fs.copyFileSync(src, dst);
const kb = Math.round(fs.statSync(dst).size / 1024);
console.log(`Copied single-file Antigravity UI -> apps/ios/Resources/webui.html (${kb} KB)`);
