// Đóng gói Z Desk thành một tệp chạy được, không cần cài Node.js (Node single executable).
// Cách dùng: npm run build && node scripts/build-exe.mjs
// Ra trên Windows: build/zdesk.exe (dòng lệnh) và build/Z Desk.exe (bấm đúp mở cửa sổ, không có
// màn hình đen). Trên máy khác ra build/zdesk để thử.
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { ico, setGuiSubsystem } from './icon.mjs';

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

// 3. Chép node đang chạy, đặt biểu tượng và tên (chỉ trên Windows) rồi gắn blob vào.
copyFileSync(process.execPath, exe);
if (windows) {
  const icon = path.join(out, 'zdesk.ico');
  writeFileSync(icon, ico());
  const { version } = JSON.parse(readFileSync(path.join(root, 'package.json'), 'utf8'));
  const rceditModule = createRequire(import.meta.url)('rcedit');
  const rcedit = rceditModule.rcedit ?? rceditModule;
  await rcedit(exe, {
    icon,
    'file-version': version,
    'product-version': version,
    'version-string': {
      ProductName: 'PetServe Z Desk',
      FileDescription: 'PetServe Z Desk',
      CompanyName: 'PetServe',
      OriginalFilename: 'zdesk.exe',
      InternalName: 'zdesk',
      LegalCopyright: '',
    },
  });
}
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
// 4. Bản bấm đúp: cùng nội dung nhưng là kiểu cửa sổ, Windows không mở màn hình đen.
if (windows) {
  const app = path.join(out, 'Z Desk.exe');
  const bytes = readFileSync(exe);
  setGuiSubsystem(bytes);
  writeFileSync(app, bytes);
  console.log(`Xong: ${app}`);
}
copyFileSync(path.join(root, 'zdesk.config.example.json'), path.join(out, 'zdesk.config.example.json'));
console.log(`Xong: ${exe}`);
