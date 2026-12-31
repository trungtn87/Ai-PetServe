import { randomBytes } from 'node:crypto';
import { b64url, fromB64url, signBytes, verifyBytes, type Ed25519Pair } from './crypto.js';
import { RemoteError } from './errors.js';

/**
 * Giao thức R1, phiên bản 1.
 *
 * Mọi gói đi giữa điện thoại và Z Desk có dạng { payload, sig }:
 * - payload: JSON mã UTF-8 rồi base64url. Chữ ký tính trên đúng các byte này,
 *   nên hai bên không cần sắp xếp khóa JSON giống nhau.
 * - sig: chữ ký Ed25519 của bên gửi, base64url.
 */
export interface Envelope {
  payload: string;
  sig: string;
}

export const PROTOCOL_VERSION = 1;
/** Lệnh cũ hơn hoặc lệch giờ quá mức này bị từ chối. */
export const MAX_CLOCK_SKEW_MS = 120_000;
export const MAX_BODY_BYTES = 16 * 1024;

export const ACTIONS = [
  'status',
  'power.shutdown',
  'power.restart',
  'power.sleep',
  'power.cancel',
  'remote.open',
  'file.create','file.list','file.music','file.read','file.write','file.finish','file.cancel','file.ack',
  'assistant.capabilities', 'assistant.list', 'assistant.propose', 'assistant.confirm',
  'draft.submit', 'draft.list', 'draft.get', 'draft.revise', 'draft.review', 'draft.cancel',
  // Câu hỏi từ Chat, AI trên PC trả lời bằng chữ.
  'chat.ready', 'chat.ask', 'chat.get', 'chat.cancel',
  'job.submit',
  'job.status',
  'job.decide',
  'job.cancel',
  'notice.list',
  'notice.ack',
  'memory.sync',
] as const;
export type Action = (typeof ACTIONS)[number];

export interface PairRequest {
  v: 1;
  kind: 'pair';
  token: string;
  deviceId: string;
  name: string;
  signKey: string;
  issuedAt: number;
}

export interface CommandRequest {
  v: 1;
  kind: 'command';
  id: string;
  deviceId: string;
  issuedAt: number;
  action: Action;
  /** Khóa X25519 của điện thoại, bắt buộc khi câu trả lời có bí mật (remote.open). */
  replyKey?: string;
  /** Tham số của lệnh job.* (D4), nằm trong phần có chữ ký. */
  params?: Record<string, unknown>;
}

export interface ResultPayload {
  v: 1;
  kind: 'result';
  /** id của lệnh được trả lời, hoặc "pair" khi trả lời ghép cặp. */
  re: string;
  ok: boolean;
  at: number;
  result?: unknown;
  error?: { code: string; message: string };
}

/** Nội dung mã QR ghép cặp, điện thoại đọc để biết máy ở đâu và khóa nào là của máy. */
export interface PairingCode {
  v: 1;
  t: 'petserve-zdesk';
  name: string;
  host: string;
  port: number;
  token: string;
  deskKey: string;
  wake?: { mac: string; broadcast: string };
}

export function encodeEnvelope(signer: Ed25519Pair, payload: object): Envelope {
  const bytes = Buffer.from(JSON.stringify(payload), 'utf8');
  return { payload: b64url(bytes), sig: signBytes(signer, bytes) };
}

/** Tách gói và đọc JSON, chưa kiểm tra chữ ký (vì cần biết thiết bị nào gửi trước). */
export function decodeEnvelope(body: unknown): { bytes: Buffer; data: Record<string, unknown> } {
  if (!isObject(body) || typeof body.payload !== 'string' || typeof body.sig !== 'string') {
    throw new RemoteError('BAD_REQUEST', 'Gói lệnh thiếu payload hoặc sig.');
  }
  let bytes: Buffer;
  let data: unknown;
  try {
    bytes = fromB64url(body.payload);
    data = JSON.parse(bytes.toString('utf8'));
  } catch {
    throw new RemoteError('BAD_REQUEST', 'payload không phải JSON mã base64url.');
  }
  if (!isObject(data) || data.v !== PROTOCOL_VERSION) {
    throw new RemoteError('BAD_REQUEST', `Chỉ hỗ trợ giao thức phiên bản ${PROTOCOL_VERSION}.`);
  }
  return { bytes, data };
}

export function requireSignature(publicKey: string, bytes: Buffer, sig: string): void {
  if (!verifyBytes(publicKey, bytes, sig)) {
    throw new RemoteError('BAD_SIGNATURE', 'Chữ ký không khớp với điện thoại đã ghép cặp.', 401);
  }
}

export function parsePairRequest(data: Record<string, unknown>): PairRequest {
  if (data.kind !== 'pair') throw new RemoteError('BAD_REQUEST', 'Cần gói kind "pair".');
  const token = str(data.token, 'token', 8, 64);
  const deviceId = str(data.deviceId, 'deviceId', 8, 64);
  if (!/^[A-Za-z0-9_-]+$/.test(deviceId)) throw new RemoteError('BAD_REQUEST', 'deviceId chỉ gồm chữ, số, "-" và "_".');
  const name = str(data.name, 'name', 1, 60);
  const signKey = str(data.signKey, 'signKey', 43, 43);
  return { v: 1, kind: 'pair', token, deviceId, name, signKey, issuedAt: num(data.issuedAt, 'issuedAt') };
}

export function parseCommandRequest(data: Record<string, unknown>): CommandRequest {
  if (data.kind !== 'command') throw new RemoteError('BAD_REQUEST', 'Cần gói kind "command".');
  const action = data.action;
  if (typeof action !== 'string' || !(ACTIONS as readonly string[]).includes(action)) {
    throw new RemoteError('UNKNOWN_ACTION', `Z Desk chưa biết lệnh "${String(action)}".`);
  }
  const command: CommandRequest = {
    v: 1,
    kind: 'command',
    id: str(data.id, 'id', 8, 64),
    deviceId: str(data.deviceId, 'deviceId', 8, 64),
    issuedAt: num(data.issuedAt, 'issuedAt'),
    action: action as Action,
  };
  if (data.replyKey !== undefined) command.replyKey = str(data.replyKey, 'replyKey', 43, 43);
  if (data.params !== undefined) {
    if (!isObject(data.params)) throw new RemoteError('BAD_REQUEST', 'params phải là một đối tượng JSON.');
    command.params = data.params;
  }
  return command;
}

export function checkFreshness(issuedAt: number, now: number, notBefore: number): void {
  if (Math.abs(now - issuedAt) > MAX_CLOCK_SKEW_MS) {
    throw new RemoteError('STALE', 'Lệnh đã cũ hoặc đồng hồ điện thoại và máy tính lệch quá 2 phút.', 401);
  }
  if (issuedAt < notBefore) {
    throw new RemoteError('STALE', 'Lệnh được gửi trước khi Z Desk khởi động lại, hãy gửi lại.', 401);
  }
}

/** Nhớ id lệnh trong khoảng thời gian còn hợp lệ để không chạy lại cùng một lệnh. */
export class ReplayGuard {
  private readonly seen = new Map<string, number>();

  check(key: string, now: number): void {
    for (const [k, at] of this.seen) if (now - at > 2 * MAX_CLOCK_SKEW_MS) this.seen.delete(k);
    if (this.seen.has(key)) throw new RemoteError('REPLAY', 'Lệnh này đã được nhận rồi.', 409);
    this.seen.set(key, now);
  }
}

export function newId(): string {
  return b64url(randomBytes(12));
}

function str(value: unknown, field: string, min: number, max: number): string {
  if (typeof value !== 'string' || value.length < min || value.length > max) {
    throw new RemoteError('BAD_REQUEST', `${field} phải là chuỗi dài ${min === max ? min : `${min} đến ${max}`} ký tự.`);
  }
  return value;
}

function num(value: unknown, field: string): number {
  if (typeof value !== 'number' || !Number.isSafeInteger(value) || value <= 0) {
    throw new RemoteError('BAD_REQUEST', `${field} phải là thời điểm tính bằng mili giây.`);
  }
  return value;
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}
