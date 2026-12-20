import { randomBytes, timingSafeEqual } from 'node:crypto';
import { readFile, rm, writeFile } from 'node:fs/promises';
import http from 'node:http';
import type { AddressInfo } from 'node:net';
import path from 'node:path';

/**
 * Cổng điều khiển cục bộ của "zdesk serve": chỉ nghe trên 127.0.0.1, cổng ngẫu nhiên, có mã bí mật
 * ghi trong tệp zdesk.serve.json cạnh tệp trạng thái. Giao diện dùng nó để tắt việc nhận lệnh đang
 * chạy nền một cách êm, không phải diệt tiến trình theo số PID (có thể trùng với chương trình khác).
 */
export interface ControlFile {
  pid: number;
  port: number;
  token: string;
  startedAt: string;
}

export function controlFilePath(stateFile: string): string {
  return path.join(path.dirname(stateFile), 'zdesk.serve.json');
}

/** Việc khác mà cổng điều khiển nhận, ví dụ hàng việc AI: POST /jobs/<tên>. */
export type ControlRoutes = Record<string, (body: Record<string, unknown>) => Promise<unknown>>;

const MAX_CONTROL_BODY = 64 * 1024;

export async function startControl(stateFile: string, onStop: () => void, routes: ControlRoutes = {}): Promise<{ close: () => Promise<void> }> {
  const token = randomBytes(24).toString('base64url');
  const expected = Buffer.from(token);
  const server = http.createServer((req, res) => {
    const given = Buffer.from(String(req.headers['x-zdesk-control'] ?? ''));
    const authorized = req.method === 'POST' && given.length === expected.length && timingSafeEqual(given, expected);
    const send = (status: number, body: unknown) => {
      res.writeHead(status, { 'content-type': 'application/json; charset=utf-8' });
      res.end(JSON.stringify(body));
    };
    if (!authorized) return send(403, { ok: false });
    if (req.url === '/stop') {
      send(200, { ok: true });
      onStop();
      return;
    }
    const name = req.url?.startsWith('/jobs/') ? req.url.slice('/jobs/'.length) : undefined;
    const route = name && Object.hasOwn(routes, name) ? routes[name] : undefined;
    if (!route) return send(404, { ok: false, missing: true });
    const chunks: Buffer[] = [];
    let size = 0;
    req.on('data', (chunk: Buffer) => {
      size += chunk.length;
      if (size > MAX_CONTROL_BODY) req.destroy();
      else chunks.push(chunk);
    });
    req.on('end', () => {
      let body: Record<string, unknown> = {};
      try {
        const parsed: unknown = chunks.length ? JSON.parse(Buffer.concat(chunks).toString('utf8')) : {};
        if (typeof parsed === 'object' && parsed !== null && !Array.isArray(parsed)) body = parsed as Record<string, unknown>;
      } catch {
        return send(400, { ok: false, error: 'Nội dung không phải JSON.' });
      }
      route(body).then(
        (data) => send(200, { ok: true, data }),
        (error: unknown) => {
          const status = typeof (error as { status?: unknown }).status === 'number' ? (error as { status: number }).status : 500;
          send(status, { ok: false, error: error instanceof Error ? error.message : String(error) });
        },
      );
    });
  });
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', () => resolve());
  });
  const file = controlFilePath(stateFile);
  const content: ControlFile = { pid: process.pid, port: (server.address() as AddressInfo).port, token, startedAt: new Date().toISOString() };
  await writeFile(file, `${JSON.stringify(content, null, 2)}\n`, { mode: 0o600 });
  return {
    close: async () => {
      await new Promise<void>((resolve) => server.close(() => resolve()));
      server.closeAllConnections();
      // Chỉ xóa tệp nếu vẫn là của lần chạy này.
      const current = await readControl(stateFile);
      if (current?.token === token) await rm(file, { force: true });
    },
  };
}

export async function readControl(stateFile: string): Promise<ControlFile | undefined> {
  try {
    const value = JSON.parse(await readFile(controlFilePath(stateFile), 'utf8')) as ControlFile;
    return typeof value.port === 'number' && typeof value.token === 'string' ? value : undefined;
  } catch {
    return undefined;
  }
}

/** Nhờ "zdesk serve" đang chạy nền tự dừng. Trả về false nếu không có hoặc nó không trả lời. */
export async function requestStop(stateFile: string): Promise<boolean> {
  const control = await readControl(stateFile);
  if (!control) return false;
  try {
    const res = await fetch(`http://127.0.0.1:${control.port}/stop`, {
      method: 'POST',
      headers: { 'x-zdesk-control': control.token },
      signal: AbortSignal.timeout(2000),
    });
    return res.ok;
  } catch {
    return false;
  }
}

export class ControlUnavailable extends Error {}
export class JobControlError extends Error {}

/**
 * Gọi hàng việc của "zdesk serve" đang chạy nền. Ném ControlUnavailable nếu chưa bật nhận lệnh,
 * hoặc JobControlError với lời báo của Z Desk nếu việc bị từ chối.
 */
export async function callJobs(stateFile: string, name: string, body: Record<string, unknown> = {}): Promise<unknown> {
  const control = await readControl(stateFile);
  if (!control) throw new ControlUnavailable('Chưa bật nhận lệnh.');
  let res: Response;
  try {
    res = await fetch(`http://127.0.0.1:${control.port}/jobs/${encodeURIComponent(name)}`, {
      method: 'POST',
      headers: { 'x-zdesk-control': control.token, 'content-type': 'application/json' },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(10_000),
    });
  } catch {
    throw new ControlUnavailable('Việc nhận lệnh chạy nền không trả lời.');
  }
  const data = (await res.json().catch(() => ({ ok: false, error: 'Z Desk trả lời sai dạng.' }))) as { ok: boolean; data?: unknown; error?: string; missing?: boolean };
  // 403 không kèm lời báo: bản chạy nền cũ chỉ biết /stop. missing: chưa bật hàng việc.
  if ((res.status === 403 && !data.error) || data.missing) {
    throw new ControlUnavailable('Việc nhận lệnh đang chạy nền chưa có hàng việc. Tắt rồi bật lại nhận lệnh ở trang Điều khiển từ xa.');
  }
  if (!data.ok) throw new JobControlError(data.error ?? 'Z Desk từ chối.');
  return data.data;
}
