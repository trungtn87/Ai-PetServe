import { httpError, isObject, ModelError, postJson, type FetchLike, type ModelClient, type ModelReply, type ModelRequest, type ToolCall, type Turn } from './types.js';

const BASE = 'https://generativelanguage.googleapis.com/v1beta';

/**
 * Chữ ký thay thế cho lượt gọi công cụ không do chính model này sinh ra (ví dụ khi chuyển từ
 * Gemini Flash sang Flash-Lite giữa việc). Theo tài liệu Gemini 3, lượt gọi cũ thiếu chữ ký suy
 * nghĩ có thể bị từ chối; giá trị này báo máy chủ bỏ qua bước kiểm tra đó.
 */
export const SKIP_SIGNATURE = 'skip_thought_signature_validator';

/** Gọi Gemini generateContent với khai báo công cụ, lịch sử chuyển từ dạng trung lập. */
export class GeminiClient implements ModelClient {
  readonly vendor = 'gemini' as const;
  private callSeq = 0;

  constructor(
    readonly model: string,
    private readonly apiKey: string,
    private readonly fetchFn: FetchLike = fetch as unknown as FetchLike,
  ) {}

  async send(request: ModelRequest): Promise<ModelReply> {
    const body = this.buildBody(request);
    const { status, data } = await postJson(
      this.fetchFn,
      `${BASE}/models/${encodeURIComponent(this.model)}:generateContent`,
      { 'x-goog-api-key': this.apiKey },
      body,
      request.signal,
      `Gemini (${this.model})`,
    );
    if (status !== 200) throw httpError(`Gemini (${this.model})`, status, data);
    return this.parse(data);
  }

  buildBody(request: ModelRequest): Record<string, unknown> {
    const contents = request.turns.map((turn) => this.toContent(turn));
    const body: Record<string, unknown> = {
      systemInstruction: { parts: [{ text: request.system }] },
      contents,
    };
    if (request.tools.length > 0) {
      body.tools = [{
        functionDeclarations: request.tools.map((t) => ({ name: t.name, description: t.description, parametersJsonSchema: t.schema })),
      }];
    }
    return body;
  }

  private toContent(turn: Turn): Record<string, unknown> {
    if (turn.role === 'user') return { role: 'user', parts: [{ text: turn.text }] };
    if (turn.role === 'tool') {
      return {
        role: 'user',
        parts: turn.results.map((r) => ({
          functionResponse: { ...(fromGemini(r.callId) ? { id: r.callId } : {}), name: r.name, response: r.isError ? { error: r.output } : { output: r.output } },
        })),
      };
    }
    // Lượt do chính model này sinh ra: gửi lại nguyên vẹn để giữ chữ ký suy nghĩ.
    if (turn.vendor === 'gemini' && turn.model === this.model && Array.isArray(turn.raw)) {
      return { role: 'model', parts: turn.raw };
    }
    const parts: Record<string, unknown>[] = [];
    if (turn.text) parts.push({ text: turn.text });
    for (const call of turn.calls) {
      parts.push({ functionCall: { ...(fromGemini(call.id) ? { id: call.id } : {}), name: call.name, args: call.args }, thoughtSignature: SKIP_SIGNATURE });
    }
    return { role: 'model', parts };
  }

  parse(data: unknown): ModelReply {
    const candidates = isObject(data) && Array.isArray(data.candidates) ? data.candidates : [];
    const first = candidates[0];
    if (!isObject(first) || !isObject(first.content)) {
      const block = isObject(data) && isObject(data.promptFeedback) ? data.promptFeedback.blockReason : undefined;
      if (block) throw new ModelError('BLOCKED', `Gemini chặn yêu cầu (${String(block)}).`, 'fallback');
      const reason = isObject(first) ? first.finishReason : undefined;
      throw new ModelError('EMPTY', `Gemini không trả nội dung${reason ? ` (${String(reason)})` : ''}.`, 'fallback');
    }
    const parts = Array.isArray(first.content.parts) ? first.content.parts : [];
    const texts: string[] = [];
    const calls: ToolCall[] = [];
    for (const part of parts) {
      if (!isObject(part)) continue;
      if (typeof part.text === 'string' && part.thought !== true) texts.push(part.text);
      if (isObject(part.functionCall) && typeof part.functionCall.name === 'string') {
        const args = isObject(part.functionCall.args) ? part.functionCall.args : {};
        const id = typeof part.functionCall.id === 'string' ? part.functionCall.id : `zd_g${++this.callSeq}_${Date.now().toString(36)}`;
        calls.push({ id, name: part.functionCall.name, args });
      }
    }
    if (texts.length === 0 && calls.length === 0) {
      throw new ModelError('EMPTY', `Gemini không trả nội dung (${String(first.finishReason ?? 'không rõ')}).`, 'fallback');
    }
    return { text: texts.join('').trim(), calls, raw: parts };
  }
}

/** Mã lượt gọi do Gemini đặt (mã Z Desk tự đặt bắt đầu bằng "zd_"). */
function fromGemini(id: string): boolean {
  return !id.startsWith('zd_');
}

/** Danh sách model Gemini dùng được với generateContent, để chọn thay vì gõ tên. */
export async function listGeminiModels(apiKey: string, fetchFn: FetchLike = fetch as unknown as FetchLike): Promise<string[]> {
  const names: string[] = [];
  let pageToken = '';
  for (let page = 0; page < 5; page++) {
    const url = `${BASE}/models?pageSize=100${pageToken ? `&pageToken=${encodeURIComponent(pageToken)}` : ''}`;
    const { status, data } = await postJson(fetchFn, url, { 'x-goog-api-key': apiKey }, undefined, undefined, 'Gemini', 'GET');
    if (status !== 200) throw httpError('Gemini', status, data);
    const models = isObject(data) && Array.isArray(data.models) ? data.models : [];
    for (const m of models) {
      if (!isObject(m) || typeof m.name !== 'string') continue;
      const methods = Array.isArray(m.supportedGenerationMethods) ? m.supportedGenerationMethods : [];
      const id = m.name.replace(/^models\//, '');
      if (methods.includes('generateContent') && id.startsWith('gemini-')) names.push(id);
    }
    pageToken = isObject(data) && typeof data.nextPageToken === 'string' ? data.nextPageToken : '';
    if (!pageToken) break;
  }
  return names.sort();
}
