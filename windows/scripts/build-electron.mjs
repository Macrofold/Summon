import { build } from 'esbuild';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');

const sharedOptions = {
  bundle: true,
  platform: 'node',
  target: 'node22',
  format: 'cjs',
  sourcemap: true,
  external: ['electron', 'node-pty', 'koffi', 'node:sqlite'],
};

await Promise.all([
  build({
    ...sharedOptions,
    entryPoints: [path.join(rootDir, 'src/main/index.ts')],
    outfile: path.join(rootDir, 'dist-electron/main.cjs'),
  }),
  build({
    ...sharedOptions,
    entryPoints: [path.join(rootDir, 'src/preload/index.ts')],
    outfile: path.join(rootDir, 'dist-electron/preload.cjs'),
  }),
]);

console.log('Built dist-electron/main.cjs and dist-electron/preload.cjs');
