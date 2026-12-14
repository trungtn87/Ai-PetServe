import path from 'node:path';
import { main } from './app.js';

/**
 * Điểm vào cho bản zdesk.exe một tệp. Khác cli.ts ở hai chỗ: không dùng await ở cấp cao nhất
 * (bản đóng gói là CommonJS), và cấu hình mặc định nằm cạnh tệp .exe thay vì thư mục đang đứng.
 */
const env = { ...process.env };
env.ZDESK_CONFIG ??= path.join(path.dirname(process.execPath), 'zdesk.config.json');

main(process.argv.slice(2), {
  out: (line) => process.stdout.write(`${line}\n`),
  err: (line) => process.stderr.write(`${line}\n`),
  env,
  launcher: { kind: 'exe', path: process.execPath },
}).then(
  (code) => {
    process.exitCode = code;
  },
  (error: unknown) => {
    process.stderr.write(`Lỗi không mong đợi: ${String(error)}\n`);
    process.exitCode = 1;
  },
);
