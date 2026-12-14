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

export async function startControl(stateFile: string, onStop: () => void): Promise<{ close: () => Promise<void> }> {
  const token = randomBytes(24).toString('base64url');
  const expected = Buffer.from(token);
  const server = http.createServer((req, res) => {
    const given = Buffer.from(String(req.headers['x-zdesk-control'] ?? ''));
    const ok = req.method === 'POST' && req.url === '/stop' && given.length === expected.length && timingSafeEqual(given, expected);
    res.writeHead(ok ? 200 : 403, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ ok }));
    if (ok) onStop();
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
