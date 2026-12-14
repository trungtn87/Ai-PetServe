import { mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import path from 'node:path';

/**
 * Cho Z Desk tự chạy "zdesk serve" mỗi khi đăng nhập Windows, không hiện cửa sổ.
 * Dùng thư mục Startup của người dùng nên không cần quyền quản trị. Nhật ký ghi vào
 * zdesk.log cạnh tệp cấu hình.
 */

/** Cách chạy Z Desk: tệp .exe một tệp, hoặc node cộng tệp cli.js. */
export type Launcher = { kind: 'exe'; path: string } | { kind: 'node'; node: string; script: string };

export const STARTUP_FILE = 'PetServe Z Desk.vbs';

export class AutostartError extends Error {}

export interface AutostartIo {
  platform?: NodeJS.Platform;
  env?: NodeJS.ProcessEnv;
}

export function startupDir(env: NodeJS.ProcessEnv): string {
  const appData = env.APPDATA;
  if (!appData) throw new AutostartError('Không tìm thấy thư mục APPDATA của Windows.');
  return path.join(appData, 'Microsoft', 'Windows', 'Start Menu', 'Programs', 'Startup');
}

function safePath(label: string, value: string): string {
  // Dấu " và % làm hỏng dòng lệnh cmd trong tệp khởi động.
  if (/["%\r\n]/.test(value)) throw new AutostartError(`${label} có ký tự " hoặc %, hãy đặt Z Desk ở thư mục khác: ${value}`);
  return value;
}

/** Dòng lệnh cmd chạy zdesk serve và ghi nhật ký. */
export function serveCommand(launcher: Launcher, configPath: string): string {
  const config = safePath('Đường dẫn cấu hình', configPath);
  const log = path.win32.join(path.win32.dirname(config), 'zdesk.log');
  const run = launcher.kind === 'exe'
    ? `"${safePath('Đường dẫn zdesk.exe', launcher.path)}"`
    : `"${safePath('Đường dẫn node', launcher.node)}" "${safePath('Đường dẫn cli.js', launcher.script)}"`;
  return `${run} serve --config "${config}" >> "${log}" 2>&1`;
}

/** Nội dung tệp VBScript: chạy lệnh trên với cửa sổ ẩn (0) và không chờ. */
export function launcherScript(launcher: Launcher, configPath: string): string {
  const command = `cmd /c "${serveCommand(launcher, configPath)}"`;
  const quoted = command.replaceAll('"', '""');
  return [
    "' PetServe Z Desk: tự chạy zdesk serve khi đăng nhập. Tắt bằng: zdesk autostart off",
    `CreateObject("WScript.Shell").Run "${quoted}", 0, False`,
    '',
  ].join('\r\n');
}

function requireWindows(io: AutostartIo): NodeJS.ProcessEnv {
  if ((io.platform ?? process.platform) !== 'win32') {
    throw new AutostartError('Tự chạy khi mở máy hiện chỉ làm cho Windows.');
  }
  return io.env ?? process.env;
}

export async function enableAutostart(launcher: Launcher, configPath: string, io: AutostartIo = {}): Promise<string> {
  const dir = startupDir(requireWindows(io));
  const file = path.join(dir, STARTUP_FILE);
  const content = launcherScript(launcher, configPath);
  await mkdir(dir, { recursive: true });
  await writeFile(file, content, 'utf8');
  return file;
}

export async function disableAutostart(io: AutostartIo = {}): Promise<boolean> {
  const file = path.join(startupDir(requireWindows(io)), STARTUP_FILE);
  try {
    await readFile(file);
  } catch {
    return false;
  }
  await rm(file, { force: true });
  return true;
}

export async function autostartStatus(io: AutostartIo = {}): Promise<string | undefined> {
  const file = path.join(startupDir(requireWindows(io)), STARTUP_FILE);
  try {
    return await readFile(file, 'utf8');
  } catch {
    return undefined;
  }
}
