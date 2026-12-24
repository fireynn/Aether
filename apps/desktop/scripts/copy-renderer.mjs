import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const desktopDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const uiHtml = path.resolve(desktopDir, '..', '..', 'packages', 'ui', 'dist', 'index.html');
const destHtml = path.join(desktopDir, 'renderer', 'index.html');

if (!fs.existsSync(uiHtml)) {
  console.error(`Renderer bundle not found: ${uiHtml}. Run npm run build:ui first.`);
  process.exit(1);
}

fs.mkdirSync(path.dirname(destHtml), { recursive: true });
fs.copyFileSync(uiHtml, destHtml);
console.log(`Copied renderer -> ${destHtml}`);
