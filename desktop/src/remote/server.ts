import http from 'node:http';
import type { AddressInfo } from 'node:net';
import type { RemoteAgent } from './agent.js';
import { RemoteError } from './errors.js';
import { MAX_BODY_BYTES } from './protocol.js';
import { CHUNK } from './transfers.js';

/**
 * Máy chủ HTTP nhỏ của Z Desk. Chỉ nghe trên địa chỉ Tailscale (hoặc địa chỉ Owner ghi),
 * không bao giờ tự nghe trên mọi card mạng.
 *   GET  /v1/ping     kiểm tra máy có đang nghe không
 *   POST /v1/pair     ghép cặp điện thoại bằng mã QR
 *   POST /v1/command  lệnh có chữ ký
 *   POST /v1/file     đọc hoặc ghi một khối tệp sau khi kiểm tra lệnh trong header
 */
export async function startServer(agent: RemoteAgent, host: string, port: number): Promise<{ server: http.Server; url: string }> {
  const server = http.createServer((req, res) => {
    void handle(agent, req, res);
  });
  server.on('checkContinue', (req, res) => {
    if (req.url !== '/v1/file') res.writeContinue();
    void handle(agent, req, res);
  });
  server.headersTimeout = 10_000;
  server.requestTimeout = 120_000;
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, host, () => {
      server.off('error', reject);
      resolve();
    });
  });
  const address = server.address() as AddressInfo;
  const shown = address.family === 'IPv6' ? `[${address.address}]` : address.address;
  return { server, url: `http://${shown}:${address.port}` };
}

async function handle(agent: RemoteAgent, req: http.IncomingMessage, res: http.ServerResponse): Promise<void> {
  try {
    if (req.method === 'GET' && req.url === '/v1/ping') return send(res, 200, { ok: true, v: 1, app: 'zdesk' });
    if (req.method === 'POST' && req.url === '/v1/file') {
      const header = req.headers['x-zdesk-command'];
      const length = Number(req.headers['content-length']);
      if (typeof header !== 'string' || !Number.isSafeInteger(length) || length < 0 || length > CHUNK) {
        res.setHeader('connection', 'close');
        return send(res, 400, {});
      }
      let envelope: unknown;
      try {
        envelope = JSON.parse(Buffer.from(header, 'base64url').toString('utf8'));
      } catch {
        res.setHeader('connection', 'close');
        return send(res, 400, {});
      }
      const reply = await agent.command(envelope, async () => {
        if (req.headers.expect?.toLowerCase() === '100-continue') res.writeContinue();
        const parts: Buffer[] = [];
        let received = 0;
        for await (const block of req) {
          received += block.length;
          if (received > length) throw new RemoteError('BAD_REQUEST', 'Khối tệp quá lớn.', 413);
          parts.push(block);
        }
        if (received !== length) throw new RemoteError('BAD_REQUEST', 'Thiếu dữ liệu tệp.');
        return Buffer.concat(parts);
      });
      if (!req.complete) res.setHeader('connection', 'close');
      if (!reply.chunk) return send(res, reply.status, reply.body);
      res.writeHead(200, {
        'content-type': 'application/octet-stream',
        'cache-control': 'no-store',
        'content-length': reply.chunk.length,
        'x-zdesk-result': Buffer.from(JSON.stringify(reply.body)).toString('base64url'),
      });
      res.end(reply.chunk);
      return;
    }
    if (req.method !== 'POST' || (req.url !== '/v1/pair' && req.url !== '/v1/command')) {
      return send(res, 404, { ok: false, error: { code: 'NOT_FOUND', message: 'Không có đường dẫn này.' } });
    }
    const text = await readBody(req);
    if (text === undefined) return send(res, 413, { ok: false, error: { code: 'BAD_REQUEST', message: 'Gói lệnh quá lớn.' } });
    let body: unknown;
    try {
      body = JSON.parse(text);
    } catch {
      return send(res, 400, { ok: false, error: { code: 'BAD_REQUEST', message: 'Nội dung không phải JSON.' } });
    }
    const reply = req.url === '/v1/pair' ? await agent.pair(body) : await agent.command(body);
    send(res, reply.status, reply.body);
  } catch {
    if (!res.headersSent) send(res, 500, { ok: false, error: { code: 'COMMAND_FAILED', message: 'Z Desk gặp lỗi không mong đợi.' } });
  }
}

function readBody(req: http.IncomingMessage): Promise<string | undefined> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    let tooBig = false;
    req.on('data', (chunk: Buffer) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) tooBig = true;
      else chunks.push(chunk);
    });
    req.on('end', () => resolve(tooBig ? undefined : Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function send(res: http.ServerResponse, status: number, body: unknown): void {
  const text = JSON.stringify(body);
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' });
  res.end(text);
}
