import { redact } from './agent/driveMemory.js';
import { appendFileSync } from 'node:fs';
import path from 'node:path';
import { main } from './app.js';

/**
 * Điểm vào cho bản .exe một tệp (zdesk.exe dùng dòng lệnh, Z Desk.exe mở cửa sổ). Khác cli.ts ở
 * mấy chỗ: không dùng await ở cấp cao nhất (bản đóng gói là CommonJS), cấu hình mặc định nằm cạnh
 * tệp .exe, và bấm đúp (không có tham số) thì mở giao diện, chữ in ra ghi vào zdesk.log vì bản
 * cửa sổ không có màn hình đen để hiện.
 */
const dir = path.dirname(process.execPath);
const env = { ...process.env };
env.ZDESK_CONFIG ??= path.join(dir, 'zdesk.config.json');

const argv = process.argv.slice(2);
const windowMode = argv.length === 0;
const logFile = path.join(dir, 'zdesk.log');

function write(stream: NodeJS.WriteStream, line: string): void {
  if (windowMode) {
    try {
      appendFileSync(logFile, `${new Date().toISOString()} ${redact(line)}\n`);
    } catch {
      // Không ghi được nhật ký thì bỏ qua, giao diện vẫn chạy.
    }
    return;
  }
  stream.write(`${line}\n`);
}

main(windowMode ? ['ui'] : argv, {
  out: (line) => write(process.stdout, line),
  err: (line) => write(process.stderr, line),
  env,
  launcher: { kind: 'exe', path: process.execPath },
}).then(
  (code) => {
    process.exitCode = code;
  },
  (error: unknown) => {
    write(process.stderr, redact(`Lỗi không mong đợi: ${String(error)}`));
    process.exitCode = 1;
  },
);
