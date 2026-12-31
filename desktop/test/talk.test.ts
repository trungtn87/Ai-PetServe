import assert from 'node:assert/strict';
import { mkdir, mkdtemp, readFile, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test, type TestContext } from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { plainProtector } from '../src/agent/secrets.js';
import { BookStore, uid } from '../src/assistants/book.js';
import { Assistants } from '../src/assistants/service.js';
import { talkFeature } from '../src/features/talk.js';
import { talkScript } from '../src/features/talk.ui.js';
import { fileOf, type Snapshot } from '../src/memory/drive.js';
import { SharedMemory } from '../src/memory/service.js';
import { MemoryStore } from '../src/memory/store.js';
import type { Talk } from '../src/memory/talk.js';
import { agentRig } from './agent-fakes.js';
import { makeRig, tempStateFile } from './fakes.js';
import { FakePhone, readReply } from './phone.js';

const vectors = JSON.parse((await readFile(new URL('../../../test/fixtures/auto_memory_vectors.json', import.meta.url), 'utf8')).replaceAll('{A35}', 'a'.repeat(35)));
const T: number = vectors.now;
const HOUR = 3_600_000;
const SPACE = 'g-khothu0001';
const talkOf = (id: string, from: 'phone' | 'desk', at: number, question = 'Viết hộ thư mời'): Talk => ({ id, from, at, turns: [{ role: 'user', text: question }, { role: 'model', text: 'Mời bạn tới dự.' }] });

async function memoryRig() {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-talk-'));
  const folder = path.join(dir, 'PetServe Z');
  await mkdir(path.join(folder, 'memory'), { recursive: true });
  await mkdir(path.join(folder, 'rules'), { recursive: true });
  const flags = { now: T };
  const write = (by: 'phone' | 'desk', more: Partial<Snapshot> = {}) =>
    writeFile(fileOf(folder, by), JSON.stringify({ v: 1, space: SPACE, by, savedAt: flags.now, syncedAt: 0, items: [], ...more }));
  await write('phone');
  await write('desk');
  const memory = new SharedMemory({ store: new MemoryStore(path.join(dir, 'zdesk.memory.json')), folder: async () => folder, now: () => flags.now });
  const everything = async () => (await readFile(path.join(dir, 'zdesk.memory.json'), 'utf8').catch(() => '')) + (await readFile(fileOf(folder, 'desk'), 'utf8'));
  return { dir, folder, flags, write, memory, everything };
}

/** Trang Trò chuyện với AI giả, không gọi CLI hay mạng. */
async function rig(t: TestContext) {
  const m = await memoryRig();
  const old = await agentRig({ historyOnly: true });
  const prompts: string[] = [];
  const flags = { write: async (_: AbortSignal): Promise<string> => 'Hà Nội.' };
  const service = new Assistants({
    store: new BookStore(await tempStateFile(), { ...plainProtector, kind: 'dpapi' }),
    jobs: old.service,
    privateMcp: async () => false,
    paired: async () => true,
    now: () => m.flags.now,
    recall: (query) => m.memory.forPrompt(query),
    shared: m.memory,
    unlocker: { view: async () => ({ state: 'open' }), find: async () => undefined, lock: async () => {}, unlock: async () => assert.fail() },
    writer: {
      check: async () => ['gemini-test'],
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
  const s = await service.request('pc', 'settings');
  await service.request('pc', 'configure', { ...s, enabled: true, model: 'gemini-test' });
  const run = async (op: string, p: Record<string, unknown> = {}) => (await service.conversation!.control(op, p)) as any;
  const settle = async () => {
    for (let i = 0; i < 400; i++) {
      const v = await run('talk.view');
      if (v.pending === null && !old.service.busy) return v;
      await delay(5);
    }
    return assert.fail('Chờ quá lâu');
  };
  const ask = async (text: string, answer?: string) => {
    if (answer !== undefined) flags.write = async () => answer;
    await run('talk.ask', { text });
    return settle();
  };
  return { ...m, service, prompts, reply: flags, run, settle, ask, old };
}

test('Z tự nhớ trên PC: lưu, báo một dòng, hoàn tác được; chuyện nhạy cảm hỏi trước', async (t) => {
  const r = await rig(t);
  await writeFile(path.join(r.folder, 'rules', 'memory.md'), '<!-- chú thích -->\n# Ghi nhớ\n- Không nhớ chuyện công ty\n');
  let v = await r.ask('Từ giờ gọi mình là Tí nhé', 'Được, Z gọi vậy.\n[[NHỚ me]] Thích được gọi là Tí');
  assert.equal(v.entries[0].answer, 'Được, Z gọi vậy.');
  assert.equal(v.entries[0].saved, 'Thích được gọi là Tí');
  assert.equal(r.prompts.length, 1, 'không gọi thêm lượt AI');
  assert.match(r.prompts[0]!, /GHI NHỚ/);
  assert.match(r.prompts[0]!, /Không nhớ chuyện công ty/);
  assert.doesNotMatch(r.prompts[0]!, /chú thích/);
  // Câu sau được dùng điều vừa nhớ.
  await r.ask('Chào buổi sáng', 'Chào Tí.');
  assert.match(r.prompts[1]!, /- Thích được gọi là Tí/);
  v = await r.run('talk.undo', { id: v.entries[0].id });
  assert.equal(v.entries[0].saved, null);
  assert.equal((await r.memory.items()).filter((i) => i.state === 'on').length, 0);
  // Vừa hoàn tác thì không tự nhớ lại.
  v = await r.ask('Từ giờ gọi mình là Tí nhé', 'Ừ.\n[[NHỚ me]] Thích được gọi là Tí');
  assert.equal(v.entries[2].saved, undefined);

  v = await r.ask('Mình dị ứng tôm, gợi ý món tối', 'Canh rau.\n[[NHỚ me]] Dị ứng tôm');
  assert.equal(v.entries[3].ask, 'Dị ứng tôm');
  assert.equal((await r.memory.items()).filter((i) => i.state === 'on').length, 0);
  v = await r.run('talk.keep', { id: v.entries[3].id, accept: true });
  assert.equal(v.entries[3].saved, 'Dị ứng tôm');
  assert.equal(v.entries[3].ask, undefined);
  v = await r.run('talk.undo', { id: v.entries[3].id });
  assert.equal(v.entries[3].saved, null);
  v = await r.ask('Vợ mình thích hoa hồng, gợi ý quà', 'Một bó hoa.\n[[NHỚ me]] Vợ thích hoa hồng');
  v = await r.run('talk.keep', { id: v.entries[4].id, accept: false });
  assert.deepEqual([v.entries[4].ask, v.entries[4].saved], [undefined, undefined]);
});

test('nghiệm thu: 20 cuộc chat có bí mật giả trên PC, không chuỗi nào vào kho hay tệp Drive', async (t) => {
  const r = await rig(t);
  let sent = 0;
  for (const c of vectors.chats) {
    const before = r.prompts.length;
    try {
      const v = await r.ask(c.question, c.answer);
      assert.equal(v.entries.at(-1).saved, undefined, c.question);
      assert.equal(v.entries.at(-1).ask, undefined, c.question);
      assert.doesNotMatch(r.prompts.at(-1)!, /GHI NHỚ/, c.question);
      sent++;
    } catch (error) {
      assert.match(String(error), /không gửi cho AI/, c.question);
      assert.equal(r.prompts.length, before);
    }
  }
  assert.ok(sent > 0 && sent < 20, String(sent));
  await assert.rejects(r.run('talk.send'), /Chưa có lượt nào/);
  await r.ask('Viết hộ thư mời', 'Mời bạn tới dự.');
  assert.equal((await r.run('talk.send')).turns, 1);
  const saved = await r.everything();
  assert.match(saved, /Mời bạn tới dự/);
  for (const c of vectors.chats) assert.ok(!saved.includes(c.secret), c.question);
});

test('trang Trò chuyện: tiền bạc và mật khẩu không gửi, lỗi trả lại câu, dừng được', async (t) => {
  const r = await rig(t);
  for (const text of ['Hôm nay chi 50k cà phê', 'Tháng này chi tiêu sao?', 'mật khẩu wifi là hoa-sen-88']) await assert.rejects(r.run('talk.ask', { text }), /không gửi cho AI/);
  for (const text of ['', ' ', 'a'.repeat(4001)]) await assert.rejects(r.run('talk.ask', { text }));
  assert.equal(r.prompts.length, 0);
  r.reply.write = async () => { throw new Error('C:\\Users\\An\\secret'); };
  await r.run('talk.ask', { text: 'Câu mẫu' });
  let v = await r.settle();
  assert.deepEqual([v.entries.length, v.draft, v.problem], [0, 'Câu mẫu', 'AI trên PC chưa trả lời được.']);
  r.reply.write = (signal) => new Promise((_, reject) => signal.addEventListener('abort', () => reject(new Error('dừng')), { once: true }));
  await r.run('talk.ask', { text: 'Câu mẫu' });
  assert.equal((await r.run('talk.view')).pending, 'Câu mẫu');
  await assert.rejects(r.run('talk.ask', { text: 'Câu khác' }), /đang trả lời/);
  v = await r.run('talk.stop');
  assert.deepEqual([v.pending, v.draft, v.problem], [null, 'Câu mẫu', 'Đã dừng chờ AI.']);
  await r.settle();
  // Tắt trợ lý khi đang chờ: trả lại câu, không treo.
  await r.run('talk.ask', { text: 'Câu đang chờ' });
  const settings = await r.service.request('pc', 'settings');
  await r.service.request('pc', 'configure', { ...settings, enabled: false });
  await r.service.revoke();
  v = await r.run('talk.view');
  assert.deepEqual([v.pending, v.draft], [null, 'Câu đang chờ']);
  assert.match(v.problem, /AI trên PC (vừa bị tắt|đã dừng)/);
  assert.match(v.reason, /Bật Trợ lý/);
  await r.service.request('pc', 'configure', { ...(await r.service.request('pc', 'settings')), enabled: true });
  await r.settle();
  // Hai câu liền nhau: câu sau có câu trước đi kèm. Sau 12 giờ thì tự xóa.
  await r.ask('Kể chuyện con mèo', 'Mèo ngủ.');
  await r.ask('Rồi sao nữa', 'Mèo dậy.');
  assert.match(r.prompts.at(-1)!, /Mèo ngủ/);
  r.flags.now += 12 * HOUR + 1;
  assert.equal((await r.run('talk.view')).entries.length, 0);
  assert.deepEqual(await talkFeature.ui!.actions({ config: async () => ({}) } as never).run!({ op: 'talk.view' }), { offline: 'Bật nhận lệnh ở trang Điều khiển từ xa để trò chuyện với Z.' });
});

test('điện thoại hỏi AI trên PC: có báo thì mới nhận đề xuất ghi nhớ, dòng đề xuất không lọt vào câu trả lời', async (t) => {
  const r = await rig(t);
  r.reply.write = async () => 'Được.\n[[NHỚ me]] Thích được gọi là Tí';
  const ask = async (extra: Record<string, unknown>) => {
    const q = await r.service.request('phone:a', 'chat.ask', { text: 'Từ giờ gọi mình là Tí nhé', requestId: uid(), ...extra });
    for (let i = 0; i < 400; i++) {
      const v = await r.service.request('phone:a', 'chat.get', { id: q.id });
      if (!['queued', 'running'].includes(v.state)) return v;
      await delay(5);
    }
    return assert.fail('Chờ quá lâu');
  };
  const old = await ask({});
  assert.deepEqual([old.text, old.remember], ['Được.', undefined]);
  assert.doesNotMatch(r.prompts[0]!, /GHI NHỚ/);
  const fresh = await ask({ remember: true, memoryRules: '- Không nhớ chuyện công ty' });
  assert.deepEqual([fresh.text, fresh.remember], ['Được.', { kind: 'me', text: 'Thích được gọi là Tí', ask: false }]);
  assert.match(r.prompts[1]!, /Không nhớ chuyện công ty/);
  assert.equal((await r.memory.items()).length, 0, 'điện thoại tự lưu, PC không lưu thay');
});

test('tiếp chuyện qua lệnh có chữ ký: hai chiều, nhận một lần, bản cũ không quay lại, quá 12 giờ thì bỏ', async () => {
  const r = await memoryRig();
  const remote = await makeRig();
  (remote.agent as unknown as { options: { memory?: SharedMemory } }).options.memory = r.memory;
  const phone = new FakePhone(undefined, undefined, () => remote.clock.now);
  const { state, pending } = await remote.store.openPairing(remote.clock.now);
  await remote.agent.pair(phone.pairEnvelope(pending.token));
  const call = async (params: Record<string, unknown>) => {
    const reply = readReply((await remote.agent.command(phone.command('memory.sync', { params: { space: SPACE, ...params } }))).body, state.desk.publicKey);
    assert.equal(reply.ok, true, JSON.stringify(reply.error));
    return reply.result as any;
  };
  assert.deepEqual((await call({ op: 'hello' })).talk, { id: '', got: '', seen: '' });
  // Điện thoại sang PC.
  const first = talkOf('talk-dt-1', 'phone', T);
  assert.deepEqual(await call({ op: 'talk', talk: first, seen: '' }), { talk: null });
  assert.equal((await call({ op: 'hello' })).talk.got, first.id);
  assert.deepEqual((await r.memory.talks()).inbox, first);
  assert.equal(await r.memory.takeTalk('khac'), undefined);
  assert.deepEqual(await r.memory.takeTalk(first.id), first);
  assert.equal(await r.memory.takeTalk(first.id), undefined);
  assert.equal((await call({ op: 'hello' })).talk.seen, first.id);
  for (const talk of [first, talkOf('talk-cu-0', 'phone', T - 1), talkOf('talk-gia', 'desk', T + 5), { id: 'x' }]) await call({ op: 'talk', talk, seen: '' });
  assert.equal((await r.memory.talks()).inbox, undefined);
  // PC sang điện thoại, giữ tới khi điện thoại báo đã xem.
  await r.memory.sendTalk(first.turns);
  const id = (await call({ op: 'hello' })).talk.id;
  const got = (await call({ op: 'talk', seen: '' })).talk;
  assert.deepEqual([got.id, got.from, got.turns], [id, 'desk', first.turns]);
  assert.equal((await call({ op: 'talk', seen: id })).talk, null);
  assert.equal((await r.memory.talks()).sent, undefined);
  // Quá 12 giờ.
  await call({ op: 'talk', talk: talkOf('talk-dt-2', 'phone', T + 10), seen: '' });
  await r.memory.sendTalk(first.turns);
  r.flags.now = T + 12 * HOUR + 11;
  assert.deepEqual(await r.memory.talks(), {});
  await r.memory.sync();
  assert.doesNotMatch(await r.everything(), /Mời bạn/);
});

test('tiếp chuyện qua Drive khi máy kia đang tắt', async () => {
  const r = await memoryRig();
  assert.deepEqual(await r.memory.sendTalk(talkOf('x', 'desk', T).turns), { drive: true });
  const saved = JSON.parse(await readFile(fileOf(r.folder, 'desk'), 'utf8')) as Snapshot;
  assert.deepEqual(saved.talk?.turns, talkOf('x', 'desk', T).turns);
  const mine = talkOf('talk-dt-1', 'phone', T);
  await r.write('phone', { talk: mine });
  await r.memory.sync();
  assert.deepEqual((await r.memory.talks()).inbox, mine);
  await r.memory.takeTalk(mine.id);
  r.flags.now += 1000;
  await r.write('phone', { talk: mine });
  await r.memory.sync();
  assert.equal((await r.memory.talks()).inbox, undefined);
  // Phần chuyện sai dạng không chặn phần ghi nhớ.
  await r.write('phone', { talk: { id: 'x' } as never });
  await r.memory.sync();
  assert.equal(((await r.memory.control({ op: 'list' })) as { drive: { state: string } }).drive.state, 'ok');
});

test('trang Trò chuyện: hỏi, thấy điều vừa nhớ, hoàn tác, chuyển và nhận chuyện', async (t) => {
  const r = await rig(t);
  type Node = { tag: string; kids: (Node | string)[]; value: string; on: Record<string, (e?: unknown) => unknown>; [k: string]: unknown };
  const flat = (x: unknown): (Node | string)[] => (Array.isArray(x) ? x.flatMap(flat) : x === null || x === undefined || x === false ? [] : [x as Node]);
  const h = (tag: string, props: Record<string, unknown> | null, ...kids: unknown[]): Node => {
    const node: Node = { tag, kids: flat(kids), value: '', on: {} };
    node.append = (...more: unknown[]) => node.kids.push(...flat(more));
    node.replaceChildren = (...more: unknown[]) => (node.kids = flat(more));
    node.addEventListener = (name: string, run: () => unknown) => (node.on[name] = run);
    for (const [k, v] of Object.entries(props ?? {})) if (k.startsWith('on') && typeof v === 'function') node.on[k.slice(2)] = v as () => unknown;
    return node;
  };
  const textOf = (n: Node | string): string => (typeof n === 'string' ? n : n.kids.map(textOf).join(' '));
  const all = (n: Node | string): Node[] => (typeof n === 'string' ? [] : [n, ...n.kids.flatMap(all)]);
  const el = h('div', null);
  let render!: (el: Node, kit: unknown) => Promise<void>;
  let poll: () => Promise<void> = async () => {};
  const toasts: string[] = [];
  let current = true;
  new Function('ZDesk', 'setTimeout', 'setInterval', 'clearInterval', 'confirm', talkScript)(
    { panel: (_: string, run: typeof render) => (render = run) },
    (run: () => void) => setTimeout(run, 5),
    (run: typeof poll) => ((poll = run), 1),
    () => {},
    () => true,
  );
  await render(el, {
    h,
    card: () => { const body = h('div', null); return { el: h('section', null, body), body }; },
    button: (label: string, run: () => unknown) => h('button', { onclick: run }, label),
    message: (text: string) => h('p', null, text),
    toast: (text: string) => toasts.push(text),
    isCurrent: () => current,
    call: (_: string, body: Record<string, unknown>) => r.service.conversation!.control(String(body.op), body),
  });
  const press = async (label: string) => {
    const b = all(el).find((n) => n.tag === 'button' && textOf(n) === label);
    assert.ok(b, `không thấy nút ${label}`);
    await b.on.click!();
  };
  const until = async (what: RegExp) => {
    for (let i = 0; i < 300 && !what.test(textOf(el)); i++) await delay(5);
    assert.match(textOf(el), what);
  };
  const input = all(el).find((n) => n.tag === 'textarea')!;
  r.reply.write = async () => 'Được, Z gọi vậy.\n[[NHỚ me]] Thích được gọi là Tí';
  input.value = 'Từ giờ gọi mình là Tí nhé';
  await press('Gửi');
  assert.match(textOf(el), /Z đang trả lời…/);
  await until(/Đã nhớ: Thích được gọi là Tí/);
  assert.equal(input.value, '');
  await press('Hoàn tác');
  assert.match(textOf(el), /Đã bỏ điều vừa nhớ/);
  await press('Tiếp chuyện trên điện thoại');
  assert.match(toasts.at(-1)!, /Đã chuyển 1 lượt/);
  assert.match(textOf(el), /Đã để sẵn cho điện thoại/);
  await r.write('phone', { talk: talkOf('talk-dt-1', 'phone', T + 1) });
  await r.memory.sync();
  await poll();
  assert.match(textOf(el), /Tiếp chuyện từ điện thoại/);
  await press('Tiếp tục');
  assert.match(textOf(el), /Từ điện thoại · /);
  assert.doesNotMatch(textOf(el), /Bỏ qua/);
  r.reply.write = async () => 'Đã sửa.';
  input.value = 'Viết ngắn hơn';
  await input.on.keydown!({ key: 'Enter', preventDefault() {} });
  await until(/Đã sửa\./);
  assert.match(r.prompts.at(-1)!, /Mời bạn tới dự/, 'AI trên PC thấy chuyện từ điện thoại');
  await press('Xóa');
  assert.match(textOf(el), /Hỏi AI trên PC ngay tại đây/);
  assert.doesNotMatch(talkScript, /innerHTML/);
  current = false;
});
