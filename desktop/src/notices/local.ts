import { timingSafeEqual } from 'node:crypto';
import http from 'node:http';
import type { AddressInfo } from 'node:net';
import type { RemoteConfig } from '../config.js';
import { StateStore } from '../remote/state.js';
import { NoticeError, type NoticeInput, type NoticeStore } from './store.js';

/**
 * Cổng nhận thông báo cho chương trình CHẠY TRÊN CHÍNH MÁY NÀY (Z Stock, script, Task Scheduler).
 * Chỉ nghe 127.0.0.1 và cần mã cục bộ trong tệp trạng thái, nên máy khác trong Tailscale không đẩy tin được.
 */
export const LOCAL_HOST = '127.0.0.1';
const MAX_BODY = 4096;

export function noticePortOf(remote: Pick<RemoteConfig, 'port' | 'noticePort'>): number {
  return remote.noticePort ?? remote.port + 1;
}

export async function startNoticeServer(options: {
  store: NoticeStore;
  state: StateStore;
  port: number;
  host?: string;
  log?: (line: string) => void;
  /** Chuỗi bí mật cụ thể cần che thêm trong nội dung tin. */
  knownSecrets?: () => Promise<string[]>;
}): Promise<{ server: http.Server; url: string; close: () => Promise<void> }> {
  const server = http.createServer((req, res) => {
    void handle(req, res).catch(() => {
      if (!res.headersSent) send(res, 500, { ok: false, error: 'Z Desk gặp lỗi không mong đợi.' });
    });
  });
  server.headersTimeout = 5_000;
  server.requestTimeout = 10_000;
  const handle = async (req: http.IncomingMessage, res: http.ServerResponse): Promise<void> => {
    if (!isLoopback(req.socket.remoteAddress)) return send(res, 403, { ok: false, error: 'Chỉ nhận từ chính máy này.' });
    if (req.method !== 'POST' || req.url !== '/v1/notify') return send(res, 404, { ok: false, error: 'Không có đường dẫn này.' });
    const header = req.headers['x-zdesk-local'];
    const code = await options.state.localCode();
    if (typeof header !== 'string' || !same(header, code)) return send(res, 401, { ok: false, error: 'Mã cục bộ sai.' });
    const text = await readBody(req);
    if (text === undefined) return send(res, 413, { ok: false, error: 'Tin quá lớn.' });
    let body: Record<string, unknown>;
    try {
      body = JSON.parse(text);
      if (typeof body !== 'object' || body === null || Array.isArray(body)) throw new Error();
    } catch {
      return send(res, 400, { ok: false, error: 'Nội dung không phải JSON.' });
    }
    try {
      const result = await options.store.add(body as unknown as NoticeInput, (await options.knownSecrets?.()) ?? []);
      options.log?.(`tin từ "${String(body.nguon)}": ${result.status}`);
      send(res, 200, { ok: true, status: result.status });
    } catch (error) {
      if (error instanceof NoticeError) return send(res, 400, { ok: false, error: error.message });
      throw error;
    }
  };
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    server.listen(options.port, options.host ?? LOCAL_HOST, () => {
      server.off('error', reject);
      resolve();
    });
  });
  const address = server.address() as AddressInfo;
  return {
    server,
    url: `http://${address.address}:${address.port}`,
    close: async () => {
      await new Promise<void>((resolve) => server.close(() => resolve()));
      server.closeAllConnections();
    },
  };
}

/** Phía zdesk notify: đọc mã cục bộ rồi đẩy tin vào Z Desk đang chạy trên máy này. */
export async function sendNotice(
  remote: RemoteConfig,
  input: { nguon: string; muc: 'thuong' | 'gap'; tieuDe: string; noiDung: string },
  fetchFn: typeof fetch = fetch,
): Promise<'moi' | 'gop' | 'gioi-han'> {
  const code = await new StateStore(remote.stateFile).localCode();
  let res: Response;
  try {
    res = await fetchFn(`http://${LOCAL_HOST}:${noticePortOf(remote)}/v1/notify`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-zdesk-local': code },
      body: JSON.stringify(input),
      signal: AbortSignal.timeout(5_000),
    });
  } catch {
    throw new NoticeError('Z Desk chưa chạy trên máy này. Chạy zdesk serve rồi gửi lại.');
  }
  const body = (await res.json().catch(() => ({}))) as { ok?: boolean; status?: 'moi' | 'gop' | 'gioi-han'; error?: string };
  if (!res.ok || !body.ok || !body.status) throw new NoticeError(body.error ?? `Z Desk từ chối tin (mã ${res.status}).`);
  return body.status;
}

function isLoopback(address: string | undefined): boolean {
  return address === '127.0.0.1' || address === '::1' || address === '::ffff:127.0.0.1';
}

function same(a: string, b: string): boolean {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
}

function readBody(req: http.IncomingMessage): Promise<string | undefined> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    let tooBig = false;
    req.on('data', (chunk: Buffer) => {
      size += chunk.length;
      if (size > MAX_BODY) tooBig = true;
      else chunks.push(chunk);
    });
    req.on('end', () => resolve(tooBig ? undefined : Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function send(res: http.ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' });
  res.end(JSON.stringify(body));
}
