import { officeFor, type OfficeStore } from '../office/store.js';
import { AssistantRuntime, unavailable } from '../assistants/runtime.js';
import { redact } from '../agent/driveMemory.js';
import qrcode from 'qrcode-terminal';
import type { RemoteConfig, ZDeskConfig } from '../config.js';
import { JobStore } from '../agent/jobs.js';
import { AgentService, viewJob } from '../agent/service.js';
import { builtinTools } from '../agent/tools.js';
import { NoticeStore } from '../notices/store.js';
import { SharedMemory } from '../memory/service.js';
import { MemoryStore } from '../memory/store.js';
import { noticePortOf, startNoticeServer } from '../notices/local.js';
import path from 'node:path';
import { RemoteAgent } from './agent.js';
import { Transfers } from './transfers.js';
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

/** Kho Điều Z nhớ nằm cạnh tệp trạng thái, ngoài Git. */
export const memoryFile = (remote: RemoteConfig) => path.join(path.dirname(remote.stateFile), 'zdesk.memory.json');

export interface RunningRemote {
  url: string;
  deskName: string;
  deviceCount: number;
  /** Hàng việc AI (D2), có khi cấu hình được đưa vào. */
  jobs?: AgentService;
  assistants?: AssistantRuntime;
  memory?: SharedMemory;
  close: () => Promise<void>;
}

export interface RemoteExtras {
  /** Đọc cấu hình đầy đủ để bật hàng việc AI. Không có thì chỉ nhận lệnh R1. */
  config?: () => Promise<ZDeskConfig>;
  /** Test đặt đồng hồ cho hàng thông báo. */
  now?: () => number;
  /** Test thay phần tạo hàng việc (model giả, server giả). */
  agentOptions?: Partial<ConstructorParameters<typeof AgentService>[0]>;
}

/** Bắt đầu nghe lệnh từ điện thoại. Dùng chung cho zdesk serve và giao diện. */
export async function startRemote(remote: RemoteConfig, io: RemoteIo, extras: RemoteExtras = {}): Promise<RunningRemote> {
  const host = resolveListenHost(remote, io);
  const store = new StateStore(remote.stateFile);
  const state = await store.load();
  const runner = io.runner ?? runProcess;
  // Một bộ điều khiển nguồn dùng chung cho lệnh R1 và AI, để không có hai lệnh tắt máy cùng chờ.
  const power = new PowerController({ runner, platform: io.platform, delaySeconds: remote.powerDelaySeconds });
  const access = buildAccess(remote, io);
  const notices = new NoticeStore(remote.noticesFile ?? path.join(path.dirname(remote.stateFile), 'zdesk.notices.json'), extras.now);
  const knownSecrets = async () => {
    const current = await store.load();
    return [current.desk.privateKey, current.lastRemote?.id ?? '', current.pending?.token ?? '', current.localCode ?? ''];
  };
  const memory = extras.config ? new SharedMemory({
    store: new MemoryStore(memoryFile(remote)),
    folder: async () => (await extras.config!()).memory?.driveFolder,
    now: extras.now,
    log: io.err,
  }) : undefined;
  let jobs: AgentService | undefined;
  let office: OfficeStore | undefined;
  if (extras.config) {
    const first = await extras.config();
    if (first.file) office = officeFor(first.file);
    const load = async () => {
      const config = await extras.config!();
      return { agent: config.agent, servers: [...config.servers.values()], memory: config.memory };
    };
    jobs = new AgentService({
      load,
      store: new JobStore(first.agent.jobsFile),
      deskName: state.deskName,
      recall: (query) => memory!.forPrompt(query),
      builtins: () =>
        builtinTools({
          power,
          deskName: state.deskName,
          notify: async ({ tieuDe, noiDung, gap }) =>
            (await notices.add({ nguon: 'z-desk-ai', muc: gap ? 'gap' : 'thuong', tieuDe, noiDung }, await knownSecrets())).status,
          openRemote: async () => {
            const opened = await access.open();
            await store.rememberRemote(opened.provider, opened.id).catch(() => undefined);
            return { provider: opened.provider, id: opened.id };
          },
        }),
      log: io.out,
      knownSecrets: async () => {
        const current = await store.load();
        return [current.desk.privateKey, current.lastRemote?.id ?? '', current.pending?.token ?? ''];
      },
      ...extras.agentOptions,
    });
    await jobs.start();
  }
  // Z Desk tự báo: việc chờ duyệt (mọi nguồn), việc từ điện thoại xong hoặc lỗi. Tắt bằng remote.noticeAuto: false.
  const unwatch = remote.noticeAuto === false ? undefined : jobs?.onChange(autoNotices(notices, knownSecrets, io.err));
  let noticeServer: Awaited<ReturnType<typeof startNoticeServer>> | undefined;
  try {
    noticeServer = await startNoticeServer({ store: notices, state: store, port: noticePortOf(remote), log: io.out, knownSecrets });
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== 'EADDRINUSE') throw error;
    io.err(`Cổng thông báo ${noticePortOf(remote)} đang bận, zdesk notify tạm không dùng được. Đổi remote.noticePort nếu cần.`);
  }
  const assistants = jobs && extras.config ? new AssistantRuntime(store, {
    jobs, now:extras.now, recall: (query) => memory!.forPrompt(query), shared: memory,
    // Trợ lý chỉ gửi hồ sơ, tin của Owner và phần Điều Z nhớ cho CLI, không gọi công cụ MCP nên không mang dữ liệu server riêng tư.
    // Chỉ chặn khi một việc thực sự đưa dữ liệu riêng tư cho CLI. Hiện chưa có đường nào làm vậy.
    privateMcp: async () => false,
    notify:remote.noticeAuto === false ? undefined : async () => {
      await notices.add({ nguon:'z-desk', muc:'thuong', tieuDe:'Z Desk', noiDung:'Mở Máy tính để xem tiến độ báo cáo.' },[]);
    },
  }, office) : undefined;
  const endpoints: ConstructorParameters<typeof RemoteAgent>[0] = {
    store, power, access, jobs, notices, memory, transfers: new Transfers(remote.stateFile+'.files'), log: io.out,
  };
  const agent = new RemoteAgent(endpoints);
  let server: import('node:http').Server;
  try {
    ({ server } = await startServer(agent, host, remote.port));
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'EADDRINUSE') {
      throw new RemoteSetupError(`Cổng ${remote.port} đang bận. Có thể Z Desk đã đang nhận lệnh ở chế độ chạy nền.`);
    }
    throw error;
  }
  // Chỉ khởi động bot sau khi đã giữ được cổng. Không để sổ mới hỏng chặn D2.
  let ready = false;
  if (assistants) {
    try { await assistants.start(); endpoints.assistants = assistants; ready = true; }
    catch { io.err('Không mở được sổ trợ lý. Kiểm tra tài khoản Windows.'); }
  }
  memory?.start();
  const address = server.address() as import('node:net').AddressInfo;
  const shown = address.family === 'IPv6' ? `[${address.address}]` : address.address;
  let closed = false;
  return {
    url: `http://${shown}:${address.port}`,
    deskName: state.deskName,
    deviceCount: state.devices.length,
    jobs, assistants:ready ? assistants : undefined, memory,
    close: async () => {
      if (closed) return;
      closed = true;
      unwatch?.();
      await noticeServer?.close();
      if (ready) await assistants?.close();
      await jobs?.close();
      await memory?.close();
      await new Promise<void>((resolve) => server.close(() => resolve()));
      server.closeAllConnections();
    },
  };
}

/** Nghe thay đổi của việc AI, xếp tin khi cần Owner chú ý. Mỗi bước duyệt và mỗi việc chỉ báo một lần. */
export function autoNotices(
  notices: NoticeStore,
  knownSecrets: () => Promise<string[]>,
  err: (line: string) => void,
): (job: import('../agent/jobs.js').Job) => void {
  const told = new Set<string>();
  return (job) => {
    let key: string | undefined;
    let tieuDe = '';
    let noiDung = '';
    if (job.state === 'waiting' && job.approval) {
      key = `${job.id}:${job.approval.id}`;
      tieuDe = 'Việc cần bạn duyệt';
      noiDung = `${job.approval.title}: ${job.approval.detail}`;
    } else if (job.source === 'phone' && (job.state === 'done' || job.state === 'failed')) {
      key = `${job.id}:${job.state}`;
      tieuDe = job.state === 'done' ? 'Z đã xong việc' : 'Việc của Z bị lỗi';
      noiDung = job.state === 'done' ? job.result ?? '' : job.error ?? '';
    }
    if (!key || told.has(key)) return;
    told.add(key);
    void knownSecrets()
      .then((secrets) => notices.add({ nguon: 'z-desk', muc: 'thuong', tieuDe, noiDung }, secrets))
      .catch((error: Error) => err(`Không xếp được thông báo tự động: ${error.message}`));
  };
}

export interface ServeOptions {
  /**
   * Gắn thêm thứ chạy cùng việc nhận lệnh (ví dụ biểu tượng ở khay hệ thống). Nhận hàm dừng,
   * trả về hàm dọn dẹp khi dừng.
   */
  attach?: (running: RunningRemote, stop: () => void) => Promise<(() => Promise<void> | void) | undefined>;
  extras?: RemoteExtras;
}

/** Việc cửa sổ Z Desk gọi qua cổng điều khiển: giao, xem, duyệt, dừng. */
export function jobRoutes(jobs: AgentService) {
  const id = (body: Record<string, unknown>, key: string): string => {
    const v = body[key];
    if (typeof v !== 'string' || v.length === 0) throw new Error(`Thiếu ${key}.`);
    return v;
  };
  return {
    list: async () => {
      const list = await jobs.list();
      return { jobs: list.map((j) => viewJob(j, 40)), claudeUsed: await jobs.claudeUsed() };
    },
    get: async (body: Record<string, unknown>) => ({ job: viewJob(await jobs.get(id(body, 'jobId')), 60) }),
    submit: async (body: Record<string, unknown>) => {
      if (typeof body.text !== 'string') throw new Error('Thiếu nội dung việc.');
      return { job: viewJob(await jobs.submit({ text: body.text, source: 'desk' })) };
    },
    decide: async (body: Record<string, unknown>) => {
      if (typeof body.approve !== 'boolean') throw new Error('Thiếu lựa chọn duyệt.');
      return { job: viewJob(await jobs.decide(id(body, 'jobId'), id(body, 'approvalId'), body.approve)) };
    },
    cancel: async (body: Record<string, unknown>) => ({ job: viewJob(await jobs.cancel(id(body, 'jobId'))) }),
    remove: async (body: Record<string, unknown>) => jobs.remove(id(body, 'jobId')),
  };
}

/** zdesk serve: nghe lệnh từ điện thoại cho tới khi Owner bấm Ctrl+C. */
export async function serve(remote: RemoteConfig, io: RemoteIo, options: ServeOptions = {}): Promise<void> {
  const running = await startRemote(remote, io, options.extras);
  io.out(redact(`Z Desk đang nghe lệnh tại ${running.url} (máy "${running.deskName}", ${running.deviceCount} điện thoại đã ghép cặp).`));
  if (running.deviceCount === 0) io.out('Chưa có điện thoại nào. Mở thêm một cửa sổ và chạy zdesk pair để ghép cặp.');
  io.out('Bấm Ctrl+C để dừng.');
  let stopFromControl: () => void = () => {};
  const stoppedByControl = new Promise<void>((resolve) => {
    stopFromControl = resolve;
  });
  const control = await startControl(remote.stateFile, () => stopFromControl(), running.jobs ? {
    ...jobRoutes(running.jobs),
    assistants: async p => running.assistants ? running.assistants.control(p) : unavailable(),
    memory: async p => running.memory!.control(p),
  } : {});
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
