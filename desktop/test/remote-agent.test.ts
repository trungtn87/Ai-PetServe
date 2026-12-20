import { WINDOWS_POWERSHELL } from '../src/windowsPowerShell.js';
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { open } from '../src/remote/crypto.js';
import type { Sealed } from '../src/remote/crypto.js';
import { MAX_CLOCK_SKEW_MS } from '../src/remote/protocol.js';
import { makeRig, ULTRA_ELEMENTS, type Rig } from './fakes.js';
import { FakePhone, readReply } from './phone.js';

async function paired(rig: Rig): Promise<{ phone: FakePhone; deskKey: string }> {
  const phone = new FakePhone(undefined, undefined, () => rig.clock.now);
  const { state, pending } = await rig.store.openPairing(rig.clock.now);
  const reply = await rig.agent.pair(phone.pairEnvelope(pending.token));
  const result = readReply(reply.body, state.desk.publicKey);
  assert.equal(result.ok, true, JSON.stringify(result.error));
  return { phone, deskKey: state.desk.publicKey };
}

async function send(rig: Rig, deskKey: string, envelope: unknown) {
  const reply = await rig.agent.command(envelope);
  return { status: reply.status, result: readReply(reply.body, deskKey) };
}

test('ghép cặp bằng mã QR rồi gửi lệnh status, câu trả lời có chữ ký của Z Desk', async () => {
  const rig = await makeRig();
  const { phone, deskKey } = await paired(rig);
  const state = await rig.store.load();
  assert.equal(state.devices.length, 1);
  assert.equal(state.pending, undefined, 'mã ghép cặp chỉ dùng một lần');
  const { status, result } = await send(rig, deskKey, phone.command('status'));
  assert.equal(status, 200);
  assert.deepEqual(result.result, { power: null });
});

test('hai điện thoại ghép đồng thời bằng một mã chỉ có một máy thành công', async () => {
  const rig = await makeRig();
  const { state, pending } = await rig.store.openPairing(rig.clock.now);
  const phones = [new FakePhone(), new FakePhone()];
  const replies = await Promise.all(phones.map(phone => rig.agent.pair(phone.pairEnvelope(pending.token))));
  assert.deepEqual(replies.map(r => r.status).sort(), [200, 403]);
  const rejected = replies.find(r => r.status === 403)!;
  assert.equal(readReply(rejected.body, state.desk.publicKey).error?.code, 'PAIRING_CLOSED');
  const saved = await rig.store.load();
  assert.equal(saved.pending, undefined);
  assert.deepEqual(saved.devices.map(d => d.id), [phones[replies.findIndex(r => r.status === 200)]!.deviceId]);
});

test('mã ghép cặp sai, hết hạn hoặc đã dùng thì bị từ chối', async () => {
  const rig = await makeRig();
  const { state, pending } = await rig.store.openPairing(rig.clock.now);
  const phone = new FakePhone(undefined, undefined, () => rig.clock.now);
  const wrong = readReply((await rig.agent.pair(phone.pairEnvelope('sai-ma-ghep-cap-123456'))).body, state.desk.publicKey);
  assert.equal(wrong.error?.code, 'PAIRING_CLOSED');

  assert.equal(readReply((await rig.agent.pair(phone.pairEnvelope(pending.token))).body, state.desk.publicKey).ok, true);
  const again = new FakePhone(undefined, undefined, () => rig.clock.now);
  const reused = readReply((await rig.agent.pair(again.pairEnvelope(pending.token))).body, state.desk.publicKey);
  assert.equal(reused.error?.code, 'PAIRING_CLOSED');

  const next = await rig.store.openPairing(rig.clock.now);
  rig.clock.now += 6 * 60_000;
  const late = new FakePhone(undefined, undefined, () => rig.clock.now);
  const expired = readReply((await rig.agent.pair(late.pairEnvelope(next.pending.token))).body, state.desk.publicKey);
  assert.equal(expired.error?.code, 'PAIRING_CLOSED');
});

test('gói ghép cặp phải do chính khóa trong gói ký', async () => {
  const rig = await makeRig();
  const { state, pending } = await rig.store.openPairing(rig.clock.now);
  const phone = new FakePhone(undefined, undefined, () => rig.clock.now);
  const other = new FakePhone();
  const forged = phone.pairEnvelope(pending.token, { signKey: other.sign.publicKey });
  const result = readReply((await rig.agent.pair(forged)).body, state.desk.publicKey);
  assert.equal(result.error?.code, 'BAD_SIGNATURE');
  assert.equal((await rig.store.load()).devices.length, 0);
});

test('lệnh từ máy lạ, chữ ký sai, lệnh cũ và lệnh gửi lại đều bị từ chối', async () => {
  const rig = await makeRig();
  const { phone, deskKey } = await paired(rig);

  const stranger = new FakePhone(undefined, undefined, () => rig.clock.now);
  assert.equal((await send(rig, deskKey, stranger.command('status'))).result.error?.code, 'UNKNOWN_DEVICE');

  const forged = phone.command('power.shutdown', {}, stranger.sign);
  const bad = await send(rig, deskKey, forged);
  assert.equal(bad.status, 401);
  assert.equal(bad.result.error?.code, 'BAD_SIGNATURE');

  const stale = phone.command('status', { issuedAt: rig.clock.now - MAX_CLOCK_SKEW_MS - 1 });
  assert.equal((await send(rig, deskKey, stale)).result.error?.code, 'STALE');

  const once = phone.command('status');
  assert.equal((await send(rig, deskKey, once)).result.ok, true);
  assert.equal((await send(rig, deskKey, once)).result.error?.code, 'REPLAY');

  assert.equal(rig.calls.length, 0, 'không lệnh nào tới Windows');
});

test('quá nhiều lệnh sai trong một phút thì tạm ngừng nhận', async () => {
  const rig = await makeRig();
  const { phone, deskKey } = await paired(rig);
  const stranger = new FakePhone(undefined, undefined, () => rig.clock.now);
  for (let i = 0; i < 10; i++) await send(rig, deskKey, stranger.command('status'));
  const blocked = await send(rig, deskKey, phone.command('status'));
  assert.equal(blocked.status, 429);
  assert.equal(blocked.result.error?.code, 'RATE_LIMITED');
  rig.clock.now += 61_000;
  assert.equal((await send(rig, deskKey, phone.command('status'))).result.ok, true);
});

test('gói hỏng hoặc lệnh lạ trả lỗi rõ', async () => {
  const rig = await makeRig();
  const { phone, deskKey } = await paired(rig);
  assert.equal((await send(rig, deskKey, { payload: 1 })).result.error?.code, 'BAD_REQUEST');
  assert.equal((await send(rig, deskKey, { payload: '!!', sig: 'x' })).result.error?.code, 'BAD_REQUEST');
  assert.equal((await send(rig, deskKey, phone.command('format.c'))).result.error?.code, 'UNKNOWN_ACTION');
});

test('tắt máy hẹn 60 giây qua shutdown.exe, lệnh thứ hai báo bận, hủy gọi shutdown /a', async () => {
  const rig = await makeRig();
  const { phone, deskKey } = await paired(rig);
  const first = await send(rig, deskKey, phone.command('power.shutdown'));
  assert.equal(first.result.ok, true);
  assert.deepEqual(rig.calls[0]!.args.slice(0, 3), ['/s', '/t', '60']);
  assert.equal(rig.calls[0]!.file, 'shutdown.exe');
  assert.equal((first.result.result as { at: number }).at, rig.clock.now + 60_000);

  const busy = await send(rig, deskKey, phone.command('power.restart'));
  assert.equal(busy.result.error?.code, 'BUSY');

  const status = await send(rig, deskKey, phone.command('status'));
  assert.equal((status.result.result as { power: { kind: string } }).power.kind, 'shutdown');

  const cancelled = await send(rig, deskKey, phone.command('power.cancel'));
  assert.deepEqual(cancelled.result.result, { cancelled: 'shutdown' });
  assert.deepEqual(rig.calls[1], { file: 'shutdown.exe', args: ['/a'] });
  assert.equal((await send(rig, deskKey, phone.command('power.cancel'))).result.error?.code, 'NOTHING_TO_CANCEL');
});

test('khởi động lại dùng /r, cho máy ngủ tự đếm rồi mới gọi Windows và hủy được', async () => {
  const rig = await makeRig();
  const { phone, deskKey } = await paired(rig);
  await send(rig, deskKey, phone.command('power.restart'));
  assert.equal(rig.calls[0]!.args[0], '/r');
  await send(rig, deskKey, phone.command('power.cancel'));

  await send(rig, deskKey, phone.command('power.sleep'));
  assert.equal(rig.timers[0]!.ms, 60_000);
  assert.equal(rig.calls.length, 2, 'chưa gọi lệnh ngủ ngay');
  await send(rig, deskKey, phone.command('power.cancel'));
  assert.equal(rig.timers[0]!.cleared, true);

  await send(rig, deskKey, phone.command('power.sleep'));
  rig.timers[1]!.fn();
  assert.deepEqual(rig.calls.at(-1), { file: 'rundll32.exe', args: ['powrprof.dll,SetSuspendState', '0,1,0'] });
});

test('Windows từ chối lệnh tắt thì báo lỗi và không giữ lệnh chờ', async () => {
  const rig = await makeRig({ respond: () => ({ code: 1, stderr: 'Access is denied.' }) });
  const { phone, deskKey } = await paired(rig);
  const failed = await send(rig, deskKey, phone.command('power.shutdown'));
  assert.equal(failed.result.error?.code, 'COMMAND_FAILED');
  assert.match(failed.result.error!.message, /Access is denied/);
  assert.deepEqual((await send(rig, deskKey, phone.command('status'))).result.result, { power: null });
});

test('máy không chạy Windows thì lệnh nguồn báo chưa hỗ trợ', async () => {
  const rig = await makeRig({ platform: 'linux' });
  const { phone, deskKey } = await paired(rig);
  assert.equal((await send(rig, deskKey, phone.command('power.shutdown'))).result.error?.code, 'UNSUPPORTED_OS');
  assert.equal((await send(rig, deskKey, phone.command('remote.open', { replyKey: phone.agree.publicKey }))).result.error?.code, 'UNSUPPORTED_OS');
});

test('mở UltraViewer: chỉ gửi ID (gói kín) về điện thoại, không đọc mật khẩu, nhớ ID', async () => {
  const rig = await makeRig();
  const { phone, deskKey } = await paired(rig);
  const missingKey = await send(rig, deskKey, phone.command('remote.open'));
  assert.equal(missingKey.result.error?.code, 'BAD_REQUEST');

  const reply = await rig.agent.command(phone.command('remote.open', { replyKey: phone.agree.publicKey }));
  const result = readReply(reply.body, deskKey);
  assert.equal(result.ok, true, JSON.stringify(result.error));
  const { provider, secret } = result.result as { provider: string; secret: Sealed };
  assert.equal(provider, 'ultraviewer');
  assert.deepEqual(JSON.parse(open(phone.agree, secret).toString('utf8')), { id: '123 456 789' });
  const wire = JSON.stringify(reply.body) + Buffer.from(reply.body.payload, 'base64url').toString('utf8');
  assert.ok(!wire.includes('k7p2'), 'mật khẩu UltraViewer không bị đọc hay gửi');
  assert.ok(!rig.logs.join('\n').includes('k7p2'), 'mật khẩu không vào log');
  const last = (await rig.store.load()).lastRemote;
  assert.deepEqual(last, { provider: 'ultraviewer', id: '123 456 789', at: rig.clock.now });
  assert.ok(!JSON.stringify(await rig.store.load()).includes('k7p2'), 'tệp trạng thái không có mật khẩu');
  assert.equal(rig.calls.filter((c) => c.file === WINDOWS_POWERSHELL).length, 1, 'UltraViewer đã mở sẵn thì không mở lại');
});

test('UltraViewer chưa mở thì Z Desk mở rồi đọc lại', async () => {
  let reads = 0;
  const rig = await makeRig({
    respond: (call) => {
      if (call.file !== WINDOWS_POWERSHELL) return {};
      reads++;
      return reads === 1 ? { code: 3 } : { stdout: JSON.stringify(ULTRA_ELEMENTS) };
    },
  });
  const { phone, deskKey } = await paired(rig);
  const result = (await send(rig, deskKey, phone.command('remote.open', { replyKey: phone.agree.publicKey }))).result;
  assert.equal(result.ok, true, JSON.stringify(result.error));
  assert.ok(rig.calls.some((c) => /UltraViewer_Desktop\.exe$/.test(c.file)), 'đã mở UltraViewer');
});

test('không đọc được UltraViewer thì báo lỗi kèm cách dò', async () => {
  const rig = await makeRig({ respond: (call) => (call.file === WINDOWS_POWERSHELL ? { stdout: '[{"name":"Đang tải"}]' } : {}) });
  const { phone, deskKey } = await paired(rig);
  const result = (await send(rig, deskKey, phone.command('remote.open', { replyKey: phone.agree.publicKey }))).result;
  assert.equal(result.error?.code, 'READ_FAILED');
  assert.match(result.error!.message, /zdesk remote-check/);
  assert.doesNotMatch(result.error!.message, /lần trước/);
  await rig.store.rememberRemote('ultraviewer', '555 666 777', rig.clock.now);
  const again = (await send(rig, deskKey, phone.command('remote.open', { replyKey: phone.agree.publicKey }))).result;
  assert.equal(again.error?.code, 'READ_FAILED');
  assert.match(again.error!.message, /ID đọc được lần trước: 555 666 777/);
});

test('RustDesk: lấy ID bằng --get-id và đặt mật khẩu mới mỗi lần', async () => {
  const rig = await makeRig({
    provider: 'rustdesk',
    respond: (call) => (call.args[0] === '--get-id' ? { stdout: '123456789\r\n' } : {}),
  });
  const { phone, deskKey } = await paired(rig);
  const result = (await send(rig, deskKey, phone.command('remote.open', { replyKey: phone.agree.publicKey }))).result;
  assert.equal(result.ok, true, JSON.stringify(result.error));
  const opened = JSON.parse(open(phone.agree, (result.result as { secret: Sealed }).secret).toString('utf8')) as { id: string; password: string };
  assert.equal(opened.id, '123456789');
  const setCall = rig.calls.find((c) => c.args[0] === '--password')!;
  assert.equal(setCall.args[1], opened.password);
  assert.match(opened.password, /^[A-Za-z2-9]{10}$/);
});

test('RustDesk không cho đặt mật khẩu khi thiếu quyền quản trị', async () => {
  const rig = await makeRig({
    provider: 'rustdesk',
    respond: (call) => (call.args[0] === '--get-id' ? { stdout: '123456789' } : { code: 1 }),
  });
  const { phone, deskKey } = await paired(rig);
  const result = (await send(rig, deskKey, phone.command('remote.open', { replyKey: phone.agree.publicKey }))).result;
  assert.equal(result.error?.code, 'NEEDS_ADMIN');
});
