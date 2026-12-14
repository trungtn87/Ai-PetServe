import { timingSafeEqual } from 'node:crypto';
import { seal } from './crypto.js';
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
import { MAX_DEVICES, type RemoteState, type StateStore } from './state.js';

export interface AgentReply {
  status: number;
  body: Envelope;
}

export interface AgentOptions {
  store: StateStore;
  power: PowerController;
  access: RemoteAccess;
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

  async pair(body: unknown): Promise<AgentReply> {
    const state = await this.options.store.load();
    try {
      this.checkRateLimit();
      const { bytes, data } = decodeEnvelope(body);
      const request = parsePairRequest(data);
      const pending = state.pending;
      if (!pending || pending.expiresAt < this.now() || !sameToken(pending.token, request.token)) {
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

  async command(body: unknown): Promise<AgentReply> {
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
      const result = await this.run(command);
      this.log(`${device.name}: ${command.action} xong`);
      return this.ok(state, command.id, result);
    } catch (error) {
      if (command) this.log(`${command.action} lỗi ${error instanceof RemoteError ? error.code : 'INTERNAL'}`);
      return this.error(state, command?.id ?? 'unknown', error);
    }
  }

  private async run(command: CommandRequest): Promise<unknown> {
    const { power, access } = this.options;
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

  private log(line: string): void {
    this.options.log?.(`${new Date(this.now()).toISOString()} ${line}`);
  }
}

function sameToken(a: string, b: string): boolean {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
}
