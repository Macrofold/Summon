import { createServer } from 'node:http';
import { readFile, mkdir, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from '@playwright/test';
import sharp from 'sharp';

const root = resolve(fileURLToPath(new URL('../', import.meta.url)));
const destination = join(root, 'assets/backgrounds');
const roles = ['lumen', 'life', 'builder', 'marketer', 'designer', 'seller', 'writer', 'leader', 'gamer'];
const recipes = {
  desktop: { capture: [1240, 800], output: [960, 620], blurAtCapture: 3 },
  tablet: { capture: [768, 520], output: [640, 433], blurAtCapture: 2 },
  mobile: { capture: [390, 520], output: [390, 520], blurAtCapture: 1.8 },
};
const types = {
  '.css': 'text/css', '.woff2': 'font/woff2', '.webp': 'image/webp', '.avif': 'image/avif',
};
const scenes = new Map(await Promise.all(roles.map(async role => [role, await readFile(join(root, 'backgrounds', `${role}.html`), 'utf8')])));
const digest = value => createHash('sha256').update(value).digest('hex');

// Only the offline renderer can request these assets. A dedicated ephemeral
// loopback server avoids depending on, or interrupting, the development preview.
const server = createServer(async (request, response) => {
  try {
    const url = new URL(request.url, 'http://localhost');
    if (url.pathname === '/render') {
      const role = url.searchParams.get('role');
      if (!scenes.has(role)) throw new Error('Unknown scene');
      response.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      response.end(`<!doctype html><html lang="en"><head><meta charset="utf-8"><base href="/"><link rel="icon" href="data:,"><link rel="stylesheet" href="/backgrounds/render.css"></head><body class="sm" data-role="${role}">${scenes.get(role)}</body></html>`);
      return;
    }
    const path = resolve(root, `.${decodeURIComponent(url.pathname)}`);
    const type = types[extname(path)];
    if (!path.startsWith(root + sep) || !type) throw new Error('Unknown asset');
    const data = await readFile(path);
    response.writeHead(200, { 'Content-Type': type });
    response.end(data);
  } catch {
    response.writeHead(404);
    response.end('Not found');
  }
});

let browser;
try {
  await new Promise((accept, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', accept);
  });
  const origin = `http://127.0.0.1:${server.address().port}`;
  browser = await chromium.launch({ channel: 'chrome', headless: true });
  const page = await browser.newPage({ deviceScaleFactor: 1, reducedMotion: 'reduce', colorScheme: 'light' });
  const failedAssets = new Set();
  page.on('response', response => { if (response.status() >= 400) failedAssets.add(response.url()); });
  page.on('requestfailed', request => failedAssets.add(request.url()));
  await page.route('**/*', route => new URL(route.request().url()).origin === origin ? route.continue() : route.abort());
  await mkdir(destination, { recursive: true });
  const manifest = {
    version: 1,
    generator: 'site/scripts/render-backgrounds.mjs',
    browser: browser.version(),
    encoder: { sharp: sharp.versions.sharp, vips: sharp.versions.vips, format: 'WebP', effort: 6 },
    description: 'AI wallpaper and existing illustrative app windows baked together; live Summon cards excluded. Original assets are preserved.',
    layout: { file: 'site/backgrounds/render.css', sha256: digest(await readFile(join(root, 'backgrounds/render.css'))) },
    scenes: {},
  };
  for (const role of roles) {
    const scene = { source: `site/backgrounds/${role}.html`, sourceSha256: digest(scenes.get(role)), variants: {} };
    for (const [variant, recipe] of Object.entries(recipes)) {
      // Gamer is one full-frame scene, cropped at 80% horizontally on smaller
      // screens. Separate raster layouts would add bytes without changing content.
      if (role === 'gamer' && variant !== 'desktop') continue;
      const [captureWidth, captureHeight] = recipe.capture;
      const [width, height] = recipe.output;
      const blurAtCapture = role === 'gamer' ? 2 : recipe.blurAtCapture;
      await page.setViewportSize({ width: captureWidth, height: captureHeight });
      await page.goto(`${origin}/render?role=${role}`, { waitUntil: 'networkidle' });
      if (failedAssets.size) throw new Error(`Background source assets failed to load: ${[...failedAssets].join(', ')}`);
      const wallpapers = await page.evaluate(async () => {
        await document.fonts.ready;
        if ([...document.fonts].some(font => font.status === 'error')) throw new Error('A source font failed to load');
        return Promise.all([...document.images].map(async image => {
          await image.decode();
          return new URL(image.currentSrc).pathname.slice(1);
        }));
      });
      const capture = await page.screenshot({ type: 'png', animations: 'disabled' });
      const sigma = blurAtCapture * width / captureWidth;
      let encoded;
      let quality;
      // The background remains deliberately soft. Try the higher quality first;
      // lowering quality is bounded to an offline image-size budget, never runtime.
      const byteBudget = role === 'gamer' ? 30_000 : 15_000;
      for (quality of role === 'gamer' ? [68, 62, 56] : [64, 58, 52, 46]) {
        encoded = await sharp(capture).resize(width, height, { fit: 'fill' }).blur(sigma)
          .webp({ quality, effort: 6 }).toBuffer();
        if (encoded.length <= byteBudget) break;
      }
      if (encoded.length > byteBudget)
        throw new Error(`${role}/${variant} exceeds its ${byteBudget / 1000} KB background budget: ${encoded.length} bytes`);
      const name = `${role}-${variant}.webp`;
      await writeFile(join(destination, name), encoded);
      scene.variants[variant] = {
        file: `site/assets/backgrounds/${name}`, capture: recipe.capture, dimensions: recipe.output,
        blurAtCapture, quality, bytes: encoded.length, sha256: digest(encoded),
        wallpapers: await Promise.all(wallpapers.map(async file => ({ file: `site/${file}`, sha256: digest(await readFile(join(root, file))) }))),
      };
      console.log(`${name}: ${width} × ${height}, ${encoded.length.toLocaleString()} bytes, quality ${quality}`);
    }
    manifest.scenes[role] = scene;
  }
  manifest.totalBytes = Object.values(manifest.scenes).flatMap(scene => Object.values(scene.variants)).reduce((sum, item) => sum + item.bytes, 0);
  await writeFile(join(destination, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
  console.log(`Baked backgrounds total: ${manifest.totalBytes.toLocaleString()} bytes. Sources and original wallpapers preserved.`);
} finally {
  await browser?.close();
  await new Promise(accept => server.close(accept));
}
