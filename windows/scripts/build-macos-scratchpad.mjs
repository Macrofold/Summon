import { build } from 'esbuild';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const windowsRoot = path.resolve(__dirname, '..');
const repoRoot = path.resolve(windowsRoot, '..');

const cssPath = path.join(windowsRoot, 'src/shared/scratchpadEditor.css');
const entryPath = path.join(windowsRoot, 'src/shared/macosScratchpadEntry.ts');
const outHtmlPath = path.join(repoRoot, 'Summon/Resources/scratchpad-editor.html');

const result = await build({
  entryPoints: [entryPath],
  bundle: true,
  write: false,
  minify: true,
  format: 'iife',
  target: ['safari17'],
  platform: 'browser',
  define: {
    'process.env.NODE_ENV': '"production"',
  },
});

const bundledJs = result.outputFiles[0]?.text ?? '';
const editorCss = fs.readFileSync(cssPath, 'utf8');

// Escape closing script tags defensively before inlining into HTML
const safeJs = bundledJs.replace(/<\/script>/gi, '<\\/script>');

const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline';" />
<style>
html, body {
  margin: 0;
  padding: 0;
  width: 100%;
  height: 100%;
  overflow-x: hidden;
  overflow-y: auto;
  background: var(--sp-bg, transparent);
  color: var(--sp-fg, #18181b);
  overscroll-behavior: contain;
}
::-webkit-scrollbar {
  width: 6px;
  height: 6px;
}
::-webkit-scrollbar-track {
  background: transparent;
}
::-webkit-scrollbar-thumb {
  background: var(--sp-border, rgba(128, 128, 128, 0.28));
  border-radius: 999px;
}
${editorCss}
</style>
</head>
<body>
<div id="editor-root" class="sp-editor-root"></div>
<script>${safeJs}</script>
</body>
</html>
`;

fs.mkdirSync(path.dirname(outHtmlPath), { recursive: true });
fs.writeFileSync(outHtmlPath, html, 'utf8');

const kb = (Buffer.byteLength(html, 'utf8') / 1024).toFixed(1);
console.log(`Built offline macOS Scratchpad TipTap bundle: ${outHtmlPath} (${kb} KB)`);
