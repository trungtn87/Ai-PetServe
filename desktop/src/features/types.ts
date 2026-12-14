import type { ZDeskConfig } from '../config.js';
import type { Launcher } from '../autostart.js';
import type { RemoteIo } from '../remote/commands.js';
import type { TrayHooks } from './tray.js';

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
  /** Mở cửa sổ giao diện. Test thay bằng hàm giả để không mở trình duyệt thật. */
  openWindow?: (url: string) => WindowHandle;
  /** Chạy một lệnh Z Desk ở chế độ nền (ẩn cửa sổ). Test có thể thay. */
  spawnBackground?: (args: string[], logFile: string) => void;
  /** Thay biểu tượng ở khay hệ thống bằng bản giả khi test. */
  tray?: TrayHooks;
  /** Dừng zdesk serve hoặc zdesk ui. Không có thì chờ Ctrl+C. */
  signal?: AbortSignal;
}

export interface WindowHandle {
  /** Kết thúc khi người dùng đóng cửa sổ. Không biết được (mở bằng trình duyệt thường) thì không có. */
  closed?: Promise<void>;
  /** Còn theo dõi được cửa sổ đang mở không. Có thì Z Desk không tự đóng khi trang im lâu. */
  isAlive?: () => boolean;
  close?: () => void;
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
  /** Tiêu đề nhóm lệnh trong hướng dẫn và trên giao diện. */
  title: string;
  commands: Command[];
  /** Phần của chức năng trên giao diện Z Desk. Không có thì chức năng chỉ dùng bằng lệnh. */
  ui?: FeatureUi;
}

export interface UiContext {
  io: Io;
  configPath: string;
  /** Đọc lại cấu hình mỗi lần gọi, để Owner sửa tệp xong bấm Làm mới là thấy ngay. */
  config: () => Promise<ZDeskConfig>;
}

export type UiAction = (body: Record<string, unknown>) => Promise<unknown>;

export interface FeatureUi {
  /** Tên ngắn trên thanh bên của cửa sổ. */
  label: string;
  /**
   * Mã chạy trên trang, gọi ZDesk.panel(id, render). Dữ liệu chỉ được đưa vào trang bằng
   * textContent (qua ZDesk.h), không ghép thành HTML.
   */
  script: string;
  /** Các việc trang gọi được, ứng với POST /api/<id>/<tên>. Tạo một lần cho mỗi lần mở giao diện. */
  actions: (ctx: UiContext) => Record<string, UiAction>;
}

export function expectArgs(ctx: CommandContext, count: number, usage: string): string[] {
  if (ctx.args.length !== count) throw new UsageError(`Cách dùng: zdesk ${usage}`);
  return ctx.args;
}
