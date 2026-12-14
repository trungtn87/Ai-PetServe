import type { ZDeskConfig } from '../config.js';
import type { Launcher } from '../autostart.js';
import type { RemoteIo } from '../remote/commands.js';

/**
 * Z Desk ghép từ các chức năng (feature). Mỗi chức năng tự khai báo lệnh của mình;
 * app.ts chỉ đọc danh sách này để in hướng dẫn và chạy lệnh. Thêm chức năng mới:
 * viết một tệp trong src/features/ rồi thêm vào FEATURES trong features/index.ts.
 */

export interface Io extends Partial<Omit<RemoteIo, 'out' | 'err'>> {
  out: (line: string) => void;
  err: (line: string) => void;
  env?: NodeJS.ProcessEnv;
  cwd?: string;
  /** Cách Z Desk đang được chạy, để lệnh autostart biết ghi gì vào tệp khởi động. */
  launcher?: Launcher;
}

/** Mã thoát: 0 xong, 1 server hoặc công cụ lỗi, 2 lệnh hoặc cấu hình sai. */
export const EXIT_OK = 0;
export const EXIT_FAILED = 1;
export const EXIT_USAGE = 2;

export class UsageError extends Error {}

export interface CommandContext {
  /** Các tham số sau tên lệnh. */
  args: string[];
  argsFile?: string;
  json: boolean;
  cwd: string;
  io: Io;
  /** Đường dẫn cấu hình đã chọn (có thể chưa tồn tại). */
  configPath: string;
  /** Đọc và kiểm tra cấu hình; chỉ lệnh nào cần mới gọi. */
  config: () => Promise<ZDeskConfig>;
}

export interface Command {
  name: string;
  /** Cách gõ, ví dụ "tools <server>". */
  usage: string;
  summary: string;
  run: (ctx: CommandContext) => Promise<number>;
}

export interface Feature {
  id: string;
  /** Tiêu đề nhóm lệnh trong hướng dẫn. */
  title: string;
  commands: Command[];
}

export function expectArgs(ctx: CommandContext, count: number, usage: string): string[] {
  if (ctx.args.length !== count) throw new UsageError(`Cách dùng: zdesk ${usage}`);
  return ctx.args;
}
