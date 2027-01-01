import assert from 'node:assert/strict';
import { mkdtemp, readdir, utimes, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { plainProtector } from '../src/agent/secrets.js';
import { BookStore } from '../src/assistants/book.js';
import { fail } from '../src/assistants/report.js';
import { Assistants } from '../src/assistants/service.js';
import { Telegram } from '../src/assistants/telegram.js';
import { assistantScript } from '../src/features/assistants.ui.js';
import { dispatch } from '../src/office/dispatch.js';
import { newOffice, updateOffice } from '../src/office/model.js';
import { OfficeStore } from '../src/office/store.js';

test('Chạy chắc · bot bị báo đang dùng nơi khác thì chờ rồi tự nhận tin lại', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-409-'));
  const store = new BookStore(path.join(dir, 'assistants'), { ...plainProtector, kind: 'dpapi' as const });
  const service = new Assistants({
    store, jobs: { enqueueDraft: () => {}, stopDraft: () => {} },
    paired: async () => false, privateMcp: async () => false, now: Date.now,
  });
  await store.update((b) => {
    b.settings.enabled = true;
    b.bot = { buttons: [], name: 'demo_bot', token: 'TOKEN-GIA', botId: 11,
      pair: { user: 22, chat: 22, name: 'Chủ máy', check: '000000', owner: 'tg:demo' } };
  });
  let polls = 0;
  const seen: string[] = [];
  const bot: Telegram = new Telegram(service, async (_, method, __, signal) => {
    assert.equal(method, 'getUpdates');
    polls++;
    if (polls > 1) seen.push(bot.status);
    if (polls < 3) return fail('Bot đang được nơi khác dùng. Z vẫn tự thử lại. Nếu báo mãi, tắt nơi đang dùng bot này.');
    if (polls === 3) return [];
    return new Promise((resolve) => signal.addEventListener('abort', () => resolve([]), { once: true }));
  }, undefined, { retry: 5, busy: 5 });
  await bot.start();
  try {
    for (let i = 0; i < 200 && polls < 4; i++) await new Promise((resolve) => setTimeout(resolve, 10));
    assert.equal(polls, 4);
    assert.match(seen[0]!, /nơi khác dùng/);
    assert.equal(bot.status, '');
  } finally {
    await bot.close();
  }
});

test('Chạy chắc · /giao nhận đúng người ở đầu câu và không coi tên việc là tên người', () => {
  const data = newOffice();
  const project = data.projects[0]!;
  const add = (name: string, role: string) => updateOffice(data, {
    kind: 'member', projectId: project.id, revision: data.revision, name, role, instructions: '', skills: [],
  });
  add('Khôi', 'Kho');
  add('Khôi Nguyên', 'Kho');
  const person = (name: string) => project.members.find((m) => m.name === name)!.id;
  let message = 0;
  const give = (body: string) => dispatch(data, { projectId: project.id, botId: 1, chat: -1, message: ++message, body }) as { error?: string; member?: string };
  const last = () => project.tasks.at(-1)!;

  // Nội dung hợp vai người khác, nhưng câu gọi đích danh Khôi.
  assert.equal(give('Khôi viết bài giới thiệu món mới').member, 'Khôi');
  assert.equal(last().memberId, person('Khôi'));
  assert.equal(give('Khôi Nguyên kiểm kho').member, 'Khôi Nguyên');
  assert.equal(give('Khôi: kiểm kho').member, 'Khôi');
  assert.equal(last().detail, 'kiểm kho');

  const before = project.tasks.length;
  const result = give('Viết bài: giới thiệu món mới');
  assert.equal(result.error, undefined);
  assert.equal(project.tasks.length, before + 1);
  assert.equal(last().detail, 'Viết bài: giới thiệu món mới');

  // Một chữ hoặc tên có ở dự án khác vẫn bị từ chối, không lưu nhầm.
  assert.match(give('Khoi2: kiểm kho').error!, /Chưa xác định/);
  updateOffice(data, { kind: 'member', projectId: data.projects[1]!.id, revision: data.revision, name: 'Bảo Trân', role: 'Kho', instructions: '', skills: [] });
  assert.match(give('Bảo Trân: kiểm kho').error!, /Chưa xác định/);
  assert.equal(project.tasks.length, before + 1);
});

test('Chạy chắc · khóa sổ còn sót sau khi PC tắt đột ngột được tự dọn, khóa đang dùng thì giữ', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-khoa-so-'));
  const file = path.join(dir, 'office');
  const store = new OfficeStore(file, plainProtector);
  const key = (await store.view()).projects[0]!.id;
  const note = (revision: number) => ({ kind: 'note', title: 'Ghi chú mẫu', body: 'Nội dung mẫu', projectId: key, revision });
  await writeFile(file + '.lock', '');
  const old = new Date(Date.now() - 86_400_000);
  await utimes(file + '.lock', old, old);
  const started = Date.now();
  await store.save(note(0));
  assert.ok(Date.now() - started < 4000);
  assert.deepEqual((await readdir(dir)).filter((name) => name.includes('.lock')), []);

  await writeFile(file + '.lock', '');
  await assert.rejects(store.save(note(1)), /đang được ghi/);
  assert.deepEqual((await readdir(dir)).filter((name) => name.includes('.lock')), ['office.lock']);
});

test('Chạy chắc · nút Kiểm tra ghép luôn nói rõ đang ở bước nào', async (t) => {
  type Node = Record<string, any> & { kids: (Node | string)[] };
  const flat = (x: unknown): (Node | string)[] => (Array.isArray(x) ? x.flatMap(flat) : x === null || x === undefined || x === false ? [] : [x as Node]);
  const h = (tag: string, props: Record<string, unknown> | null, ...kids: unknown[]): Node => {
    const node: Node = { tag, ...props, value: props?.value ?? '', kids: flat(kids) };
    node.append = (...more: unknown[]) => node.kids.push(...flat(more));
    node.prepend = (...more: unknown[]) => node.kids.unshift(...flat(more));
    node.replaceChildren = (...more: unknown[]) => (node.kids = flat(more));
    node.setAttribute = (k: string, v: string) => (node[k] = v);
    Object.defineProperty(node, 'children', { get: () => node.kids });
    Object.defineProperty(node, 'textContent', { set: (v: string) => (node.kids = [v]) });
    return node;
  };
  const text = (n: Node | string): string => (typeof n === 'string' ? n : n.kids.map(text).join(' '));
  const all = (n: Node | string): Node[] => (typeof n === 'string' ? [] : [n, ...n.kids.flatMap(all)]);
  const el = h('div', null);
  const toasts: string[] = [];
  let bot: Record<string, unknown> = { saved: true };
  const kit = {
    h,
    button: (label: string, click: () => Promise<void>) => h('button', { click }, label),
    message: (s: string) => h('p', null, s),
    badge: (s: string) => h('span', null, s),
    card: () => {
      const body = h('div', null);
      return { el: body, body };
    },
    toast: (s: string) => toasts.push(s),
    when: String,
    call: async (_: string, p: any) => p.op === 'settings'
      ? { enabled: true, allowed: ['antigravity'], provider: 'antigravity', model: '', revision: 1, bot }
      : p.op === 'unlock.status' ? { gates: [] } : [],
  };
  const world = globalThis as Record<string, unknown>;
  world.document = { body: { contains: () => true } };
  t.after(() => { delete world.document; });
  await new Function(assistantScript + ';return mountAssistants;')()(el, kit, {}, true);
  const press = async (label: string) => {
    const found = all(el).filter((n) => n.tag === 'button' && text(n) === label).at(-1);
    assert.ok(found, label);
    await found.click();
  };
  await press('Kết nối');
  await press('Kiểm tra ghép');
  assert.match(toasts.at(-1)!, /Chưa có mã ghép hoặc mã đã hết hạn/);
  bot = { saved: true, code: '123456', expires: Date.now() + 60_000 };
  await press('Kiểm tra ghép');
  assert.match(toasts.at(-1)!, /Nhắn \/start 123456/);
  bot = { ...bot, candidate: { check: '1', name: 'Chủ máy', user: 2, owner: 'tg:demo' } };
  await press('Kiểm tra ghép');
  assert.match(toasts.at(-1)!, /Đối chiếu rồi bấm Cho phép/);
});
