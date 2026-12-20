import { redact } from '../agent/driveMemory.js';
import { randomBytes, timingSafeEqual } from 'node:crypto';
import { Transfers } from '../remote/transfers.js';
import { StateStore } from '../remote/state.js';
import http from 'node:http';
import type { AddressInfo } from 'node:net';
import { SecretError } from '../agent/secrets.js';
import { ModelError } from '../agent/types.js';
import { ControlUnavailable, JobControlError } from '../remote/control.js';
import { FolderPickError } from '../remote/ultraviewerPath.js';
import { AutostartError } from '../autostart.js';
import { ConfigError, loadConfig } from '../config.js';
import { UsageError, type Feature, type Io, type UiAction } from '../features/types.js';
import { ZDeskError } from '../mcpHost.js';
import { RemoteSetupError } from '../remote/commands.js';
import { renderAppJs, renderCss, renderFavicon, renderHtml } from './page.js';

export const DEFAULT_UI_PORT = 47230;
const MAX_BODY = 64 * 1024;
const LAUNCH_TTL_MS = 30_000;
const COOKIE = 'zdesk_ui';

export interface UiServerOptions {
  features: readonly Feature[];
  io: Io;
  configPath: string;
  /** Các việc chung của cửa sổ (thông tin, cấu hình, thoát). */
  appActions: Record<string, UiAction>;
  port?: number;
}

export interface UiServer {
  url: string;
  /** Mở trang lần đầu: có mã một lần, trang đổi sang cookie rồi bỏ mã khỏi địa chỉ. */
  launchUrl: string;
  token: string;
  /** Lần cuối trang báo còn mở (ms). */
  lastSeen: () => number;
  close: () => Promise<void>;
}

/**
 * Máy chủ của giao diện. Chỉ nghe trên 127.0.0.1. Trang khác (kể cả trang web lạ đang mở trong
 * trình duyệt) không gọi được, vì mọi lời gọi cần cookie SameSite=Strict, tiêu đề x-zdesk và
 * đúng tên máy 127.0.0.1 hoặc localhost (chống DNS rebinding).
 */
export async function startUiServer(options: UiServerOptions): Promise<UiServer> {
  const token = randomBytes(24).toString('base64url');
  const launches = new Map<string, number>();
  function issueLaunch(): string {
    const now = Date.now();
    for (const [key, expiry] of launches) if (expiry <= now) launches.delete(key);
    const nonce = randomBytes(24).toString('base64url');
    launches.set(nonce, now + LAUNCH_TTL_MS);
    return nonce;
  }

  const context = {
    io: options.io,
    configPath: options.configPath,
    config: () => loadConfig(options.configPath),
  };
  const routes = new Map<string, UiAction>();
  for (const [name, action] of Object.entries(options.appActions)) routes.set(`app/${name}`, action);
  for (const feature of options.features) {
    if (!feature.ui) continue;
    for (const [name, action] of Object.entries(feature.ui.actions(context))) routes.set(`${feature.id}/${name}`, action);
  }
  routes.set('app/launch', async () => ({ nonce: issueLaunch() }));
  const html = renderHtml();
  const js = renderAppJs(options.features);
  const css = renderCss();
  const favicon = renderFavicon();
  let lastSeen = Date.now();
  let port = 0;

  const server = http.createServer((req, res) => {
    void handle(req, res);
  });

  async function handle(req: http.IncomingMessage, res: http.ServerResponse): Promise<void> {
    const host = req.headers.host ?? '';
    if (host !== `127.0.0.1:${port}` && host !== `localhost:${port}`) return text(res, 403, 'Sai địa chỉ.');
    const url = new URL(req.url ?? '/', `http://127.0.0.1:${port}`);
    try {
      if (req.method === 'GET') {
        if (url.pathname === '/app.js') return asset(res, 'text/javascript', js);
        if (url.pathname === '/app.css') return asset(res, 'text/css', css);
        if (url.pathname === '/favicon.svg') return asset(res, 'image/svg+xml', favicon);
        if (url.pathname === '/') {
          const given = url.searchParams.get('t');
          if (given !== null) {
            const expiry = launches.get(given);
            launches.delete(given);
            if (expiry === undefined || expiry <= Date.now()) {
              return text(res, 403, 'Mã mở giao diện không đúng hoặc đã hết hạn. Mở lại Z Desk.');
            }
            res.writeHead(303, {
              location: '/',
              'set-cookie': `${COOKIE}=${token}; HttpOnly; SameSite=Strict; Path=/`,
              'cache-control': 'no-store',
            });
            return void res.end();
          }
          if (!hasCookie(req, token)) return text(res, 403, 'Mở Z Desk bằng cách bấm đúp Z Desk.exe.');
          lastSeen = Date.now();
          return asset(res, 'text/html', html);
        }
        return text(res, 404, 'Không có trang này.');
      }
      if (req.method === 'POST' && url.pathname.startsWith('/api/')) {
        const origin = req.headers.origin;
        if (!hasCookie(req, token) || req.headers['x-zdesk'] !== '1' || (origin !== undefined && origin !== `http://${host}`)) {
          return json(res, 403, { ok: false, error: 'Không được phép.' });
        }
        if (url.pathname === '/api/remote/offer') {
          const remote = (await context.config()).remote;
          const device = url.searchParams.get('device');
          if (!remote || !device || !(await new StateStore(remote.stateFile).load()).devices.some(d=>d.id===device))
            return json(res,400,{ok:false,error:'Hãy chọn điện thoại đã ghép cặp.'});
          await new Transfers(remote.stateFile+'.files').offerStream(device,url.searchParams.get('name') ?? '',req);
          return json(res,200,{ok:true});
        }
        const action = routes.get(url.pathname.slice('/api/'.length));
        if (!action) return json(res, 404, { ok: false, error: 'Không có việc này.' });
        const body = await readJson(req);
        lastSeen = Date.now();
        try {
          return json(res, 200, { ok: true, data: (await action(body)) ?? null });
        } catch (error) {
          return json(res, 200, { ok: false, error: describe(error, options.io, token) });
        }
      }
      return text(res, 405, 'Không hỗ trợ.');
    } catch {
      if (!res.headersSent) json(res, 400, { ok: false, error: 'Yêu cầu không hợp lệ.' });
    }
  }

  const wanted = options.port ?? DEFAULT_UI_PORT;
  await listen(server, wanted).catch(async (error: NodeJS.ErrnoException) => {
    // Cổng quen đang bận (ví dụ một chương trình khác): dùng cổng bất kỳ còn trống.
    if (error.code === 'EADDRINUSE' && wanted !== 0) return listen(server, 0);
    throw error;
  });
  port = (server.address() as AddressInfo).port;
  const base = `http://127.0.0.1:${port}`;
  return {
    url: base,
    launchUrl: `${base}/?t=${issueLaunch()}`,
    token,
    lastSeen: () => lastSeen,
    close: async () => {
      const closed = new Promise<void>((resolve) => server.close(() => resolve()));
      server.closeAllConnections();
      await closed;
    },
  };
}

function listen(server: http.Server, port: number): Promise<void> {
  return new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, '127.0.0.1', () => {
      server.off('error', reject);
      resolve();
    });
  });
}

function same(a: string, b: string): boolean {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
}

function hasCookie(req: http.IncomingMessage, token: string): boolean {
  for (const part of (req.headers.cookie ?? '').split(';')) {
    const [name, ...rest] = part.trim().split('=');
    if (name === COOKIE && same(rest.join('='), token)) return true;
  }
  return false;
}

function describe(error: unknown, io: Io, token: string): string {
  if (error instanceof ConfigError || error instanceof UsageError || error instanceof RemoteSetupError || error instanceof AutostartError) {
    return error.message;
  }
  if (error instanceof ZDeskError || error instanceof SecretError || error instanceof ModelError ||
      error instanceof FolderPickError || error instanceof ControlUnavailable || error instanceof JobControlError) {
    return error.message;
  }
  io.err(redact(`Lỗi trong giao diện: ${(error as Error).stack ?? String(error)}`, [token]));
  return 'Z Desk gặp lỗi không mong đợi. Xem zdesk.log để biết thêm.';
}

function readJson(req: http.IncomingMessage): Promise<Record<string, unknown>> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    req.on('data', (chunk: Buffer) => {
      size += chunk.length;
      if (size > MAX_BODY) {
        reject(new Error('quá lớn'));
        req.destroy();
      } else chunks.push(chunk);
    });
    req.on('end', () => {
      const raw = Buffer.concat(chunks).toString('utf8').trim();
      if (raw === '') return resolve({});
      try {
        const value: unknown = JSON.parse(raw);
        resolve(typeof value === 'object' && value !== null && !Array.isArray(value) ? (value as Record<string, unknown>) : {});
      } catch (error) {
        reject(error as Error);
      }
    });
    req.on('error', reject);
  });
}

const SECURITY_HEADERS = {
  'content-security-policy': "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  'x-content-type-options': 'nosniff',
  'referrer-policy': 'no-referrer',
  'cache-control': 'no-store',
};

function asset(res: http.ServerResponse, type: string, body: string): void {
  res.writeHead(200, { 'content-type': `${type}; charset=utf-8`, ...SECURITY_HEADERS });
  res.end(body);
}

function text(res: http.ServerResponse, status: number, body: string): void {
  res.writeHead(status, { 'content-type': 'text/plain; charset=utf-8', ...SECURITY_HEADERS });
  res.end(body);
}

function json(res: http.ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', ...SECURITY_HEADERS });
  res.end(JSON.stringify(body));
}
