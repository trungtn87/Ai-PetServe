import { WINDOWS_POWERSHELL } from '../src/windowsPowerShell.js';
import assert from 'node:assert/strict';
import { writeFile } from 'node:fs/promises';
import path from 'node:path';
import { test } from 'node:test';
import { EXIT_OK, EXIT_USAGE, main } from '../src/app.js';
import type { PairingCode } from '../src/remote/protocol.js';
import { startServer } from '../src/remote/server.js';
import { fakeRunner, makeRig, tempStateFile } from './fakes.js';
import { FakePhone, readReply } from './phone.js';

async function post(url: string, body: unknown) {
  const res = await fetch(url, { method: 'POST', headers: { 'content-type': 'application/json' }, body: typeof body === 'string' ? body : JSON.stringify(body) });
  return { status: res.status, json: (await res.json()) as Record<string, unknown> };
}

test('máy chủ HTTP: ping, ghép cặp, lệnh, đường dẫn lạ, gói quá lớn, JSON hỏng', async () => {
  const rig = await makeRig();
  const { server, url } = await startServer(rig.agent, '127.0.0.1', 0);
  try {
    const ping = await fetch(`${url}/v1/ping`);
    assert.deepEqual(await ping.json(), { ok: true, v: 1, app: 'zdesk' });

    const { state, pending } = await rig.store.openPairing(rig.clock.now);
    const phone = new FakePhone(undefined, undefined, () => rig.clock.now);
    const paired = await post(`${url}/v1/pair`, phone.pairEnvelope(pending.token));
    assert.equal(paired.status, 200);
    assert.equal(readReply(paired.json as never, state.desk.publicKey).ok, true);

    const status = await post(`${url}/v1/command`, phone.command('status'));
    assert.equal(status.status, 200);
    assert.deepEqual(readReply(status.json as never, state.desk.publicKey).result, { power: null });

    assert.equal((await fetch(`${url}/v1/other`)).status, 404);
    assert.equal((await post(`${url}/v1/command`, 'x'.repeat(20_000))).status, 413);
    assert.equal((await post(`${url}/v1/command`, '{hỏng')).status, 400);
  } finally {
    server.close();
    server.closeAllConnections();
  }
});

async function remoteConfig(extra: Record<string, unknown> = {}): Promise<{ file: string; port: number }> {
  const stateFile = await tempStateFile();
  const port = 20_000 + Math.floor(Math.random() * 30_000);
  const file = path.join(path.dirname(stateFile), 'zdesk.config.json');
  await writeFile(file, JSON.stringify({ remote: { listen: '127.0.0.1', port, stateFile, ...extra } }));
  return { file, port };
}

test('zdesk pair, serve, devices, unpair chạy trọn một vòng', async () => {
  const { file, port } = await remoteConfig({ wakeMac: 'AA:BB:CC:DD:EE:01' });
  const out: string[] = [];
  const err: string[] = [];
  const controller = new AbortController();
  const { runner } = fakeRunner();
  const tray = { started: 0, closed: 0, tip: '' };
  const io = {
    out: (l: string) => out.push(l),
    err: (l: string) => err.push(l),
    env: {},
    runner,
    platform: 'win32' as const,
    signal: controller.signal,
    launcher: { kind: 'exe' as const, path: 'C:\\Z\\Z Desk.exe' },
    tray: {
      startTray: (o: { tip: string }) => {
        tray.started++;
        tray.tip = o.tip;
        return { setTip: () => {}, notify: () => {}, close: async () => { tray.closed++; } };
      },
    },
  };

  const serving = main(['serve', '--config', file], io);
  for (let i = 0; i < 50 && !out.some((l) => l.includes('đang nghe')); i++) await new Promise((r) => setTimeout(r, 20));
  assert.ok(out.some((l) => l.includes(`127.0.0.1:${port}`)), out.join('\n'));

  let code: PairingCode | undefined;
  const pairRun = await main(['pair', '--config', file], { ...io, onPairingCode: (c) => (code = c) });
  assert.equal(pairRun, EXIT_OK);
  assert.equal(code?.host, '127.0.0.1');
  assert.equal(code?.port, port);
  assert.equal(code?.wake?.mac, 'AA:BB:CC:DD:EE:01');
  assert.ok(!err.some((l) => l.includes('Chưa thấy Z Desk')), 'pair thấy serve đang chạy');

  const phone = new FakePhone();
  const res = await post(`http://127.0.0.1:${port}/v1/pair`, phone.pairEnvelope(code!.token));
  assert.equal(readReply(res.json as never, code!.deskKey).ok, true);
  const cmd = await post(`http://127.0.0.1:${port}/v1/command`, phone.command('power.shutdown'));
  assert.equal(readReply(cmd.json as never, code!.deskKey).ok, true);
  assert.ok(out.some((l) => l.includes('power.shutdown xong')));

  out.length = 0;
  assert.equal(await main(['devices', '--config', file], io), EXIT_OK);
  assert.match(out.join('\n'), new RegExp(phone.deviceId));
  assert.equal(await main(['unpair', phone.deviceId, '--config', file], io), EXIT_OK);
  const after = await post(`http://127.0.0.1:${port}/v1/command`, phone.command('status'));
  assert.equal(readReply(after.json as never, code!.deskKey).error?.code, 'UNKNOWN_DEVICE');

  controller.abort();
  assert.equal(await serving, EXIT_OK);
  assert.equal(tray.started, 1, 'có biểu tượng ở khay khi đang nhận lệnh');
  assert.match(tray.tip, /đang nhận lệnh/);
  assert.equal(tray.closed, 1, 'dừng nhận lệnh thì gỡ khay');
});

test('lệnh điều khiển từ xa khi cấu hình chưa có remote thì hướng dẫn thêm', async () => {
  const stateFile = await tempStateFile();
  const file = path.join(path.dirname(stateFile), 'zdesk.config.json');
  await writeFile(file, JSON.stringify({ servers: { a: { command: 'node' } } }));
  const err: string[] = [];
  const code = await main(['pair', '--config', file], { out: () => {}, err: (l) => err.push(l), env: {} });
  assert.equal(code, EXIT_USAGE);
  assert.match(err.join('\n'), /chưa có mục "remote"/);
});

test('không có Tailscale và không ghi remote.listen thì báo cách sửa', async () => {
  const stateFile = await tempStateFile();
  const file = path.join(path.dirname(stateFile), 'zdesk.config.json');
  await writeFile(file, JSON.stringify({ remote: { stateFile } }));
  const err: string[] = [];
  const code = await main(['serve', '--config', file], { out: () => {}, err: (l) => err.push(l), env: {}, interfaces: {} });
  assert.equal(code, 1);
  assert.match(err.join('\n'), /Chưa thấy địa chỉ Tailscale/);
});

test('remote-check chỉ in hình dạng chữ, không in mật khẩu', async () => {
  const { file } = await remoteConfig({ ultraviewerPath: process.execPath, rustdeskPath: path.join(path.dirname(process.execPath), 'khong-co.exe') });
  const unreadable = JSON.stringify([{ type: 'ControlType.Edit', value: 'zq' }, { type: 'ControlType.Edit', value: 'secret9' }]);
  const { runner } = fakeRunner((call) => (call.file === WINDOWS_POWERSHELL ? { stdout: unreadable } : {}));
  const out: string[] = [];
  const code = await main(['remote-check', '--config', file], { out: (l) => out.push(l), err: () => {}, env: {}, runner, platform: 'win32' });
  assert.equal(code, 1);
  const text = out.join('\n');
  assert.match(text, /"aaaaaa9"/);
  assert.ok(!text.includes('secret9'));
});
