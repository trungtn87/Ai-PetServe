// Đóng gói Z Desk thành một tệp chạy được, không cần cài Node.js (Node single executable).
// Cách dùng: npm run build && node scripts/build-exe.mjs
// Ra: build/zdesk.exe trên Windows, build/zdesk trên máy khác (dùng để thử).
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const out = path.join(root, 'build');
const windows = process.platform === 'win32';
const exe = path.join(out, windows ? 'zdesk.exe' : 'zdesk');

rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });

// 1. Gom mã và thư viện thành một tệp CommonJS.
await build({
  entryPoints: [path.join(root, 'dist', 'src', 'sea.js')],
  outfile: path.join(out, 'zdesk.cjs'),
  bundle: true,
  platform: 'node',
  format: 'cjs',
  target: 'node22',
  logLevel: 'warning',
});

// 2. Tạo blob cho Node.
const seaConfig = path.join(out, 'sea-config.json');
writeFileSync(
  seaConfig,
  JSON.stringify({ main: path.join(out, 'zdesk.cjs'), output: path.join(out, 'zdesk.blob'), disableExperimentalSEAWarning: true }),
);
execFileSync(process.execPath, ['--experimental-sea-config', seaConfig], { stdio: 'inherit' });

// 3. Chép node đang chạy rồi gắn blob vào.
copyFileSync(process.execPath, exe);
if (process.platform === 'darwin') execFileSync('codesign', ['--remove-signature', exe]);
execFileSync(
  process.execPath,
  [
    path.join(root, 'node_modules', 'postject', 'dist', 'cli.js'),
    exe,
    'NODE_SEA_BLOB',
    path.join(out, 'zdesk.blob'),
    '--sentinel-fuse',
    'NODE_SEA_FUSE_fce680ab2cc467b6e072b8b5df1996b2',
    ...(process.platform === 'darwin' ? ['--macho-segment-name', 'NODE_SEA'] : []),
  ],
  { stdio: 'inherit' },
);
if (process.platform === 'darwin') execFileSync('codesign', ['--sign', '-', exe]);
copyFileSync(path.join(root, 'zdesk.config.example.json'), path.join(out, 'zdesk.config.example.json'));
console.log(`Xong: ${exe}`);
