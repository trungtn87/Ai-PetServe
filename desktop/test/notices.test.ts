import assert from 'node:assert/strict';
import { once } from 'node:events';
import { mkdtemp, readFile } from 'node:fs/promises';
import { createServer, type AddressInfo } from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import type { RemoteConfig } from '../src/config.js';
import { sendNotice, startNoticeServer } from '../src/notices/local.js';
import { NoticeStore, releaseTime } from '../src/notices/store.js';
import { autoNotices, startRemote } from '../src/remote/commands.js';
import { StateStore } from '../src/remote/state.js';
import { builtinTools } from '../src/agent/tools.js';
import { parseArgs } from '../src/app.js';
import { parseNotifyArgs } from '../src/features/notices.js';
import { makeRig } from './fakes.js';
import { FakePhone, readReply } from './phone.js';

const at = (h: number, m = 0) => new Date(2026, 11, 21, h, m).getTime(); // 21/12/2026 giờ máy
async function dir() {
  return mkdtemp(path.join(os.tmpdir(), 'zdesk-notice-'));
}
async function storeAt(now: { t: number }) {
  return new NoticeStore(path.join(await dir(), 'n.json'), () => now.t);
}

async function freeRemotePorts() {
  // Giữ cả hai cổng để hệ điều hành cấp hai số khác nhau, rồi đóng trước khi trả về.
  await using remote = createServer();
  await using notices = createServer();
  for (const server of [remote, notices]) {
    await once(server.listen(0, '127.0.0.1'), 'listening');
  }
  return {
    port: (remote.address() as AddressInfo).port,
    noticePort: (notices.address() as AddressInfo).port,
  };
}

test('tin vào hàng, điện thoại lấy rồi xác nhận thì không lấy lại', async () => {
  const now = { t: at(10) };
  const store = await storeAt(now);
  const added = await store.add({ nguon: 'z-stock', tieuDe: 'FPT chạm 92.000', noiDung: 'FPT lên tới 92.100' });
  assert.equal(added.status, 'moi');
  const first = await store.list(0);
  assert.equal(first.notices.length, 1);
  assert.equal(first.notices[0]!.tieuDe, 'FPT chạm 92.000');
  assert.deepEqual(await store.ack([first.notices[0]!.id, 'khong-co']), { acked: 1 });
  assert.equal((await store.list(0)).notices.length, 0);
});

test('mười tin cùng nguồn trong một phút: nhận tối đa 6, tin trùng gộp làm một', async () => {
  const now = { t: at(10) };
  const store = await storeAt(now);
  const outcomes: string[] = [];
  for (let i = 0; i < 10; i++) {
    now.t += 5_000;
    outcomes.push((await store.add({ nguon: 'z-stock', tieuDe: 'FPT chạm 92.000' })).status);
  }
  assert.deepEqual(outcomes, ['moi', 'gop', 'gop', 'gop', 'gop', 'gop', 'gioi-han', 'gioi-han', 'gioi-han', 'gioi-han']);
  const { notices } = await store.list(0);
  assert.equal(notices.length, 1);
  assert.equal(notices[0]!.tieuDe, 'FPT chạm 92.000 (6 lần)');
  // Sau một giờ nguồn gửi lại được; tin khác tiêu đề không bị gộp.
  now.t += 3_600_000;
  assert.equal((await store.add({ nguon: 'z-stock', tieuDe: 'HPG dưới 25.000' })).status, 'moi');
  // Nguồn khác có hạn mức riêng.
  assert.equal((await store.add({ nguon: 'script', tieuDe: 'HPG dưới 25.000' })).status, 'moi');
});

test('tin trùng sau hơn 30 phút là tin mới', async () => {
  const now = { t: at(10) };
  const store = await storeAt(now);
  await store.add({ nguon: 'z-stock', tieuDe: 'A' });
  now.t += 31 * 60_000;
  assert.equal((await store.add({ nguon: 'z-stock', tieuDe: 'A' })).status, 'moi');
});

test('giờ yên lặng: tin thường chờ tới 7:00, tin gấp đi ngay', async () => {
  const now = { t: at(23) };
  const store = await storeAt(now);
  await store.add({ nguon: 'z-stock', tieuDe: 'thường' });
  await store.add({ nguon: 'z-stock', tieuDe: 'gấp', muc: 'gap' });
  assert.deepEqual((await store.list(0)).notices.map((n) => n.tieuDe), ['gấp']);
  now.t = at(23, 59);
  assert.equal((await store.list(0)).notices.length, 1);
  now.t = new Date(2026, 11, 22, 7, 0).getTime();
  assert.deepEqual((await store.list(0)).notices.map((n) => n.tieuDe).sort(), ['gấp', 'thường']);
  assert.equal(releaseTime(at(3)), at(7));
  assert.equal(releaseTime(at(12)), at(12));
});

test('tin giữ 7 ngày và tối đa 200 tin; chữ nhạy cảm bị che; độ dài bị cắt', async () => {
  const now = { t: at(10) };
  const store = await storeAt(now);
  for (let i = 0; i < 205; i++) {
    now.t += 1000;
    await store.add({ nguon: `s${i % 40}`, tieuDe: `tin ${i}` });
  }
  assert.equal((await store.list(0)).notices.length, 200);
  now.t += 8 * 24 * 3_600_000;
  await store.add({ nguon: 'z-stock', tieuDe: 'mới', noiDung: 'x'.repeat(500) });
  const { notices } = await store.list(0);
  assert.equal(notices.length, 1);
  assert.equal(notices[0]!.noiDung.length, 300);
  await store.add({ nguon: 'z-stock', tieuDe: 'OTP', noiDung: 'Mật khẩu: hunter2xyz, thẻ 4111 1111 1111 1111' });
  const text = JSON.stringify((await store.list(0)).notices);
  assert.ok(!text.includes('hunter2xyz') && !text.includes('4111 1111 1111 1111'), text);
});

test('đầu vào xấu bị từ chối', async () => {
  const store = await storeAt({ t: at(10) });
  await assert.rejects(store.add({ nguon: '../x', tieuDe: 'a' }), /nguon/);
  await assert.rejects(store.add({ nguon: 'a', tieuDe: '   ' }), /tiêu đề/);
  await assert.rejects(store.add({ nguon: 'a', tieuDe: 'a', muc: 'rat-gap' }), /muc/);
});

test('notice.list và notice.ack qua gói có chữ ký, kèm kiểm tra tham số', async () => {
  const now = { t: Date.now() };
  const notices = await storeAt(now);
  const rig = await makeRig({ notices });
  rig.clock.now = now.t;
  const phone = new FakePhone(undefined, undefined, () => rig.clock.now);
  const { state, pending } = await rig.store.openPairing(rig.clock.now);
  assert.equal(readReply((await rig.agent.pair(phone.pairEnvelope(pending.token))).body, state.desk.publicKey).ok, true);
  await notices.add({ nguon: 'z-stock', tieuDe: 'FPT chạm 92.000', muc: 'gap' });

  const listed = readReply((await rig.agent.command(phone.command('notice.list', { params: { since: 0 } }))).body, state.desk.publicKey);
  const got = (listed.result as { notices: { id: string; tieuDe: string }[] }).notices;
  assert.deepEqual(got.map((n) => n.tieuDe), ['FPT chạm 92.000']);

  const bad = readReply((await rig.agent.command(phone.command('notice.ack', { params: { ids: 'x' } }))).body, state.desk.publicKey);
  assert.equal(bad.error?.code, 'BAD_REQUEST');
  const acked = readReply((await rig.agent.command(phone.command('notice.ack', { params: { ids: [got[0]!.id] } }))).body, state.desk.publicKey);
  assert.deepEqual(acked.result, { acked: 1 });
  const again = readReply((await rig.agent.command(phone.command('notice.list'))).body, state.desk.publicKey);
  assert.deepEqual((again.result as { notices: unknown[] }).notices, []);
});

test('lệnh notice.* bị từ chối khi điện thoại lạ, chưa ghép cặp hoặc chưa bật thông báo', async () => {
  const rig = await makeRig();
  const phone = new FakePhone(undefined, undefined, () => rig.clock.now);
  const { state, pending } = await rig.store.openPairing(rig.clock.now);
  await rig.agent.pair(phone.pairEnvelope(pending.token));
  const off = readReply((await rig.agent.command(phone.command('notice.list'))).body, state.desk.publicKey);
  assert.equal(off.error?.code, 'NOTICES_OFF');
  const stranger = new FakePhone(undefined, undefined, () => rig.clock.now);
  const denied = readReply((await rig.agent.command(stranger.command('notice.list'))).body, state.desk.publicKey);
  assert.equal(denied.error?.code, 'UNKNOWN_DEVICE');
});

test('cổng zdesk notify: chỉ nghe 127.0.0.1, cần mã cục bộ, máy khác không vào được', async () => {
  const folder = await dir();
  const state = new StateStore(path.join(folder, 'state.json'));
  // Thử xác thực cổng vào ban ngày, kể cả khi CI chạy trong giờ yên lặng.
  const store = new NoticeStore(path.join(folder, 'n.json'), () => at(10));
  const srv = await startNoticeServer({ store, state, port: 0 });
  try {
    const port = (srv.server.address() as import('node:net').AddressInfo).port;
    assert.equal((srv.server.address() as import('node:net').AddressInfo).address, '127.0.0.1');
    const post = (headers: Record<string, string>) =>
      fetch(`http://127.0.0.1:${port}/v1/notify`, { method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: JSON.stringify({ nguon: 'z-stock', tieuDe: 'x' }) });
    assert.equal((await post({})).status, 401);
    assert.equal((await post({ 'x-zdesk-local': 'sai' })).status, 401);
    assert.equal((await store.list(0)).notices.length, 0);
    const code = await state.localCode();
    assert.equal(code, await state.localCode(), 'mã giữ nguyên giữa các lần');
    assert.equal((await post({ 'x-zdesk-local': code })).status, 200);
    assert.equal((await store.list(0)).notices.length, 1);
    const stateText = await readFile(state.file, 'utf8');
    assert.ok(stateText.includes(code));
  } finally {
    await srv.close();
  }
  // Địa chỉ không phải loopback không được nghe (cấu hình sai không được mở cổng ra ngoài trong test này).
  const other = os.networkInterfaces();
  const external = Object.values(other).flat().find((i) => i && !i.internal && i.family === 'IPv4');
  if (external) {
    const s2 = await startNoticeServer({ store, state, port: 0 });
    try {
      const port = (s2.server.address() as import('node:net').AddressInfo).port;
      await assert.rejects(fetch(`http://${external.address}:${port}/v1/notify`, { method: 'POST', signal: AbortSignal.timeout(1500) }));
    } finally {
      await s2.close();
    }
  }
});

test('sendNotice báo rõ khi Z Desk chưa chạy', async () => {
  const folder = await dir();
  const remote = { ...await freeRemotePorts(), stateFile: path.join(folder, 's.json') } as RemoteConfig;
  await assert.rejects(sendNotice(remote, { nguon: 'a', muc: 'thuong', tieuDe: 'x', noiDung: '' }), /chưa chạy/);
});

test('startRemote: zdesk notify đi hết đường từ cổng nội bộ tới điện thoại giả', async () => {
  const folder = await dir();
  const remote: RemoteConfig = {
    listen: '127.0.0.1',
    ...await freeRemotePorts(),
    stateFile: path.join(folder, 'state.json'),
    provider: 'auto',
    powerDelaySeconds: 60,
  };
  const running = await startRemote(remote, { out: () => {}, err: () => {}, platform: 'linux' });
  try {
    assert.equal(await sendNotice(remote, { nguon: 'z-stock', muc: 'thuong', tieuDe: 'FPT chạm 92.000', noiDung: 'ok' }), 'moi');
    assert.equal(await sendNotice(remote, { nguon: 'z-stock', muc: 'thuong', tieuDe: 'FPT chạm 92.000', noiDung: 'ok' }), 'gop');
    const store = new NoticeStore(path.join(folder, 'zdesk.notices.json'));
    const { notices } = await store.list(0);
    // Tin thường có thể bị giữ tới 7:00 nếu máy đang chạy test trong giờ yên lặng; tin vẫn nằm trong hàng.
    assert.equal(JSON.parse(await readFile(path.join(folder, 'zdesk.notices.json'), 'utf8')).notices.length, 1);
    assert.ok(notices.length <= 1);
  } finally {
    await running.close();
  }
});

test('công cụ AI desk_notify_phone xếp tin, báo giới hạn, thiếu tiêu đề thì lỗi', async () => {
  const now = { t: at(10) };
  const store = await storeAt(now);
  const rig = await makeRig();
  void rig;
  const tools = builtinTools({
    power: undefined as never,
    deskName: 'May',
    openRemote: async () => ({ provider: 'x', id: '1' }),
    notify: async ({ tieuDe, noiDung, gap }) => (await store.add({ nguon: 'z-desk-ai', muc: gap ? 'gap' : 'thuong', tieuDe, noiDung })).status,
  });
  const tool = tools.find((t) => t.spec.name === 'desk_notify_phone')!;
  assert.equal(tool.kind, 'read');
  assert.equal((await tool.run({}, new AbortController().signal)).isError, true);
  const ok = await tool.run({ tieu_de: 'Xong rồi', noi_dung: 'Đã sao lưu', gap: true }, new AbortController().signal);
  assert.equal(ok.isError, false);
  assert.deepEqual((await store.list(0)).notices.map((n) => [n.tieuDe, n.muc]), [['Xong rồi', 'gap']]);
  assert.equal(builtinTools({ power: undefined as never, deskName: 'M', openRemote: async () => ({ provider: 'x', id: '1' }) }).some((t) => t.spec.name === 'desk_notify_phone'), false);
});

test('Z Desk tự báo: chờ duyệt báo một lần, việc từ điện thoại xong hoặc lỗi; việc từ cửa sổ thì không', async () => {
  const now = { t: at(10) };
  const store = await storeAt(now);
  const listener = autoNotices(store, async () => [], () => {});
  const base = { id: 'job_1', steps: [], createdAt: 0 } as never as Record<string, unknown>;
  const waiting = { ...base, source: 'desk', state: 'waiting', approval: { id: 'ap_1', title: 'Tắt máy', detail: 'sau 60 giây', kind: 'power', askedAt: 0, expiresAt: 1 } };
  listener(waiting as never);
  listener(waiting as never);
  listener({ ...base, id: 'job_2', source: 'phone', state: 'done', result: 'Xong' } as never);
  listener({ ...base, id: 'job_3', source: 'phone', state: 'failed', error: 'Lỗi mạng' } as never);
  listener({ ...base, id: 'job_4', source: 'desk', state: 'done', result: 'x' } as never);
  await new Promise((r) => setTimeout(r, 100));
  const titles = (await store.list(0)).notices.map((n) => n.tieuDe).sort();
  assert.deepEqual(titles, ['Việc cần bạn duyệt', 'Việc của Z bị lỗi', 'Z đã xong việc']);
});

test('parseArgs nhận tùy chọn riêng của zdesk notify', () => {
  const parsed = parseArgs(['notify', '--nguon', 'z-stock', '--tieu-de', 'FPT chạm', '--gap', '--noi-dung', 'ok']);
  assert.equal(parsed.command, 'notify');
  assert.deepEqual(parseNotifyArgs(parsed.positionals), { nguon: 'z-stock', muc: 'gap', tieuDe: 'FPT chạm', noiDung: 'ok' });
  assert.throws(() => parseNotifyArgs(['--nguon', 'a']), /Cách dùng/);
  assert.throws(() => parseArgs(['status', '--nguon', 'x']), /Không có tùy chọn/);
});

