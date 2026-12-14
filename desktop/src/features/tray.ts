import { spawn } from 'node:child_process';
import type { RemoteConfig } from '../config.js';
import { buildAccess, type RunningRemote } from '../remote/commands.js';
import { RemoteError } from '../remote/errors.js';
import { StateStore } from '../remote/state.js';
import { startTray, type Tray, type TrayCommand, type TrayOptions } from '../ui/tray.js';
import { launcherOf } from './launcher.js';
import type { CommandContext } from './types.js';

export interface TrayHooks {
  /** Test thay bằng khay giả. */
  startTray?: (options: TrayOptions) => Tray;
  /** Mở cửa sổ Z Desk. Test thay để không mở thật. */
  openWindow?: () => void;
}

/** Biểu tượng ở khay chỉ có trên Windows và tắt được bằng ZDESK_NO_TRAY=1. */
export function wantsTray(ctx: CommandContext): boolean {
  const env = ctx.io.env ?? process.env;
  return (ctx.io.platform ?? process.platform) === 'win32' && !env.ZDESK_NO_TRAY;
}

function openWindow(ctx: CommandContext): void {
  const launcher = launcherOf(ctx.io);
  const args = ['ui', '--config', ctx.configPath];
  const [cmd, cmdArgs] = launcher.kind === 'exe' ? [launcher.path, args] : [launcher.node, [launcher.script, ...args]];
  const child = spawn(cmd, cmdArgs, { detached: true, stdio: 'ignore', windowsHide: false });
  child.on('error', () => {});
  child.unref();
}

/**
 * Gắn biểu tượng Z Desk vào khay hệ thống khi đang nhận lệnh: mở cửa sổ, mở UltraViewer rồi đọc
 * và nhớ ID, tắt nhận lệnh, báo khi việc AI cần duyệt. Trả về hàm gỡ khay.
 */
export function attachTray(ctx: CommandContext, remote: RemoteConfig, running: RunningRemote, stop: () => void, hooks: TrayHooks = {}): () => Promise<void> {
  const launcher = launcherOf(ctx.io);
  const iconFile = launcher.kind === 'exe' ? launcher.path : launcher.node;
  let busy = false;
  const tip = `Z Desk: đang nhận lệnh (${running.deviceCount} điện thoại)`;

  async function readViewer(tray: Tray): Promise<void> {
    if (busy) return;
    busy = true;
    tray.setTip('Z Desk: đang mở UltraViewer…');
    try {
      const opened = await buildAccess(remote, ctx.io).open();
      await new StateStore(remote.stateFile).rememberRemote(opened.provider, opened.id);
      const name = opened.provider === 'rustdesk' ? 'RustDesk' : 'UltraViewer';
      tray.notify(`ID ${name}: ${opened.id}`, 'Z Desk đã nhớ ID này. Kết nối bằng mật khẩu riêng bạn đặt.');
    } catch (error) {
      const message = error instanceof RemoteError ? error.message : 'Z Desk gặp lỗi không mong đợi khi mở UltraViewer.';
      if (!(error instanceof RemoteError)) ctx.io.err(`Khay: ${(error as Error).stack ?? String(error)}`);
      const last = (await new StateStore(remote.stateFile).load().catch(() => undefined))?.lastRemote;
      tray.notify('Chưa đọc được ID', last ? `${message} ID lần trước: ${last.id}.` : message, 'warn');
    } finally {
      busy = false;
      tray.setTip(tip);
    }
  }

  const tray: Tray = (hooks.startTray ?? startTray)({
    iconFile,
    tip,
    onCommand: (command: TrayCommand) => {
      if (command === 'open') (hooks.openWindow ?? (() => openWindow(ctx)))();
      else if (command === 'viewer') void readViewer(tray);
      else if (command === 'quit') stop();
    },
  });
  // Việc AI cần duyệt: báo một lần cho mỗi bước, để Owner ngồi ở máy duyệt được ngay.
  let lastAsked = '';
  const unsubscribe = running.jobs?.onChange((job) => {
    if (job.state !== 'waiting' || !job.approval || job.approval.id === lastAsked) return;
    lastAsked = job.approval.id;
    tray.notify('Việc cần bạn duyệt', `${job.approval.title}. Mở cửa sổ Z Desk (trang Việc) hoặc PetServe Z để duyệt.`, 'warn');
  });
  return async () => {
    unsubscribe?.();
    await tray.close();
  };
}
