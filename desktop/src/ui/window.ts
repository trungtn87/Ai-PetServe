import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, openSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import type { Launcher } from '../autostart.js';
import type { WindowHandle } from '../features/types.js';

/**
 * Các trình duyệt có chế độ "app": cửa sổ riêng, không có thanh địa chỉ hay thẻ. ZDESK_BROWSER chọn
 * trình duyệt khác cùng họ Chromium (ví dụ Brave), đặt đường dẫn tệp chạy của nó.
 */
export function appBrowserCandidates(env: NodeJS.ProcessEnv, platform: NodeJS.Platform): string[] {
  if (env.ZDESK_BROWSER) return [env.ZDESK_BROWSER];
  if (platform === 'win32') {
    const roots = [env['ProgramFiles(x86)'], env.ProgramFiles, env.LOCALAPPDATA].filter((r): r is string => Boolean(r));
    return [
      ...roots.map((r) => path.win32.join(r, 'Microsoft', 'Edge', 'Application', 'msedge.exe')),
      ...roots.map((r) => path.win32.join(r, 'Google', 'Chrome', 'Application', 'chrome.exe')),
    ];
  }
  if (platform === 'darwin') {
    return [
      '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
      '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    ];
  }
  return ['/usr/bin/microsoft-edge', '/usr/bin/google-chrome', '/usr/bin/chromium', '/usr/bin/chromium-browser'];
}

/** Thư mục riêng cho cửa sổ Z Desk, để cửa sổ là một tiến trình riêng và biết lúc nó đóng. */
export function windowProfileDir(env: NodeJS.ProcessEnv, platform: NodeJS.Platform): string {
  const base = platform === 'win32' ? env.LOCALAPPDATA ?? os.tmpdir() : path.join(os.homedir(), '.cache');
  return path.join(base, 'PetServe', 'ZDesk', 'window');
}

export function appWindowArgs(url: string, profileDir: string): string[] {
  return [
    `--app=${url}`,
    `--user-data-dir=${profileDir}`,
    '--window-size=1080,760',
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-features=Translate',
  ];
}

/**
 * Mở giao diện như một app: Edge hoặc Chrome ở chế độ app. Không có thì mở trình duyệt mặc định
 * (khi đó Z Desk không biết lúc cửa sổ đóng, nên dựa vào nhịp báo của trang).
 */
export function openAppWindow(url: string, env = process.env, platform = process.platform): WindowHandle {
  const browser = appBrowserCandidates(env, platform).find((p) => existsSync(p));
  if (browser) {
    const profile = windowProfileDir(env, platform);
    mkdirSync(profile, { recursive: true });
    const child = spawn(browser, appWindowArgs(url, profile), { stdio: 'ignore', windowsHide: false });
    const startedAt = Date.now();
    let alive = true;
    child.once('exit', () => {
      alive = false;
    });
    const closed = new Promise<void>((resolve) => {
      child.once('error', () => resolve());
      child.once('exit', () => {
        // Thoát ngay lập tức nghĩa là trình duyệt chuyển cửa sổ cho tiến trình khác: không tính là đóng.
        if (Date.now() - startedAt > 4000) resolve();
      });
    });
    return {
      closed,
      isAlive: () => alive,
      // Thoát Z Desk thì đóng luôn cửa sổ của mình (hồ sơ riêng nên không đụng trình duyệt của bạn).
      close: () => {
        child.unref();
        if (alive) child.kill();
      },
    };
  }
  openDefaultBrowser(url, platform);
  return {};
}

function openDefaultBrowser(url: string, platform: NodeJS.Platform): void {
  const [cmd, args] =
    platform === 'win32' ? ['explorer.exe', [url]] : platform === 'darwin' ? ['open', [url]] : ['xdg-open', [url]];
  const child = spawn(cmd, args, { stdio: 'ignore', detached: true });
  child.on('error', () => {});
  child.unref();
}

/** Chạy Z Desk ở chế độ nền: không cửa sổ, ghi nhật ký ra tệp, sống tiếp khi giao diện đóng. */
export function spawnBackground(launcher: Launcher, args: string[], logFile: string): void {
  const log = openSync(logFile, 'a');
  const [cmd, cmdArgs] = launcher.kind === 'exe' ? [launcher.path, args] : [launcher.node, [launcher.script, ...args]];
  const child = spawn(cmd, cmdArgs, { detached: true, windowsHide: true, stdio: ['ignore', log, log] });
  child.on('error', () => {});
  child.unref();
}
