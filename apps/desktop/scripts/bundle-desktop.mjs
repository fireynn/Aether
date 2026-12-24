import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import esbuild from 'esbuild';

const require = createRequire(import.meta.url);
const desktopDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const uiHtml = path.resolve(desktopDir, '..', '..', 'packages', 'ui', 'dist', 'index.html');
const destHtml = path.join(desktopDir, 'renderer', 'index.html');
const outMainDir = path.join(desktopDir, 'dist-electron', 'main');

await esbuild.build({
  entryPoints: [path.join(desktopDir, 'src', 'main', 'index.ts')],
  outfile: path.join(outMainDir, 'index.js'),
  bundle: true,
  platform: 'node',
  format: 'cjs',
  target: 'node20',
  external: ['electron'],
  sourcemap: false,
});

await esbuild.build({
  entryPoints: [path.join(desktopDir, 'src', 'preload.ts')],
  outfile: path.join(desktopDir, 'dist-electron', 'preload.js'),
  bundle: true,
  platform: 'node',
  format: 'cjs',
  target: 'node20',
  external: ['electron'],
  sourcemap: false,
});

const wasmSrc = require.resolve('sql.js/dist/sql-wasm.wasm');
const wasmDst = path.join(outMainDir, 'sql-wasm.wasm');
fs.mkdirSync(outMainDir, { recursive: true });
fs.copyFileSync(wasmSrc, wasmDst);

if (!fs.existsSync(uiHtml)) {
  console.error(`Renderer bundle not found: ${uiHtml}. Run npm run build:ui first.`);
  process.exit(1);
}
fs.mkdirSync(path.dirname(destHtml), { recursive: true });
fs.copyFileSync(uiHtml, destHtml);

const iconSrc = path.join(desktopDir, 'build-assets', 'icon.png');
const iconDst = path.join(desktopDir, 'dist-electron', 'icon.png');
if (fs.existsSync(iconSrc)) {
  fs.copyFileSync(iconSrc, iconDst);
}

console.log(`Bundled Electron main + preload + sql-wasm.wasm + renderer -> ${desktopDir}`);
