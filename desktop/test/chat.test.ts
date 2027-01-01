import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test, type TestContext } from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { plainProtector } from '../src/agent/secrets.js';
import { BookStore, uid } from '../src/assistants/book.js';
import type { GateView } from '../src/assistants/gate.js';
import { COMMAND_GUIDE } from '../src/assistants/chat.js';
import { Assistants } from '../src/assistants/service.js';
import { MAX_BODY_BYTES, parseCommandRequest } from '../src/remote/protocol.js';
import { agentRig } from './agent-fakes.js';
import { tempStateFile } from './fakes.js';
import { FakePhone } from './phone.js';

const model = 'gemini-test';
const phone = 'phone:a';

/** AI giả, không gọi CLI hay mạng. */
async function rig(t: TestContext) {
  const old = await agentRig({ historyOnly: true });
  const flags = {
    paired: true,
    now: Date.now(),
    gate: 'open' as GateView['state'],
    memory: '',
    write: async (_signal: AbortSignal): Promise<string> => 'Hà Nội.',
  };
  const prompts: string[] = [];
  const recalled: string[] = [];
  const store = new BookStore(await tempStateFile(), { ...plainProtector, kind: 'dpapi' });
  const service = new Assistants({
    store,
    jobs: old.service,
    privateMcp: async () => false,
    paired: async () => flags.paired,
    now: () => flags.now,
    recall: async (query) => {
      recalled.push(query);
      const items = flags.memory ? [{ id: 'm1', text: flags.memory }] : [];
      return { items, text: flags.memory && '<memory>\n- ' + flags.memory + '\n</memory>', overflow: false } as never;
    },
    unlocker: { view: async () => ({ state: flags.gate }), find: async () => undefined, lock: async () => {}, unlock: async () => assert.fail() },
    writer: {
      check: async () => [model],
      write: async (_provider, _model, input, signal, beforeSend) => {
        await beforeSend();
        prompts.push(input);
        return flags.write(signal);
      },
    },
  });
  t.after(async () => {
    await service.close();
    await old.service.close();
  });
  const enable = async (value = true) => {
    const s = await service.request('pc', 'settings');
    await service.request('pc', 'configure', { ...s, enabled: value, model });
  };
  const ask = (text: string, extra = {}) => service.request(phone, 'chat.ask', { text, requestId: uid(), ...extra });
  const end = async (id: string) => {
    for (let i = 0; i < 300; i++) {
      const q = await service.request(phone, 'chat.get', { id });
      if (!['queued', 'running'].includes(q.state)) return q;
      await delay(5);
    }
    return assert.fail('Chờ quá lâu');
  };
  return { service, store, old, flags, prompts, recalled, enable, ask, end };
}
const hold = (signal: AbortSignal) =>
  new Promise<string>((_, reject) => signal.addEventListener('abort', () => reject(new Error('dừng')), { once: true }));

test('AC-1 · báo đúng khi nào dùng được, không chạy CLI để biết', async (t) => {
  const r = await rig(t);
  const ready = () => r.service.request(phone, 'chat.ready');
  assert.deepEqual(await ready(), { ready: false, reason: 'off' });
  await r.enable();
  assert.deepEqual(await ready(), { ready: true, provider: 'antigravity', model });
  for (const state of ['locked', 'expired', 'changed', 'unsupported'] as const) {
    r.flags.gate = state;
    assert.deepEqual(await ready(), { ready: false, reason: 'locked' });
    await assert.rejects(r.ask('Thủ đô nước nào?'), /chưa sẵn sàng/);
  }
  r.flags.gate = 'open';
  const s = await r.service.request('pc', 'settings');
  await r.service.request('pc', 'configure', { ...s, model: '' });
  assert.deepEqual(await ready(), { ready: false, reason: 'model' });
  assert.equal(r.prompts.length, 0);
});

test('AC-2 · trả lời bằng chữ, kèm bộ nhớ và tin trước, không ghi nội dung lên đĩa', async (t) => {
  const r = await rig(t);
  await r.enable();
  r.flags.memory = 'Mẫu thích cà phê ít đường';
  const q = await r.ask('Thủ đô Việt Nam ở đâu?', { history: [{ role: 'user', text: 'Chào Z' }, { role: 'model', text: 'Z nghe đây' }] });
  const done = await r.end(q.id);
  assert.equal(done.state, 'done');
  assert.equal(done.text, 'Hà Nội.');
  assert.deepEqual(done.memories, ['m1']);
  assert.deepEqual(r.recalled, ['Thủ đô Việt Nam ở đâu?']);
  const prompt = r.prompts[0]!;
  for (const part of ['không dùng công cụ', 'Mẫu thích cà phê ít đường', 'Z nghe đây', 'Thủ đô Việt Nam ở đâu?']) assert.ok(prompt.includes(part), part);
  const saved = (await readFile(r.store.file, 'utf8')) + JSON.stringify(await r.store.read((b) => b)) + r.old.logs.join('\n');
  assert.ok(!saved.includes('Hà Nội') && !saved.includes('Thủ đô'));
  assert.deepEqual(await r.old.service.list(), []);
});

test('AC-3 · gửi lại cùng mã không chạy AI lần hai, điện thoại khác không đọc được', async (t) => {
  const r = await rig(t);
  await r.enable();
  const requestId = uid();
  const [a, b] = await Promise.all([r.ask('Câu mẫu', { requestId }), r.ask('Câu mẫu', { requestId })]);
  assert.equal(a.id, b.id);
  await r.end(a.id);
  assert.equal((await r.ask('Câu mẫu', { requestId })).text, 'Hà Nội.');
  assert.equal(r.prompts.length, 1);
  await assert.rejects(r.service.request('phone:b', 'chat.get', { id: a.id }), /không còn giữ/);
  for (const owner of ['pc', 'tg:1']) await assert.rejects(r.service.request(owner, 'chat.ask', { text: 'x', requestId: uid() }));
  r.flags.now += 11 * 60_000;
  await assert.rejects(r.service.request(phone, 'chat.get', { id: a.id }), /không còn giữ/);
});

test('AC-4 · đang bận thì báo bận, dừng được, tắt hoặc gỡ ghép là ngừng ngay', async (t) => {
  const r = await rig(t);
  await r.enable();
  r.flags.write = hold;
  const running = async () => {
    const q = await r.ask('Câu mẫu');
    while (r.prompts.length < count) await delay(5);
    return q;
  };
  let count = 1;
  const a = await running();
  assert.deepEqual(await r.service.request(phone, 'chat.ready'), { ready: false, reason: 'busy' });
  await assert.rejects(r.ask('Câu khác'), /chưa sẵn sàng/);
  assert.equal((await r.service.request(phone, 'chat.cancel', { id: a.id })).state, 'cancelled');
  while (r.old.service.busy) await delay(5);

  count = 2;
  const b = await running();
  await r.enable(false);
  assert.equal((await r.end(b.id)).state, 'cancelled');
  while (r.old.service.busy) await delay(5);

  await r.enable();
  count = 3;
  const c = await running();
  r.flags.paired = false;
  await r.service.revoke();
  r.flags.paired = true;
  assert.equal((await r.end(c.id)).state, 'cancelled');
});

test('AC-5 · lỗi của AI báo rõ, câu sai dạng bị chặn, câu dài nhất vẫn lọt một gói lệnh', async (t) => {
  const r = await rig(t);
  await r.enable();
  r.flags.write = async () => {
    throw new Error('C:\\Users\\An\\secret');
  };
  const failed = await r.end((await r.ask('Câu mẫu')).id);
  assert.equal(failed.state, 'failed');
  assert.equal(failed.error, 'AI trên PC chưa trả lời được.');
  r.flags.write = async () => 'a'.repeat(20_000);
  assert.ok((await r.end((await r.ask('Câu mẫu')).id)).text.length <= 8001);
  for (const p of [{ text: '' }, { text: 'a'.repeat(4001) }, { history: 'x' }, { history: Array(11).fill({ role: 'user', text: 'a' }) }, { history: [{ role: 'user', text: 'a'.repeat(6001) }] }])
    await assert.rejects(r.ask('Câu mẫu', p), /không hợp lệ/);
  // Điện thoại giữ câu hỏi và tin trước trong 9.000 byte.
  const body = JSON.stringify(new FakePhone().command('chat.ask', { params: { requestId: uid(), text: 'ế'.repeat(3000) } }));
  assert.ok(Buffer.byteLength(body) < MAX_BODY_BYTES);
  for (const action of ['chat.ready', 'chat.ask', 'chat.get', 'chat.cancel']) {
    const payload = JSON.parse(Buffer.from(new FakePhone().command(action).payload, 'base64url').toString());
    assert.equal(parseCommandRequest(payload).action, action);
  }
});

test('AC-9 · điện thoại nhờ đọc câu lệnh thì kèm đúng bảng việc, câu mẫu về nguyên vẹn', async (t) => {
  const r = await rig(t);
  await r.enable();
  const guide = (await readFile(new URL('../../../test/fixtures/command_guide.txt', import.meta.url), 'utf8'))
    .replaceAll('\r\n', '\n').trimEnd(); // Git trên Windows đổi dấu xuống dòng.
  assert.equal(COMMAND_GUIDE, guide);
  r.flags.write = async () => '[[VIỆC]] Đếm ngược 15 phút 8 lượt';
  const q = await r.ask('canh cho mình 15 phút tám hiệp', { commands: true });
  assert.equal((await r.end(q.id)).text, '[[VIỆC]] Đếm ngược 15 phút 8 lượt');
  assert.ok(r.prompts[0]!.includes(guide));
  r.flags.write = async () => '[[CHƯA RÕ]] Nhắc lúc mấy giờ?\n[[CHỌN]] Nhắc gọi mẹ lúc 8 giờ tối';
  const ask = await r.ask('nhớ vụ gọi mẹ', { commands: true, remember: true });
  const done = await r.end(ask.id);
  assert.match(done.text!, /^\[\[CHƯA RÕ\]\].*\n\[\[CHỌN\]\]/);
  assert.equal(done.remember, undefined);
  // Bản điện thoại cũ, hoặc giá trị lạ, thì không kèm.
  for (const extra of [{}, { commands: 'true' }]) await r.end((await r.ask('Thủ đô nước nào?', extra)).id);
  assert.ok(!r.prompts[2]!.includes('[[VIỆC]]') && !r.prompts[3]!.includes('[[VIỆC]]'));
});
