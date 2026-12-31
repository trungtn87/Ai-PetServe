import { phoneOwner, type AssistantRuntime } from '../assistants/runtime.js';
import { timingSafeEqual } from 'node:crypto';
import { seal } from './crypto.js';
import { Transfers, shaBytes } from './transfers.js';
import { RemoteError } from './errors.js';
import { label, type PowerController } from './power.js';
import {
  checkFreshness,
  decodeEnvelope,
  encodeEnvelope,
  parseCommandRequest,
  parsePairRequest,
  ReplayGuard,
  requireSignature,
  type CommandRequest,
  type Envelope,
  type ResultPayload,
} from './protocol.js';
import type { RemoteAccess } from './remoteAccess.js';
import { MAX_JOB_TEXT, viewJob, type AgentService } from '../agent/service.js';
import type { NoticeStore } from '../notices/store.js';
import type { SharedMemory } from '../memory/service.js';
import { MAX_DEVICES, type PairedDevice, type RemoteState, type StateStore } from './state.js';

export interface AgentReply {
  status: number;
  body: Envelope;
  chunk?: Buffer;
}

export interface AgentOptions {
  store: StateStore;
  power: PowerController;
  access: RemoteAccess;
  /** Hàng việc D2. Không có thì lệnh job.* báo chưa bật. */
  jobs?: AgentService;
  assistants?: AssistantRuntime;
  transfers?: Transfers;
  /** Hàng thông báo từ máy tính. Không có thì notice.* báo chưa bật. */
  notices?: NoticeStore;
  /** Điều Z nhớ, dùng chung với điện thoại. */
  memory?: SharedMemory;
  now?: () => number;
  /** Ghi một dòng cho mỗi lệnh. Không bao giờ chứa mật khẩu hay mã ghép cặp. */
  log?: (line: string) => void;
}

const FAILURE_WINDOW_MS = 60_000;
const FAILURE_LIMIT = 10;

/**
 * Xử lý gói từ điện thoại, độc lập với HTTP để test dễ.
 * Thứ tự kiểm tra: dạng gói, chặn dò mã, thiết bị đã ghép cặp, chữ ký, thời gian, chống gửi lại.
 */
export class RemoteAgent {
  private readonly now: () => number;
  private readonly startedAt: number;
  private readonly replay = new ReplayGuard();
  private failures: number[] = [];

  constructor(private readonly options: AgentOptions) {
    this.now = options.now ?? Date.now;
    this.startedAt = this.now();
  }

  pair(body: unknown): Promise<AgentReply> {
    return this.options.store.exclusive(() => this.pairOnce(body));
  }

  private async pairOnce(body: unknown): Promise<AgentReply> {
    const state = await this.options.store.load();
    try {
      this.checkRateLimit();
      const { bytes, data } = decodeEnvelope(body);
      const request = parsePairRequest(data);
      const pending = state.pending;
      if (!pending || pending.expiresAt <= this.now() || !sameToken(pending.token, request.token)) {
        this.fail();
        throw new RemoteError('PAIRING_CLOSED', 'Mã ghép cặp sai hoặc đã hết hạn. Chạy zdesk pair trên máy tính để lấy mã mới.', 403);
      }
      requireSignature(request.signKey, bytes, (body as Envelope).sig);
      checkFreshness(request.issuedAt, this.now(), 0);
      const others = state.devices.filter((d) => d.id !== request.deviceId);
      if (others.length >= MAX_DEVICES) {
        throw new RemoteError('BAD_REQUEST', `Đã ghép đủ ${MAX_DEVICES} điện thoại. Gỡ bớt bằng zdesk unpair.`, 409);
      }
      state.devices = [...others, { id: request.deviceId, name: request.name, signKey: request.signKey, pairedAt: new Date(this.now()).toISOString() }];
      delete state.pending;
      await this.options.store.save(state);
      this.log(`ghép cặp xong với "${request.name}"`);
      return this.ok(state, 'pair', { deskName: state.deskName, deskKey: state.desk.publicKey });
    } catch (error) {
      return this.error(state, 'pair', error);
    }
  }

  async command(body: unknown, readChunk?: () => Promise<Buffer>): Promise<AgentReply> {
    const state = await this.options.store.load();
    let command: CommandRequest | undefined;
    try {
      this.checkRateLimit();
      const { bytes, data } = decodeEnvelope(body);
      command = parseCommandRequest(data);
      const device = state.devices.find((d) => d.id === command!.deviceId);
      if (!device) {
        this.fail();
        throw new RemoteError('UNKNOWN_DEVICE', 'Điện thoại này chưa ghép cặp với máy tính.', 401);
      }
      try {
        requireSignature(device.signKey, bytes, (body as Envelope).sig);
      } catch (error) {
        this.fail();
        throw error;
      }
      checkFreshness(command.issuedAt, this.now(), this.startedAt - 1000);
      this.replay.check(`${device.id}:${command.id}`, this.now());
      if (readChunk && command.action !== 'file.read' && command.action !== 'file.write') {
        throw new RemoteError('UNKNOWN_ACTION', 'Đường dẫn /v1/file chỉ nhận file.read và file.write.');
      }
      if (command.action.startsWith('file.')) {
        if (!this.options.transfers) throw new RemoteError('UNKNOWN_ACTION', 'Chuyển tệp chưa bật.');
        const chunk = await readChunk?.();
        const data = await this.options.transfers.run(device.id, command.action, command.params ?? {}, chunk);
        if (Buffer.isBuffer(data)) return { ...this.ok(state, command.id, { sha: shaBytes(data) }), chunk: data };
        return this.ok(state, command.id, data);
      }
      const result = await this.run(command, device);
      await this.log(`${device.name}: ${command.action} xong`);
      return this.ok(state, command.id, result);
    } catch (error) {
      if (command) this.log(`${command.action} lỗi ${error instanceof RemoteError ? error.code : 'INTERNAL'}`);
      return this.error(state, command?.id ?? 'unknown', error);
    }
  }

  private async run(command: CommandRequest, device: PairedDevice): Promise<unknown> {
    const { power, access } = this.options;
    if (['assistant.', 'draft.', 'chat.'].some((group) => command.action.startsWith(group))) {
      const runtime = this.options.assistants;
      if (!runtime) throw new RemoteError('JOBS_OFF', 'Trợ lý Z Desk chưa bật trên PC.', 501);
      return runtime.desk.request(phoneOwner(device),command.action,command.params);
    }
    if (command.action.startsWith('job.')) return this.runJob(command, device);
    if (command.action.startsWith('notice.')) return this.runNotice(command);
    if (command.action === 'memory.sync') {
      if (!this.options.memory) throw new RemoteError('MEMORY_OFF', 'Z Desk trên máy này chưa bật Điều Z nhớ.', 501);
      return this.options.memory.remote(command.params ?? {});
    }
    switch (command.action) {
      case 'status': {
        const pending = power.pending();
        return { power: pending ? { kind: pending.kind, at: pending.at } : null };
      }
      case 'power.shutdown':
      case 'power.restart':
      case 'power.sleep': {
        const kind = command.action.slice('power.'.length) as 'shutdown' | 'restart' | 'sleep';
        const pending = await power.schedule(kind);
        return { kind: pending.kind, at: pending.at, message: `Máy sẽ ${label(kind)} lúc ${new Date(pending.at).toLocaleTimeString('vi-VN')}.` };
      }
      case 'power.cancel':
        return { cancelled: await power.cancel() };
      case 'remote.open': {
        if (!command.replyKey) throw new RemoteError('BAD_REQUEST', 'Lệnh remote.open cần replyKey để gói kết quả.');
        let credentials;
        try {
          credentials = await access.open();
        } catch (error) {
          throw await this.withLastId(error);
        }
        await this.options.store.rememberRemote(credentials.provider, credentials.id, this.now()).catch(() => undefined);
        const opened = credentials.password === undefined ? { id: credentials.id } : { id: credentials.id, password: credentials.password };
        const secret = seal(command.replyKey, Buffer.from(JSON.stringify(opened), 'utf8'));
        return { provider: credentials.provider, secret };
      }
    }
    return undefined;
  }

  /** Lệnh giao việc D4. Tham số nằm trong phần có chữ ký nên đã được kiểm tra cùng lệnh. */
  private async runJob(command: CommandRequest, device: { id: string; name: string }): Promise<unknown> {
    const jobs = this.options.jobs;
    if (!jobs) throw new RemoteError('JOBS_OFF', 'Z Desk trên máy này chưa bật giao việc cho AI. Cập nhật Z Desk rồi bật nhận lệnh lại.', 501);
    const p = command.params ?? {};
    const text = (key: string, min: number, max: number): string => {
      const v = p[key];
      if (typeof v !== 'string' || v.length < min || v.length > max) {
        throw new RemoteError('BAD_REQUEST', `params.${key} phải là chuỗi dài ${min} đến ${max} ký tự.`);
      }
      return v;
    };
    switch (command.action) {
      case 'job.submit': {
        const job = await jobs.submit({
          text: text('text', 1, MAX_JOB_TEXT),
          requestId: text('requestId', 8, 64),
          source: 'phone',
          deviceId: device.id,
          deviceName: device.name,
        });
        return { job: viewJob(job) };
      }
      case 'job.status': {
        const job = p.jobId === undefined ? await jobs.latest(device.id) : await jobs.get(text('jobId', 4, 64), device.id);
        return { job: job ? viewJob(job) : null };
      }
      case 'job.decide': {
        if (typeof p.approve !== 'boolean') throw new RemoteError('BAD_REQUEST', 'params.approve phải là true hoặc false.');
        const job = await jobs.decide(text('jobId', 4, 64), text('approvalId', 4, 64), p.approve, device.id);
        this.log(`${device.name}: ${p.approve ? 'duyệt' : 'từ chối'} một bước của việc ${job.id}`);
        return { job: viewJob(job) };
      }
      case 'job.cancel': {
        const job = await jobs.cancel(text('jobId', 4, 64), device.id);
        return { job: viewJob(job) };
      }
      default:
        throw new RemoteError('UNKNOWN_ACTION', `Z Desk chưa biết lệnh "${command.action}".`);
    }
  }

  /** notice.list { since } trả tin chưa nhận; notice.ack { ids } đánh dấu đã nhận. Tham số nằm trong phần có chữ ký. */
  private async runNotice(command: CommandRequest): Promise<unknown> {
    const notices = this.options.notices;
    if (!notices) throw new RemoteError('NOTICES_OFF', 'Z Desk trên máy này chưa bật thông báo cho điện thoại. Cập nhật Z Desk rồi bật nhận lệnh lại.', 501);
    const p = command.params ?? {};
    if (command.action === 'notice.list') {
      const since = p.since === undefined ? 0 : p.since;
      if (typeof since !== 'number' || !Number.isFinite(since) || since < 0) throw new RemoteError('BAD_REQUEST', 'params.since phải là thời điểm tính bằng mili giây.');
      return notices.list(since);
    }
    const ids = p.ids;
    if (!Array.isArray(ids) || ids.length > 200 || ids.some((id) => typeof id !== 'string' || id.length < 1 || id.length > 64)) {
      throw new RemoteError('BAD_REQUEST', 'params.ids phải là danh sách tối đa 200 mã tin.');
    }
    return notices.ack(ids as string[]);
  }

  /** Không đọc được ID mới thì kèm ID lần trước vào lời báo, để vẫn kết nối được. */
  private async withLastId(error: unknown): Promise<unknown> {
    if (!(error instanceof RemoteError)) return error;
    const last = (await this.options.store.load().catch(() => undefined))?.lastRemote;
    if (!last) return error;
    const when = new Date(last.at).toLocaleString('vi-VN', { hour: '2-digit', minute: '2-digit', day: '2-digit', month: '2-digit' });
    return new RemoteError(error.code, `${error.message} ID đọc được lần trước: ${last.id} (lúc ${when}).`, error.status);
  }

  private ok(state: RemoteState, re: string, result: unknown): AgentReply {
    const payload: ResultPayload = { v: 1, kind: 'result', re, ok: true, at: this.now(), result };
    return { status: 200, body: encodeEnvelope(state.desk, payload) };
  }

  private error(state: RemoteState, re: string, error: unknown): AgentReply {
    const known = error instanceof RemoteError ? error : new RemoteError('COMMAND_FAILED', 'Z Desk gặp lỗi không mong đợi.', 500);
    if (!(error instanceof RemoteError)) this.log(`lỗi không mong đợi: ${(error as Error).message}`);
    const payload: ResultPayload = { v: 1, kind: 'result', re, ok: false, at: this.now(), error: { code: known.code, message: known.message } };
    return { status: known.status, body: encodeEnvelope(state.desk, payload) };
  }

  private fail(): void {
    this.failures.push(this.now());
  }

  private checkRateLimit(): void {
    const now = this.now();
    this.failures = this.failures.filter((at) => now - at < FAILURE_WINDOW_MS);
    if (this.failures.length >= FAILURE_LIMIT) {
      throw new RemoteError('RATE_LIMITED', 'Có quá nhiều lệnh sai trong một phút. Z Desk tạm ngừng nhận, thử lại sau.', 429);
    }
  }

  private async log(line: string): Promise<void> {
    await this.options.log?.(`${new Date(this.now()).toISOString()} ${line}`);
  }
}

function sameToken(a: string, b: string): boolean {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
}
