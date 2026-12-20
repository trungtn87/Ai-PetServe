/**
 * Kiểu dữ liệu chung của AI trên máy tính (D2). Lịch sử một việc giữ ở dạng trung lập để đổi
 * được giữa Gemini và Claude; lượt trả lời của model giữ thêm bản gốc để gửi lại đúng như nhận.
 */

export type Vendor = 'gemini' | 'claude';

export interface ToolCall {
  /** Mã của lượt gọi, do model đặt hoặc Z Desk tự đặt. */
  id: string;
  name: string;
  args: Record<string, unknown>;
}

export interface ToolOutput {
  callId: string;
  name: string;
  output: string;
  isError: boolean;
}

export type Turn =
  | { role: 'user'; text: string }
  | {
      role: 'assistant';
      text: string;
      calls: ToolCall[];
      vendor: Vendor;
      model: string;
      /** Phần gốc model trả về (parts của Gemini hoặc content của Claude), gửi lại nguyên vẹn. */
      raw: unknown;
    }
  | { role: 'tool'; results: ToolOutput[] };

/** Công cụ như model thấy: tên, mô tả và JSON Schema của tham số. */
export interface ToolSpec {
  name: string;
  description: string;
  schema: Record<string, unknown>;
}

export interface ModelRequest {
  system: string;
  turns: Turn[];
  tools: ToolSpec[];
  signal?: AbortSignal;
}

export interface ModelReply {
  text: string;
  calls: ToolCall[];
  raw: unknown;
}

export interface ModelClient {
  vendor: Vendor;
  model: string;
  send: (request: ModelRequest) => Promise<ModelReply>;
}

/**
 * Lỗi khi gọi model.
 * - fallback: chuyển sang model kế tiếp (không tìm thấy model, hết hạn mức, lỗi máy chủ, quá giờ).
 * - stop: dừng việc (mất mạng, khóa sai, yêu cầu sai, model từ chối).
 */
export class ModelError extends Error {
  constructor(
    readonly code: string,
    message: string,
    readonly kind: 'fallback' | 'stop',
    readonly status?: number,
  ) {
    super(message);
    this.name = 'ModelError';
  }
}

export type FetchLike = (url: string, init: { method: string; headers: Record<string, string>; body?: string; signal?: AbortSignal }) => Promise<{ status: number; text: () => Promise<string> }>;

export const MODEL_TIMEOUT_MS = 60_000;

/** Mất mạng thì dừng, chỉ quá giờ của riêng model mới chuyển dự phòng. */
export async function postJson(fetchFn: FetchLike, url: string, headers: Record<string, string>, body: unknown, signal: AbortSignal | undefined, who: string, method = 'POST'): Promise<{ status: number; data: unknown; text: string }> {
  const timeout = AbortSignal.timeout(MODEL_TIMEOUT_MS);
  const combined = signal ? AbortSignal.any([signal, timeout]) : timeout;
  let res: { status: number; text: () => Promise<string> };
  let text: string;
  try {
    res = await fetchFn(url, {
      method,
      headers: method === 'POST' ? { 'content-type': 'application/json; charset=utf-8', ...headers } : headers,
      ...(method === 'POST' ? { body: JSON.stringify(body) } : {}),
      signal: combined,
    });
    text = await res.text();
  } catch (error) {
    if (signal?.aborted) throw new ModelError('CANCELLED', 'Việc đã bị dừng.', 'stop');
    if (timeout.aborted) throw new ModelError('TIMEOUT', `${who} không trả lời trong ${MODEL_TIMEOUT_MS / 1000} giây.`, 'fallback');
    throw new ModelError('NETWORK', `Không gọi được ${who}: ${(error as Error).message}`, 'stop');
  }
  let data: unknown;
  try {
    data = text ? JSON.parse(text) : undefined;
  } catch {
    data = undefined;
  }
  return { status: res.status, data, text };
}

/** Đổi mã HTTP lỗi thành ModelError theo quy tắc của C1: khóa sai thì không chuyển model. */
export function httpError(who: string, status: number, data: unknown): ModelError {
  const detail = apiMessage(data);
  const tail = detail ? `: ${detail}` : '';
  if (status === 404) return new ModelError('MODEL_NOT_FOUND', `Không tìm thấy ${who} (404)${tail}`, 'fallback', status);
  if (status === 429) return new ModelError('RATE_LIMITED', `${who} báo hết hạn mức (429)${tail}`, 'fallback', status);
  if (status >= 500 || status === 408) return new ModelError('SERVER_ERROR', `${who} lỗi máy chủ (${status})${tail}`, 'fallback', status);
  if (status === 401 || status === 403) return new ModelError('BAD_KEY', `Khóa ${who} sai hoặc không có quyền (${status}).`, 'stop', status);
  return new ModelError('BAD_REQUEST', `${who} từ chối yêu cầu (${status})${tail}`, 'stop', status);
}

function apiMessage(data: unknown): string | undefined {
  const error = (data as { error?: { message?: unknown } } | undefined)?.error;
  const message = typeof error?.message === 'string' ? error.message : undefined;
  return message ? message.slice(0, 300) : undefined;
}

export function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}
