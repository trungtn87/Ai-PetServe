import assert from 'node:assert/strict';
import { access, mkdir, mkdtemp, readFile, writeFile } from 'node:fs/promises';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { EXIT_OK, main } from '../src/app.js';
import { FEATURES } from '../src/features/index.js';
import { DEFAULT_ULTRAVIEWER_PATHS } from '../src/remote/remoteAccess.js';
import { qrMatrix } from '../src/ui/qr.js';
import { startUiServer } from '../src/ui/server.js';
import { ModelError } from '../src/agent/types.js';
import { FolderPickError } from '../src/remote/ultraviewerPath.js';
import { renderAppJs, renderCss } from '../src/ui/page.js';
import { appWindowArgs, openAppWindow } from '../src/ui/window.js';
import { fakeRunner } from './fakes.js';
import { fakeServer } from './helpers.js';

test('mã QR: ma trận vuông, có ô định vị ở góc', () => {
  const rows = qrMatrix(JSON.stringify({ v: 1, t: 'petserve-zdesk', host: '100.64.0.1', token: 'abc' }));
  assert.ok(rows.length >= 21);
  for (const row of rows) assert.equal(row.length, rows.length);
  assert.equal(rows[0]!.slice(0, 7), '1111111');
  assert.equal(rows[1]!.slice(0, 7), '1000001');
});

test('trang ghép phần script của từng chức năng có giao diện, theo thứ tự', () => {
  const js = renderAppJs(FEATURES);
  const order = ['mcp', 'remote', 'startup'].map((id) => js.indexOf(`ZDesk.panel('${id}'`));
  assert.ok(order.every((i) => i > 0));
  assert.deepEqual([...order].sort((a, b) => a - b), order);
  assert.ok(js.trimEnd().endsWith('ZDesk.start();'));
  assert.doesNotMatch(js, /innerHTML/);
  assert.doesNotMatch(js, /\bstyle\s*:/);
  for (const name of ['job-item', 'job-heading', 'rules-preview']) {
    assert.ok(js.includes(name) && renderCss().includes('.' + name));
  }
});

test('cửa sổ app: Edge hoặc Chrome chế độ app với hồ sơ riêng', () => {
  const args = appWindowArgs('http://127.0.0.1:47230/?t=x', 'C:\\profile');
  assert.ok(args.includes('--app=http://127.0.0.1:47230/?t=x'));
  assert.ok(args.includes('--user-data-dir=C:\\profile'));
});

function request(url: string, options: { method?: string; headers?: Record<string, string>; body?: string } = {}) {
  return new Promise<{ status: number; headers: http.IncomingHttpHeaders; body: string }>((resolve, reject) => {
    const req = http.request(url, { method: options.method ?? 'GET', headers: options.headers }, (res) => {
      const chunks: Buffer[] = [];
      res.on('data', (c: Buffer) => chunks.push(c));
      res.on('end', () => resolve({ status: res.statusCode ?? 0, headers: res.headers, body: Buffer.concat(chunks).toString('utf8') }));
    });
    req.on('error', reject);
    req.end(options.body);
  });
}

async function waitUntil(check: () => boolean | Promise<boolean>, what: string): Promise<void> {
  for (let i = 0; i < 200; i++) {
    if (await check()) return;
    await new Promise((r) => setTimeout(r, 25));
  }
  throw new Error(`Chờ quá lâu: ${what}`);
}

test('mã mở cửa sổ hết hạn sau 30 giây, lỗi model và hộp chọn thư mục có lời báo riêng', async (t) => {
  let now = Date.now();
  t.mock.method(Date, 'now', () => now);
  const server = await startUiServer({
    features: [], configPath: 'fake.json', port: 0, io: { out: () => {}, err: () => {} },
    appActions: {
      models: async () => { throw new ModelError('BAD_KEY', 'Khóa sai.', 'stop'); },
      pick: async () => { throw new FolderPickError('Không chọn được thư mục.'); },
    },
  });
  t.after(() => server.close());
  now += 30_000;
  assert.equal((await request(server.launchUrl)).status, 403);
  for (const [name, message] of Object.entries({ models: 'Khóa sai.', pick: 'Không chọn được thư mục.' })) {
    const res = await request(server.url + '/api/app/' + name, {
      method: 'POST', headers: { cookie: 'zdesk_ui=' + server.token, 'x-zdesk': '1' },
    });
    assert.deepEqual(JSON.parse(res.body), { ok: false, error: message });
  }
});

test('giao diện: mở cửa sổ, chặn trang lạ, gọi các chức năng, mở lại cửa sổ cũ, thoát', async (t) => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-ui-'));
  const appData = await mkdtemp(path.join(os.tmpdir(), 'zdesk-appdata-'));
  const config = path.join(dir, 'zdesk.config.json');
  const port = 20_000 + Math.floor(Math.random() * 30_000);
  await writeFile(config, JSON.stringify({ servers: { notes: fakeServer() }, remote: { listen: '127.0.0.1', port } }));

  const opened: string[] = [];
  const out: string[] = [];
  // Thư mục cài UltraViewer giả, và hộp chọn thư mục giả trả về thư mục đó.
  const uvDir = path.join(dir, 'Apps', 'UltraViewer');
  // Chỉ tìm trong thư mục mẫu, kể cả khi máy chạy test đã cài UltraViewer.
  const paths = DEFAULT_ULTRAVIEWER_PATHS;
  const defaults = paths.splice(0, paths.length, path.join(dir, 'UltraViewer_Desktop.exe'));
  t.after(() => { paths.splice(0, paths.length, ...defaults); });
  await mkdir(uvDir, { recursive: true });
  await writeFile(path.join(uvDir, 'UltraViewer_Desktop.exe'), '');
  const { runner, calls } = fakeRunner((call) => (call.args.includes('-STA') ? { stdout: `${uvDir}\r\n` } : {}));
  const serveStop = new AbortController();
  let serving: Promise<number> | undefined;
  const base = {
    out: (l: string) => out.push(l),
    err: (l: string) => out.push(l),
    env: { ZDESK_UI_PORT: '0', APPDATA: appData },
    platform: 'win32' as const,
    runner,
    launcher: { kind: 'exe' as const, path: 'C:\\ZDesk\\Z Desk.exe' },
    tray: { startTray: () => ({ setTip: () => {}, notify: () => {}, close: async () => {} }) },
    openWindow: (url: string) => {
      opened.push(url);
      return {};
    },
    // "Chạy nền" trong test: chạy zdesk serve ngay trong tiến trình này.
    spawnBackground: (args: string[]) => {
      serving = main(args, { ...base, signal: serveStop.signal });
    },
  };
  const uiStop = new AbortController();
  const ui = main(['ui', '--config', config], { ...base, signal: uiStop.signal });
  try {
    await waitUntil(() => opened.length === 1, 'cửa sổ mở');
    const launch = new URL(opened[0]!);
    const origin = launch.origin;
    const hostHeader = launch.host;

    assert.equal((await request(`${origin}/`)).status, 403, 'thiếu cookie');
    assert.equal((await request(`${origin}/?t=sai`)).status, 403, 'sai mã');
    const nonceCookie = 'zdesk_ui=' + launch.searchParams.get('t');
    assert.equal((await request(origin, { headers: { cookie: nonceCookie } })).status, 403);
    const first = await request(opened[0]!);
    assert.equal(first.status, 303);
    const cookie = String(first.headers['set-cookie']?.[0]).split(';')[0]!;
    assert.notEqual(cookie, nonceCookie);
    assert.equal((await request(opened[0]!, { headers: { cookie } })).status, 403);
    assert.match(String(first.headers['set-cookie']), /HttpOnly; SameSite=Strict/);
    const page = await request(`${origin}/`, { headers: { cookie } });
    assert.equal(page.status, 200);
    assert.match(String(page.headers['content-security-policy']), /script-src 'self'/);
    assert.equal((await request(`${origin}/`, { headers: { cookie, host: 'evil.example:80' } })).status, 403, 'DNS rebinding');

    async function api(name: string, body: unknown = {}, headers: Record<string, string> = {}) {
      const res = await request(`${origin}/api/${name}`, {
        method: 'POST',
        headers: { cookie, 'x-zdesk': '1', 'content-type': 'application/json', ...headers },
        body: JSON.stringify(body),
      });
      return { status: res.status, ...(JSON.parse(res.body) as { ok: boolean; data?: any; error?: string }) };
    }
    assert.equal((await request(`${origin}/api/app/info`, { method: 'POST', headers: { cookie } })).status, 403, 'thiếu x-zdesk');
    assert.equal((await api('app/info', {}, { origin: 'http://evil.example' })).status, 403, 'trang lạ');
    assert.equal(hostHeader, `127.0.0.1:${launch.port}`);

    for (const action of ['models', 'submit', 'decide']) {
      assert.match((await api('agent/' + action, { vendor: 'gemini', text: 'Mẫu' })).error!, /tạm tắt/);
    }
    assert.match((await api('agent/setKey', { name: 'gemini', value: 'x' })).error!, /Khóa không đúng dạng/);
    const info = await api('app/info');
    assert.equal(info.ok, true, info.error);
    assert.equal(info.data.configOk, true);
    assert.equal(info.data.serverCount, 1);
    assert.equal((await api('app/create-config')).ok, false, 'không ghi đè cấu hình');

    assert.deepEqual((await api('mcp/servers')).data.map((s: { name: string }) => s.name), ['notes']);
    const check = await api('mcp/check', { server: 'notes' });
    assert.equal(check.data.ok, true, JSON.stringify(check));
    const tools = await api('mcp/tools', { server: 'notes' });
    assert.ok(tools.data.some((t: { name: string; access: string }) => t.name === 'list_notes' && t.access === 'read'));
    assert.match(String((await api('mcp/tools', { server: 'khong-co' })).error), /Không có server/);

    assert.deepEqual((await api('startup/status')).data, { supported: true, enabled: false });
    assert.equal((await api('startup/on')).ok, true);
    assert.equal((await api('startup/status')).data.enabled, true);
    assert.equal((await api('startup/off')).data.removed, true);

    let remote = await api('remote/status');
    assert.equal(remote.data.listening, false);
    assert.equal(remote.data.host, '127.0.0.1');
    const started = await api('remote/start');
    assert.equal(started.ok, true, started.error);
    remote = await api('remote/status');
    assert.equal(remote.data.listening, true);
    assert.equal(remote.data.background, true);
    assert.match((await api('agent/get', { jobId: 'job_missing' })).error!, /Không tìm thấy việc/);

    // UltraViewer: chưa thấy, chọn thư mục, lưu vào cấu hình, bật lại việc nhận lệnh để dùng đường dẫn mới.
    let viewer = await api('remote/viewerInfo');
    assert.deepEqual(viewer.data, { configured: null, found: null, canBrowse: true, last: null });
    const browsed = await api('remote/viewerBrowse', { start: 'C:\\' });
    assert.equal(browsed.data.folder, uvDir);
    assert.equal((await api('agent/memoryBrowse')).data.folder, uvDir);
    assert.equal((await api('remote/chooseInbox')).data, uvDir);
    assert.deepEqual(calls.filter((c) => c.args.includes('-STA')).map((c) => c.env?.ZDESK_PICK_TITLE), [
      'Chọn thư mục cài UltraViewer (thư mục có UltraViewer_Desktop.exe)',
      'Chọn thư mục "PetServe Z" trong Google Drive',
      'Chọn thư mục nhận tệp trên PC',
    ]);
    assert.match(String((await api('remote/viewerSet', { path: path.join(dir, 'Apps', 'khong-co') })).error), /Không thấy UltraViewer_Desktop.exe/);
    const set = await api('remote/viewerSet', { path: path.join(dir, 'Apps') });
    assert.equal(set.ok, true, set.error);
    assert.equal(set.data.exe, path.join(uvDir, 'UltraViewer_Desktop.exe'));
    assert.equal(set.data.restarted, true);
    assert.equal(JSON.parse(await readFile(config, 'utf8')).remote.ultraviewerPath, set.data.exe);
    assert.equal((await api('remote/status')).data.listening, true, 'vẫn nhận lệnh sau khi bật lại');
    viewer = await api('remote/viewerInfo');
    assert.deepEqual(viewer.data, { configured: set.data.exe, found: set.data.exe, canBrowse: true, last: null });
    const cleared = await api('remote/viewerClear');
    assert.equal(cleared.data.configured, null);
    assert.equal(JSON.parse(await readFile(config, 'utf8')).remote.ultraviewerPath, undefined);

    const pairing = await api('remote/pair');
    assert.equal(pairing.data.reachable, true);
    assert.equal(pairing.data.qr[0].length, pairing.data.qr.length);
    assert.equal((await api('remote/unpair', { id: 'khong-co' })).data.removed, false);
    const stopped = await api('remote/stop');
    assert.equal(stopped.ok, true, stopped.error);
    assert.equal(await serving, EXIT_OK);
    assert.equal((await api('remote/status')).data.listening, false);
    assert.equal((await api('remote/stop')).ok, false, 'không còn gì để tắt');

    // Bấm đúp lần nữa: hiện lại cửa sổ cũ, không mở thêm máy chủ.
    const again = await main(['ui', '--config', config], base);
    assert.equal(again, EXIT_OK);
    assert.equal(opened.length, 2);
    assert.equal(new URL(opened[1]!).origin, origin);
    assert.notEqual(opened[1], opened[0]);
    assert.equal((await request(opened[1]!)).status, 303);
    assert.equal((await request(opened[1]!)).status, 403);

    assert.equal((await api('app/quit')).ok, true);
    assert.equal(await ui, EXIT_OK);
    await assert.rejects(access(path.join(dir, 'zdesk.ui.json')));
  } finally {
    serveStop.abort();
    uiStop.abort();
    await ui;
  }
});

// Trình duyệt giả là một script có dòng #!, Windows không chạy kiểu này được.
test('cửa sổ app: biết cửa sổ còn mở, thoát Z Desk thì đóng cửa sổ', { skip: process.platform === 'win32' }, async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-browser-'));
  const browser = path.join(dir, 'fake-browser');
  const argsFile = path.join(dir, 'args.json');
  await writeFile(
    browser,
    `#!${process.execPath}\nrequire('fs').writeFileSync(${JSON.stringify(argsFile)}, JSON.stringify(process.argv.slice(2)));\nsetInterval(() => {}, 1000);\n`,
    { mode: 0o755 },
  );
  const handle = openAppWindow('http://127.0.0.1:1/?t=x', { ZDESK_BROWSER: browser, HOME: dir }, 'linux');
  await waitUntil(async () => access(argsFile).then(() => true, () => false), 'trình duyệt giả chạy');
  assert.equal(handle.isAlive?.(), true);
  assert.ok(JSON.parse(await readFile(argsFile, 'utf8')).includes('--app=http://127.0.0.1:1/?t=x'));
  handle.close?.();
  await waitUntil(() => handle.isAlive?.() === false, 'cửa sổ đóng');
});
