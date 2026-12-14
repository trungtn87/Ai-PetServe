import { RemoteError } from './errors.js';
import type { Runner } from './runner.js';

export type PowerKind = 'shutdown' | 'restart' | 'sleep';

export interface PendingPower {
  kind: PowerKind;
  /** Thời điểm máy sẽ tắt, khởi động lại hoặc ngủ (mili giây). */
  at: number;
}

export interface PowerOptions {
  runner: Runner;
  platform?: NodeJS.Platform;
  delaySeconds: number;
  now?: () => number;
  setTimer?: (fn: () => void, ms: number) => unknown;
  clearTimer?: (handle: unknown) => void;
}

const MESSAGE = {
  shutdown: 'PetServe Z: máy sẽ tắt',
  restart: 'PetServe Z: máy sẽ khởi động lại',
};

/**
 * Tắt, khởi động lại hoặc cho máy ngủ sau một khoảng chờ, và hủy được trong lúc chờ.
 * Tắt và khởi động lại dùng shutdown.exe của Windows để màn hình máy tính cũng báo trước.
 * Windows không có lệnh ngủ hẹn giờ, nên Z Desk tự đếm rồi mới gọi.
 */
export class PowerController {
  private current?: PendingPower;
  private sleepTimer?: unknown;
  private readonly platform: NodeJS.Platform;
  private readonly now: () => number;
  private readonly setTimer: (fn: () => void, ms: number) => unknown;
  private readonly clearTimer: (handle: unknown) => void;

  constructor(private readonly options: PowerOptions) {
    this.platform = options.platform ?? process.platform;
    this.now = options.now ?? Date.now;
    this.setTimer = options.setTimer ?? ((fn, ms) => setTimeout(fn, ms));
    this.clearTimer = options.clearTimer ?? ((h) => clearTimeout(h as NodeJS.Timeout));
  }

  pending(): PendingPower | undefined {
    if (this.current && this.current.at <= this.now() && this.current.kind !== 'sleep') this.current = undefined;
    return this.current;
  }

  async schedule(kind: PowerKind): Promise<PendingPower> {
    this.requireWindows();
    const busy = this.pending();
    if (busy) {
      throw new RemoteError('BUSY', `Máy đã có lệnh ${label(busy.kind)} đang chờ. Hủy lệnh đó trước.`, 409);
    }
    const delay = this.options.delaySeconds;
    if (kind === 'sleep') {
      const pending = { kind, at: this.now() + delay * 1000 };
      this.current = pending;
      this.sleepTimer = this.setTimer(() => {
        this.current = undefined;
        this.sleepTimer = undefined;
        void this.options.runner('rundll32.exe', ['powrprof.dll,SetSuspendState', '0,1,0']);
      }, delay * 1000);
      return pending;
    }
    const flag = kind === 'shutdown' ? '/s' : '/r';
    const result = await this.options.runner('shutdown.exe', [flag, '/t', String(delay), '/c', `${MESSAGE[kind]} sau ${delay} giây.`]);
    if (result.code !== 0) {
      throw new RemoteError('COMMAND_FAILED', `Windows không nhận lệnh ${label(kind)}: ${firstLine(result.stderr || result.stdout)}`, 500);
    }
    this.current = { kind, at: this.now() + delay * 1000 };
    return this.current;
  }

  async cancel(): Promise<PowerKind> {
    this.requireWindows();
    const pending = this.pending();
    if (!pending) throw new RemoteError('NOTHING_TO_CANCEL', 'Không có lệnh tắt, khởi động lại hay ngủ nào đang chờ.', 409);
    if (pending.kind === 'sleep') {
      this.clearTimer(this.sleepTimer);
      this.sleepTimer = undefined;
    } else {
      const result = await this.options.runner('shutdown.exe', ['/a']);
      if (result.code !== 0) {
        throw new RemoteError('COMMAND_FAILED', `Windows không hủy được: ${firstLine(result.stderr || result.stdout)}`, 500);
      }
    }
    this.current = undefined;
    return pending.kind;
  }

  private requireWindows(): void {
    if (this.platform !== 'win32') {
      throw new RemoteError('UNSUPPORTED_OS', 'Lệnh nguồn hiện chỉ chạy trên Windows.', 501);
    }
  }
}

export function label(kind: PowerKind): string {
  return kind === 'shutdown' ? 'tắt máy' : kind === 'restart' ? 'khởi động lại' : 'cho máy ngủ';
}

function firstLine(text: string): string {
  return (text.trim().split(/\r?\n/)[0] ?? '').slice(0, 200) || 'không rõ lý do';
}
