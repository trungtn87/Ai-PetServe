import type { JobStep, PendingApproval } from './jobs.js';
import { truncate, type AgentTool } from './tools.js';
import { ModelError, type ModelClient, type ModelReply, type ToolOutput, type Turn } from './types.js';

export type Decision = 'approved' | 'denied' | 'expired' | 'cancelled';

export interface LoopLimits {
  maxSteps: number;
  /** Thời gian làm việc tối đa, không tính lúc chờ Owner duyệt. */
  maxMs: number;
  approvalMs: number;
}

export interface LoopIo {
  step: (step: Omit<JobStep, 'at'>) => Promise<void>;
  ownerNote: (text: string) => Promise<void>;
  usedModel: (model: string) => Promise<void>;
  markPrivate: () => Promise<void>;
  /** Hiện thẻ duyệt và chờ Owner trả lời. */
  approve: (approval: Omit<PendingApproval, 'id' | 'askedAt' | 'expiresAt'>) => Promise<Decision>;
  /** Lấy một lượt Claude trong hạn mức ngày. */
  takeClaude: () => Promise<boolean>;
}

/** Model Gemini nào báo hết hạn mức thì nghỉ 10 phút cho mọi việc (theo tên model), không gọi lại vô ích. */
export type GeminiPause = Map<string, number>;
export const GEMINI_PAUSE_MS = 10 * 60_000;

export interface LoopOptions {
  text: string;
  system: string;
  tools: AgentTool[];
  hasPrivateServer: boolean;
  /** Gemini chính rồi Gemini dự phòng; có thể rỗng khi chưa có khóa. */
  gemini: ModelClient[];
  claude?: ModelClient;
  claudeLimit: number;
  pause: GeminiPause;
  limits: LoopLimits;
  signal: AbortSignal;
  io: LoopIo;
  now?: () => number;
  startedAt?: number;
}

export type LoopEnd =
  | { state: 'done'; result: string }
  | { state: 'failed'; error: string }
  | { state: 'cancelled' };

const DENIED_TO_AI = 'Owner từ chối bước này. Không tìm cách khác để làm cùng việc đó; hãy dừng và báo lại cho Owner.';

export class Stop extends Error {
  constructor(readonly end: LoopEnd) {
    super('stop');
  }
}

/** Dừng chờ ngay cả khi model hoặc công cụ không tự dừng theo tín hiệu. */
function untilAborted<T>(promise: Promise<T>, signal: AbortSignal): Promise<T> {
  if (signal.aborted) return Promise.reject(new Error('aborted'));
  return new Promise<T>((resolve, reject) => {
    const onAbort = () => reject(new Error('aborted'));
    signal.addEventListener('abort', onAbort, { once: true });
    promise.then(
      (v) => {
        signal.removeEventListener('abort', onAbort);
        resolve(v);
      },
      (e: unknown) => {
        signal.removeEventListener('abort', onAbort);
        reject(e);
      },
    );
  });
}

function timeUp(maxMs: number): Stop {
  return new Stop({ state: 'failed', error: `Hết ${Math.round(maxMs / 60_000)} phút làm việc cho một việc nên Z Desk đã dừng.` });
}

/** Mở MCP, hỏi model và chạy công cụ đều dùng phần thời gian còn lại của cùng một việc. */
export async function withWorkLimit<T>(signal: AbortSignal, maxMs: number, elapsed: number, run: (signal: AbortSignal) => Promise<T>): Promise<T> {
  if (signal.aborted) throw new Stop({ state: 'cancelled' });
  if (elapsed >= maxMs) throw timeUp(maxMs);
  const limit = new AbortController();
  const timer = setTimeout(() => limit.abort(), maxMs - elapsed);
  const combined = AbortSignal.any([signal, limit.signal]);
  try {
    return await untilAborted(run(combined), combined);
  } catch (error) {
    if (signal.aborted) throw new Stop({ state: 'cancelled' });
    if (limit.signal.aborted) throw timeUp(maxMs);
    throw error;
  } finally {
    clearTimeout(timer);
  }
}

function short(text: string, max = 300): string {
  const one = text.replace(/\s+/g, ' ').trim();
  return one.length > max ? `${one.slice(0, max)}…` : one;
}

function argsDetail(args: Record<string, unknown>): string {
  const json = JSON.stringify(args);
  if (!json || json === '{}') return 'Không có tham số.';
  return json.length > 600 ? `${json.slice(0, 600)}… (đã rút gọn)` : json;
}

/**
 * Vòng làm việc của một việc: hỏi model, chạy công cụ, lặp đến khi model trả lời xong.
 * - Gemini trước, Claude dự phòng. Đã sang Claude thì ở lại Claude đến hết việc.
 * - Có server riêng tư thì chỉ gửi Claude từ bước đầu, kể cả khi server mở lỗi.
 * - Công cụ ghi và lệnh nguồn luôn chờ Owner duyệt, dù nội dung nào yêu cầu.
 */
export async function runLoop(options: LoopOptions): Promise<LoopEnd> {
  const now = options.now ?? Date.now;
  const started = options.startedAt ?? now();
  let waited = 0;
  let onClaude = false;
  let isPrivate = options.hasPrivateServer || options.tools.some((tool) => tool.private);
  const turns: Turn[] = [{ role: 'user', text: options.text }];
  const byName = new Map(options.tools.map((t) => [t.spec.name, t]));
  const specs = options.tools.map((t) => t.spec);
  const activeMs = () => now() - started - waited;
  const { maxMs } = options.limits;

  async function ask(): Promise<{ reply: ModelReply; client: ModelClient }> {
    const candidates: ModelClient[] = [];
    const resting = (c: ModelClient) => c.vendor === 'gemini' && (options.pause.get(c.model) ?? 0) > now();
    if (!onClaude && !isPrivate) candidates.push(...options.gemini.filter((c) => !resting(c)));
    if (options.claude) candidates.push(options.claude);
    if (candidates.length === 0) {
      if (isPrivate) {
        const error = options.claudeLimit === 0
          ? 'MCP riêng tư cần khóa Claude và hạn mức Claude lớn hơn 0. Hãy kiểm tra trang Việc trong Z Desk.'
          : 'MCP riêng tư chỉ được gửi cho Claude. Hãy nhập khóa Claude ở trang Việc trong Z Desk.';
        throw new Stop({ state: 'failed', error });
      }
      if (options.gemini.length > 0) throw new Stop({ state: 'failed', error: 'Gemini đang tạm nghỉ vì hết hạn mức và chưa có khóa Claude để dự phòng. Thử lại sau 10 phút.' });
      throw new Stop({ state: 'failed', error: 'Chưa có khóa Gemini hay Claude. Nhập khóa ở trang Việc trong cửa sổ Z Desk.' });
    }
    let lastError = '';
    for (const client of candidates) {
      if (options.signal.aborted) throw new Stop({ state: 'cancelled' });
      if (activeMs() >= maxMs) throw timeUp(maxMs);
      if (client.vendor === 'claude' && !(await options.io.takeClaude())) {
        lastError = `Đã dùng hết ${options.claudeLimit} lượt Claude hôm nay.`;
        continue;
      }
      try {
        const reply = await withWorkLimit(options.signal, maxMs, activeMs(), (signal) =>
          client.send({ system: options.system, turns, tools: specs, signal }));
        if (client.vendor === 'claude') onClaude = true;
        await options.io.usedModel(client.model);
        return { reply, client };
      } catch (error) {
        if (!(error instanceof ModelError)) throw error;
        if (error.kind === 'stop') throw new Stop({ state: 'failed', error: error.message });
        if (client.vendor === 'gemini' && error.code === 'RATE_LIMITED') options.pause.set(client.model, now() + GEMINI_PAUSE_MS);
        lastError = error.message;
        await options.io.step({ kind: 'note', text: `${error.message} Chuyển sang model dự phòng.`, tone: 'warn' });
      }
    }
    throw new Stop({ state: 'failed', error: `Không model nào trả lời được. ${lastError}`.trim() });
  }

  async function runTool(tool: AgentTool, args: Record<string, unknown>): Promise<{ output: string; isError: boolean }> {
    try {
      const result = await withWorkLimit(options.signal, maxMs, activeMs(), (signal) => tool.run(args, signal));
      if (result.ownerNote) await options.io.ownerNote(result.ownerNote);
      return { output: truncate(result.output), isError: result.isError };
    } catch (error) {
      if (error instanceof Stop) throw error;
      return { output: `Công cụ lỗi: ${(error as Error).message}`, isError: true };
    }
  }

  try {
    if (isPrivate) await options.io.markPrivate();
    for (let step = 1; ; step++) {
      if (options.signal.aborted) return { state: 'cancelled' };
      if (step > options.limits.maxSteps) {
        return { state: 'failed', error: `Đã đủ ${options.limits.maxSteps} bước mà việc chưa xong nên Z Desk đã dừng.` };
      }
      const { reply, client } = await ask();
      turns.push({ role: 'assistant', text: reply.text, calls: reply.calls, vendor: client.vendor, model: client.model, raw: reply.raw });
      if (reply.calls.length === 0) {
        await options.io.step({ kind: 'model', text: short(reply.text || '(không có chữ)', 500), tone: 'ok' });
        return { state: 'done', result: reply.text || 'AI không trả lời bằng chữ.' };
      }
      if (reply.text) await options.io.step({ kind: 'model', text: short(reply.text) });
      const results: ToolOutput[] = [];
      for (const call of reply.calls) {
        if (options.signal.aborted) return { state: 'cancelled' };
        if (activeMs() >= maxMs) throw timeUp(maxMs);
        const tool = byName.get(call.name);
        if (!tool) {
          results.push({ callId: call.id, name: call.name, output: `Không có công cụ "${call.name}".`, isError: true });
          await options.io.step({ kind: 'tool', text: `AI gọi công cụ không có: ${short(call.name, 64)}`, tone: 'warn' });
          continue;
        }
        if (tool.private && !isPrivate) {
          isPrivate = true;
          await options.io.markPrivate();
        }
        if (tool.kind !== 'read') {
          await options.io.step({ kind: 'approval', text: `Chờ bạn duyệt: ${tool.title}` });
          if (options.signal.aborted) return { state: 'cancelled' };
          if (activeMs() >= maxMs) throw timeUp(maxMs);
          const askedAt = now();
          const decision = await options.io.approve({
            title: tool.title,
            detail: tool.kind === 'power' ? 'Máy sẽ chờ một phút rồi mới chạy, hủy được trong lúc chờ.' : argsDetail(call.args),
            kind: tool.kind,
          });
          waited += now() - askedAt;
          if (decision === 'cancelled') return { state: 'cancelled' };
          if (decision === 'expired') {
            await options.io.step({ kind: 'approval', text: `Không ai duyệt ${tool.title}.`, tone: 'error' });
            return { state: 'failed', error: `Không ai duyệt trong ${Math.round(options.limits.approvalMs / 60_000)} phút nên việc đã dừng.` };
          }
          if (decision === 'denied') {
            await options.io.step({ kind: 'approval', text: `Bạn từ chối: ${tool.title}`, tone: 'warn' });
            results.push({ callId: call.id, name: call.name, output: DENIED_TO_AI, isError: true });
            continue;
          }
          await options.io.step({ kind: 'approval', text: `Bạn đã duyệt: ${tool.title}`, tone: 'ok' });
        }
        const out = await runTool(tool, call.args);
        results.push({ callId: call.id, name: call.name, ...out });
        await options.io.step({ kind: 'tool', text: `${tool.title}: ${short(out.output, 200)}`, tone: out.isError ? 'error' : 'ok' });
      }
      turns.push({ role: 'tool', results });
    }
  } catch (error) {
    if (error instanceof Stop) return error.end;
    throw error;
  }
}
