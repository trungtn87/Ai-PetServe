import { spawn } from 'node:child_process';
import { access, readFile, rm, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { ConfigError, loadConfig } from '../config.js';
import { startUiServer } from '../ui/server.js';
import { openAppWindow } from '../ui/window.js';
import { VERSION } from '../version.js';
import { EXIT_OK, expectArgs, UsageError, type CommandContext, type Feature, type Io, type UiAction } from './types.js';

/** Tệp ghi giao diện đang mở, để bấm đúp lần nữa thì hiện lại cửa sổ cũ thay vì mở thêm. */
interface Instance {
  pid: number;
  url: string;
  token: string;
}

/** Đóng giao diện khi trang không báo gì trong chừng này (chỉ dùng khi không theo dõi được cửa sổ). */
const IDLE_MS = 150_000;

const NEW_CONFIG = `${JSON.stringify({ servers: {}, remote: {} }, null, 2)}\n`;

function instanceFile(configPath: string): string {
  return path.join(path.dirname(configPath), 'zdesk.ui.json');
}

async function existingInstance(configPath: string): Promise<{ url: string; nonce: string } | undefined> {
  let instance: Instance;
  try {
    instance = JSON.parse(await readFile(instanceFile(configPath), 'utf8')) as Instance;
  } catch {
    return undefined;
  }
  try {
    const res = await fetch(`${instance.url}/api/app/launch`, {
      method: 'POST',
      headers: { 'x-zdesk': '1', cookie: `zdesk_ui=${instance.token}` },
      signal: AbortSignal.timeout(1500),
    });
    if (!res.ok) return undefined;
    const { data } = await res.json() as { data?: { nonce?: string } };
    if (!data?.nonce) return undefined;
    return { url: instance.url, nonce: data.nonce };
  } catch {
    return undefined;
  }
}

function openWith(io: Io, command: string, args: string[]): void {
  if ((io.platform ?? process.platform) !== 'win32') throw new UsageError('Việc này hiện chỉ làm trên Windows.');
  const child = spawn(command, args, { detached: true, stdio: 'ignore' });
  child.on('error', () => {});
  child.unref();
}

function appActions(ctx: CommandContext, quit: () => void): Record<string, UiAction> {
  const exists = () => access(ctx.configPath).then(() => true, () => false);
  return {
    info: async () => {
      const configExists = await exists();
      let configOk = false;
      let configError: string | null = null;
      let serverCount = 0;
      let remote = false;
      try {
        const config = await loadConfig(ctx.configPath);
        configOk = true;
        serverCount = config.servers.size;
        remote = Boolean(config.remote);
      } catch (error) {
        if (!(error instanceof ConfigError)) throw error;
        configError = configExists
          ? error.message
          : 'Chưa có tệp cấu hình. Bấm Tạo tệp cấu hình để bắt đầu với cấu hình trống.';
      }
      return {
        version: VERSION,
        machine: os.hostname(),
        configPath: ctx.configPath,
        configExists,
        configOk,
        configError,
        serverCount,
        remote,
        canOpen: (ctx.io.platform ?? process.platform) === 'win32',
      };
    },
    'create-config': async () => {
      if (await exists()) throw new UsageError('Tệp cấu hình đã có, Z Desk không ghi đè.');
      await writeFile(ctx.configPath, NEW_CONFIG, { flag: 'wx' });
      return { created: ctx.configPath };
    },
    'open-config': async () => {
      openWith(ctx.io, 'notepad.exe', [ctx.configPath]);
      return {};
    },
    'open-folder': async () => {
      openWith(ctx.io, 'explorer.exe', [path.dirname(ctx.configPath)]);
      return {};
    },
    ping: async () => ({}),
    quit: async () => {
      setTimeout(quit, 100);
      return {};
    },
  };
}

/** Mở giao diện Z Desk và chờ tới khi cửa sổ đóng. */
async function runUi(ctx: CommandContext): Promise<number> {
  const { io } = ctx;
  const { FEATURES } = await import('./index.js');
  const open = io.openWindow ?? ((url: string) => openAppWindow(url, io.env ?? process.env, io.platform ?? process.platform));

  const running = await existingInstance(ctx.configPath);
  if (running) {
    io.out(`Z Desk đang mở sẵn, hiện lại cửa sổ: ${running.url}`);
    open(`${running.url}/?t=${encodeURIComponent(running.nonce)}`);
    return EXIT_OK;
  }

  let quit: () => void = () => {};
  const quitRequested = new Promise<void>((resolve) => {
    quit = resolve;
  });
  const envPort = (io.env ?? process.env).ZDESK_UI_PORT;
  const server = await startUiServer({
    features: FEATURES,
    io,
    configPath: ctx.configPath,
    appActions: appActions(ctx, () => quit()),
    port: envPort === undefined ? undefined : Number(envPort),
  });
  const file = instanceFile(ctx.configPath);
  const me: Instance = { pid: process.pid, url: server.url, token: server.token };
  await writeFile(file, `${JSON.stringify(me)}\n`, { mode: 0o600 }).catch(() => {});

  io.out(`Giao diện Z Desk đang mở tại ${server.url}. Đóng cửa sổ Z Desk để thoát.`);
  const handle = open(server.launchUrl);
  const idle = setInterval(() => {
    if (handle.isAlive?.()) return;
    if (Date.now() - server.lastSeen() > IDLE_MS) quit();
  }, 5000);
  const signals: Promise<void>[] = [quitRequested];
  if (handle.closed) signals.push(handle.closed);
  if (io.signal) {
    const signal = io.signal;
    signals.push(new Promise((resolve) => (signal.aborted ? resolve() : signal.addEventListener('abort', () => resolve(), { once: true }))));
  } else {
    signals.push(new Promise((resolve) => {
      process.once('SIGINT', () => resolve());
      process.once('SIGTERM', () => resolve());
    }));
  }
  await Promise.race(signals);
  clearInterval(idle);
  handle.close?.();
  await server.close();
  try {
    const current = JSON.parse(await readFile(file, 'utf8')) as Instance;
    if (current.token === me.token) await rm(file, { force: true });
  } catch {
    // Tệp đã bị xóa: không sao.
  }
  io.out('Đã đóng giao diện Z Desk.');
  return EXIT_OK;
}

/** Chức năng giao diện: cửa sổ Z Desk, mỗi chức năng khác tự thêm phần của mình vào. */
export const uiFeature: Feature = {
  id: 'ui',
  title: 'Giao diện',
  commands: [
    {
      name: 'ui',
      usage: 'ui',
      summary: 'Mở cửa sổ Z Desk (bấm đúp Z Desk.exe cũng mở cửa sổ này)',
      run: async (ctx) => {
        expectArgs(ctx, 0, 'ui');
        return runUi(ctx);
      },
    },
  ],
};
