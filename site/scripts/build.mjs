import {
  cp,
  mkdir,
  readFile,
  readdir,
  rm,
  stat,
  writeFile,
} from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { join } from "node:path";
import { gzipSync, brotliCompressSync } from "node:zlib";

const root = fileURLToPath(new URL("../", import.meta.url));
const output = join(root, "dist");
const styles = [
  "fonts.css",
  "tokens.css",
  "components.css",
  "site.css",
  "stage.css",
  "effects.css",
];
const files = ["index.html", "main.js", "stage.js", "effects.js"];
// Build output is wholly owned by this script; source and generated image masters stay untouched.
await rm(output, { recursive: true, force: true });
await mkdir(output, { recursive: true });
for (const file of [...files, "assets", "stages"])
  await cp(join(root, file), join(output, file), {
    recursive: true,
    // Keep original AI artwork in source control, outside the deployable site.
    filter: (source) => source !== join(root, 'assets/wallpapers'),
  });

// Copy standalone static legal/brand assets (e.g. `/privacy` and `/summon-icon.png`) into the deploy root.
for (const publicFile of ["privacy.html", "summon-icon.png"]) {
  await cp(join(root, "public", publicFile), join(output, publicFile));
}

// One stylesheet avoids serial render-blocking requests. Only comments are removed;
// selectors and declarations remain in their authored cascade order.
const css = (
  await Promise.all(styles.map((file) => readFile(join(root, file), "utf8")))
)
  .join("\n")
  .replace(/\/\*[\s\S]*?\*\//g, "");
await writeFile(join(output, "styles.css"), css);
let html = await readFile(join(output, "index.html"), "utf8");
html = html.replace(/\s*<link\b[^>]*\brel=["']stylesheet["'][^>]*>/g, "");
html = html.replace(
  "</head>",
  '  <link rel="stylesheet" href="styles.css">\n</head>',
);
await writeFile(join(output, "index.html"), html);
files.push("styles.css");
let initialCompressed = 0;
for (const file of files) {
  const source = await readFile(join(output, file));
  const compressed = gzipSync(source, { level: 9 });
  initialCompressed += compressed.length;
  await writeFile(join(output, `${file}.gz`), compressed);
  await writeFile(join(output, `${file}.br`), brotliCompressSync(source));
}
let backgroundBytes = 0;
for (const role of ["lumen", "life", "builder", "marketer", "designer", "seller", "writer", "leader", "gamer"])
  for (const variant of role === 'gamer' ? ['desktop'] : ['desktop', 'tablet', 'mobile']) {
    await stat(join(output, "assets/backgrounds", `${role}-${variant}.webp`));
  }
for (const file of await readdir(join(output, "assets/backgrounds"))) {
  if (!file.endsWith('.webp')) continue;
  const { size } = await stat(join(output, "assets/backgrounds", file));
  const budget = file === 'gamer-desktop.webp' ? 30_000 : 15_000;
  if (size > budget)
    throw new Error(`Background exceeds ${budget / 1000} KB budget: ${file} (${size} bytes)`);
  backgroundBytes += size;
}
if (initialCompressed > 65_000)
  throw new Error(
    `Initial HTML/CSS/JS exceeds 65 KB gzip budget: ${initialCompressed}`,
  );
for (const role of [
  "life",
  "builder",
  "marketer",
  "designer",
  "seller",
  "writer",
  "leader",
  "gamer",
]) {
  const file = join(output, "stages", `${role}.html`);
  const source = await readFile(file);
  await writeFile(`${file}.gz`, gzipSync(source, { level: 9 }));
  await writeFile(`${file}.br`, brotliCompressSync(source));
}
console.log(
  `Built static site in site/dist. Initial HTML/CSS/JS: ${initialCompressed.toLocaleString()} bytes gzip. All background variants: ${backgroundBytes.toLocaleString()} bytes.`,
);
