import { httpError, isObject, ModelError, postJson, type FetchLike, type ModelClient, type ModelReply, type ModelRequest, type ToolCall, type Turn } from './types.js';

const URL = 'https://api.anthropic.com/v1/messages';
export const ANTHROPIC_VERSION = '2023-06-01';
const MAX_TOKENS = 4096;

/**
 * Gọi Claude Messages API. Lượt trả lời của Claude (kể cả khối suy nghĩ) được gửi lại nguyên vẹn;
 * lượt do Gemini sinh ra được chuyển thành khối text và tool_use.
 */
export class ClaudeClient implements ModelClient {
  readonly vendor = 'claude' as const;

  constructor(
    readonly model: string,
    private readonly apiKey: string,
    private readonly fetchFn: FetchLike = fetch as unknown as FetchLike,
  ) {}

  async send(request: ModelRequest): Promise<ModelReply> {
    const { status, data } = await postJson(
      this.fetchFn,
      URL,
      { 'x-api-key': this.apiKey, 'anthropic-version': ANTHROPIC_VERSION },
      this.buildBody(request),
      request.signal,
      `Claude (${this.model})`,
    );
    if (status !== 200) throw httpError(`Claude (${this.model})`, status, data);
    return this.parse(data);
  }

  buildBody(request: ModelRequest): Record<string, unknown> {
    const messages: { role: 'user' | 'assistant'; content: unknown }[] = [];
    for (const turn of request.turns) {
      if (turn.role === 'user') messages.push({ role: 'user', content: [{ type: 'text', text: turn.text }] });
      else if (turn.role === 'tool') {
        messages.push({
          role: 'user',
          content: turn.results.map((r) => ({ type: 'tool_result', tool_use_id: claudeId(r.callId), content: r.output || '(trống)', is_error: r.isError })),
        });
      } else messages.push({ role: 'assistant', content: this.assistantContent(turn) });
    }
    const body: Record<string, unknown> = { model: this.model, max_tokens: MAX_TOKENS, system: request.system, messages };
    if (request.tools.length > 0) {
      body.tools = request.tools.map((t) => ({ name: t.name, description: t.description, input_schema: t.schema }));
    }
    return body;
  }

  private assistantContent(turn: Extract<Turn, { role: 'assistant' }>): unknown {
    if (turn.vendor === 'claude' && Array.isArray(turn.raw)) return turn.raw;
    const blocks: Record<string, unknown>[] = [];
    if (turn.text) blocks.push({ type: 'text', text: turn.text });
    for (const call of turn.calls) blocks.push({ type: 'tool_use', id: claudeId(call.id), name: call.name, input: call.args });
    return blocks.length > 0 ? blocks : [{ type: 'text', text: '(không có nội dung)' }];
  }

  parse(data: unknown): ModelReply {
    if (!isObject(data) || !Array.isArray(data.content)) throw new ModelError('EMPTY', 'Claude không trả nội dung.', 'stop');
    if (data.stop_reason === 'refusal') throw new ModelError('REFUSED', 'Claude từ chối làm việc này.', 'stop');
    const texts: string[] = [];
    const calls: ToolCall[] = [];
    for (const block of data.content) {
      if (!isObject(block)) continue;
      if (block.type === 'text' && typeof block.text === 'string') texts.push(block.text);
      if (block.type === 'tool_use' && typeof block.id === 'string' && typeof block.name === 'string') {
        calls.push({ id: block.id, name: block.name, args: isObject(block.input) ? block.input : {} });
      }
    }
    const text = texts.join('').trim();
    if (!text && calls.length === 0) throw new ModelError('EMPTY', 'Claude không trả nội dung.', 'stop');
    return { text, calls, raw: data.content };
  }
}

/** Mã tool_use của Claude chỉ gồm chữ, số, "_" và "-". */
export function claudeId(id: string): string {
  const clean = id.replace(/[^A-Za-z0-9_-]/g, '_');
  return clean.length > 0 ? clean.slice(0, 64) : 'call';
}

/** Danh sách model Claude của tài khoản, để chọn thay vì gõ tên. */
export async function listClaudeModels(apiKey: string, fetchFn: FetchLike = fetch as unknown as FetchLike): Promise<string[]> {
  const { status, data } = await postJson(
    fetchFn,
    'https://api.anthropic.com/v1/models?limit=100',
    { 'x-api-key': apiKey, 'anthropic-version': ANTHROPIC_VERSION },
    undefined,
    undefined,
    'Claude',
    'GET',
  );
  if (status !== 200) throw httpError('Claude', status, data);
  const list = isObject(data) && Array.isArray(data.data) ? data.data : [];
  return list.flatMap((m) => (isObject(m) && typeof m.id === 'string' ? [m.id] : [])).sort();
}
