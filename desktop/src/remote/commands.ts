import qrcode from 'qrcode-terminal';
import type { RemoteConfig } from '../config.js';
import { RemoteAgent } from './agent.js';
import { startControl } from './control.js';
import { findTailscaleAddress, guessWakeTarget, type WakeTarget } from './network.js';
import { PowerController } from './power.js';
import type { PairingCode } from './protocol.js';
import { RemoteAccess, shapeOf } from './remoteAccess.js';
import { runProcess, type Runner } from './runner.js';
import { startServer } from './server.js';
import { PAIRING_TTL_MS, StateStore } from './state.js';

export interface RemoteIo {
  out: (line: string) => void;
  err: (line: string) => void;
  /** Dừng zdesk serve. Không có thì chờ Ctrl+C. */
  signal?: AbortSignal;
  runner?: Runner;
  platform?: NodeJS.Platform;
  interfaces?: NodeJS.Dict<import('node:os').NetworkInterfaceInfo[]>;
  /** Thay vì vẽ mã QR, đưa nội dung mã ra cho test. */
  onPairingCode?: (code: PairingCode) => void;
}

export class RemoteSetupError extends Error {}

export function resolveListenHost(remote: RemoteConfig, io: RemoteIo): string {
  const host = remote.listen ?? findTailscaleAddress(io.interfaces);
  if (!host) {
    throw new RemoteSetupError(
      'Chưa thấy địa chỉ Tailscale trên máy tính. Cài Tailscale, đăng nhập cùng tài khoản với điện thoại, rồi chạy lại.\n' +
        'Nếu muốn nghe trên địa chỉ khác, ghi vào remote.listen trong cấu hình.',
    );
  }
  return host;
}

export function buildAccess(remote: RemoteConfig, io: RemoteIo): RemoteAccess {
  return new RemoteAccess({
    runner: io.runner ?? runProcess,
    provider: remote.provider,
    ultraviewerPath: remote.ultraviewerPath,
    rustdeskPath: remote.rustdeskPath,
    platform: io.platform,
  });
}

export interface RunningRemote {
  url: string;
  deskName: string;
  deviceCount: number;
  close: () => Promise<void>;
}

/** Bắt đầu nghe lệnh từ điện thoại. Dùng chung cho zdesk serve và giao diện. */
export async function startRemote(remote: RemoteConfig, io: RemoteIo): Promise<RunningRemote> {
  const host = resolveListenHost(remote, io);
  const store = new StateStore(remote.stateFile);
  const state = await store.load();
  const runner = io.runner ?? runProcess;
  const agent = new RemoteAgent({
    store,
    power: new PowerController({ runner, platform: io.platform, delaySeconds: remote.powerDelaySeconds }),
    access: buildAccess(remote, io),
    log: io.out,
  });
  let server: import('node:http').Server;
  try {
    ({ server } = await startServer(agent, host, remote.port));
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'EADDRINUSE') {
      throw new RemoteSetupError(`Cổng ${remote.port} đang bận. Có thể Z Desk đã đang nhận lệnh ở chế độ chạy nền.`);
    }
    throw error;
  }
  const address = server.address() as import('node:net').AddressInfo;
  const shown = address.family === 'IPv6' ? `[${address.address}]` : address.address;
  let closed = false;
  return {
    url: `http://${shown}:${address.port}`,
    deskName: state.deskName,
    deviceCount: state.devices.length,
    close: async () => {
      if (closed) return;
      closed = true;
      await new Promise<void>((resolve) => server.close(() => resolve()));
      server.closeAllConnections();
    },
  };
}

export interface ServeOptions {
  /**
   * Gắn thêm thứ chạy cùng việc nhận lệnh (ví dụ biểu tượng ở khay hệ thống). Nhận hàm dừng,
   * trả về hàm dọn dẹp khi dừng.
   */
  attach?: (running: RunningRemote, stop: () => void) => Promise<(() => Promise<void> | void) | undefined>;
}

/** zdesk serve: nghe lệnh từ điện thoại cho tới khi Owner bấm Ctrl+C. */
export async function serve(remote: RemoteConfig, io: RemoteIo, options: ServeOptions = {}): Promise<void> {
  const running = await startRemote(remote, io);
  io.out(`Z Desk đang nghe lệnh tại ${running.url} (máy "${running.deskName}", ${running.deviceCount} điện thoại đã ghép cặp).`);
  if (running.deviceCount === 0) io.out('Chưa có điện thoại nào. Mở thêm một cửa sổ và chạy zdesk pair để ghép cặp.');
  io.out('Bấm Ctrl+C để dừng.');
  let stopFromControl: () => void = () => {};
  const stoppedByControl = new Promise<void>((resolve) => {
    stopFromControl = resolve;
  });
  const control = await startControl(remote.stateFile, () => stopFromControl());
  let detach: (() => Promise<void> | void) | undefined;
  try {
    detach = await options.attach?.(running, () => stopFromControl());
  } catch (error) {
    io.err(`Không gắn được phần phụ: ${(error as Error).message}`);
  }
  await new Promise<void>((resolve) => {
    const stop = () => resolve();
    void stoppedByControl.then(stop);
    if (io.signal) {
      if (io.signal.aborted) return resolve();
      io.signal.addEventListener('abort', stop, { once: true });
    } else {
      process.once('SIGINT', stop);
      process.once('SIGTERM', stop);
    }
  });
  await detach?.();
  await control.close();
  await running.close();
  io.out('Z Desk đã dừng nhận lệnh.');
}

export interface Pairing {
  code: PairingCode;
  expiresAt: number;
  wake?: WakeTarget;
  /** Z Desk có đang nghe ở địa chỉ trong mã không. */
  reachable: boolean;
}

/** Tạo mã ghép cặp dùng một lần. Dùng chung cho zdesk pair và giao diện. */
export async function createPairing(remote: RemoteConfig, io: RemoteIo): Promise<Pairing> {
  const host = resolveListenHost(remote, io);
  const store = new StateStore(remote.stateFile);
  const { state, pending } = await store.openPairing();
  const wake = guessWakeTarget(io.interfaces, remote.wakeMac);
  const code: PairingCode = {
    v: 1,
    t: 'petserve-zdesk',
    name: state.deskName,
    host,
    port: remote.port,
    token: pending.token,
    deskKey: state.desk.publicKey,
    ...(wake ? { wake: { mac: wake.mac, broadcast: wake.broadcast } } : {}),
  };
  return { code, expiresAt: pending.expiresAt, wake, reachable: await ping(host, remote.port) };
}

/** zdesk pair: tạo mã ghép cặp dùng một lần, hiện thành mã QR. */
export async function pair(remote: RemoteConfig, io: RemoteIo): Promise<PairingCode> {
  const { code, wake, reachable } = await createPairing(remote, io);
  if (io.onPairingCode) io.onPairingCode(code);
  else qrcode.generate(JSON.stringify(code), { small: true }, (qr) => io.out(qr));
  io.out(`Mở PetServe Z trên điện thoại, chọn Ghép cặp máy tính và quét mã này. Mã dùng một lần, hết hạn sau ${PAIRING_TTL_MS / 60_000} phút.`);
  if (wake) io.out(`Bật máy từ xa sẽ gửi tới card "${wake.interfaceName}" (${wake.mac}). Sai card thì ghi remote.wakeMac trong cấu hình.`);
  else io.out('Không tìm thấy card mạng dây để bật máy từ xa. Ghi remote.wakeMac trong cấu hình nếu máy cắm dây mạng.');
  if (!reachable) io.err(`Chưa thấy Z Desk nghe ở ${code.host}:${code.port}. Mở một cửa sổ khác và chạy zdesk serve trước khi quét mã.`);
  return code;
}

export async function listDevices(remote: RemoteConfig, io: RemoteIo): Promise<void> {
  const state = await new StateStore(remote.stateFile).load();
  if (state.devices.length === 0) io.out('(chưa có điện thoại nào ghép cặp)');
  for (const device of state.devices) io.out(`${device.id}\t${device.name}\tghép ${device.pairedAt.slice(0, 10)}`);
}

export async function unpair(remote: RemoteConfig, id: string, io: RemoteIo): Promise<boolean> {
  const removed = await new StateStore(remote.stateFile).removeDevice(id);
  if (removed) io.out(`Đã gỡ điện thoại ${id}. Điện thoại đó không gửi lệnh tới máy này được nữa.`);
  else io.err(`Không có điện thoại ${id}. Xem danh sách bằng zdesk devices.`);
  return removed;
}

/**
 * zdesk remote-check: thử đọc ID UltraViewer ngay trên máy tính (không đọc mật khẩu).
 * Khi chưa nhận ra ID, chữ chỉ hiện hình dạng (9 cho số, a cho chữ) để Owner gửi kết quả khi cần.
 */
export async function remoteCheck(remote: RemoteConfig, io: RemoteIo): Promise<boolean> {
  const access = buildAccess(remote, io);
  const ultra = await access.findExe('ultraviewer');
  const rust = await access.findExe('rustdesk');
  io.out(`UltraViewer: ${ultra ?? (remote.ultraviewerPath ? `không thấy trong ${remote.ultraviewerPath}` : 'không thấy')}`);
  io.out(`RustDesk:    ${rust ?? 'không thấy'}`);
  if (!ultra) {
    io.out('Nếu đã cài UltraViewer, chọn thư mục cài ở thẻ UltraViewer trong cửa sổ Z Desk.');
    return Boolean(rust);
  }
  let read: Awaited<ReturnType<RemoteAccess['readUltraViewer']>>;
  try {
    read = await access.readUltraViewer(ultra);
  } catch (error) {
    io.out(error instanceof Error ? error.message : String(error));
    return false;
  }
  if (read.hidden) {
    io.out('UltraViewer đang chạy nhưng cửa sổ đang ẩn (thu nhỏ xuống khay). Mở cửa sổ UltraViewer lên rồi kiểm tra lại.');
    return false;
  }
  if (read.elements.length === 0) {
    io.out('UltraViewer chưa mở. Mở UltraViewer rồi kiểm tra lại.');
    return false;
  }
  if (read.id) {
    io.out(`Đọc được ID ${read.id}. Z Desk không đọc mật khẩu: dùng mật khẩu riêng bạn đặt trong UltraViewer.`);
    await new StateStore(remote.stateFile).rememberRemote('ultraviewer', read.id).catch(() => undefined);
    return true;
  }
  io.out('Chưa nhận ra ID. Các phần tử đọc được (chữ đã đổi thành hình dạng):');
  for (const e of read.elements.slice(0, 60)) {
    io.out(`  ${e.type ?? '?'}\tid=${e.id ?? ''}\t"${shapeOf((e.value ?? e.name ?? '').trim())}"`);
  }
  return false;
}

export async function ping(host: string, port: number): Promise<boolean> {
  try {
    const shown = host.includes(':') ? `[${host}]` : host;
    const res = await fetch(`http://${shown}:${port}/v1/ping`, { signal: AbortSignal.timeout(1500) });
    return res.ok;
  } catch {
    return false;
  }
}
