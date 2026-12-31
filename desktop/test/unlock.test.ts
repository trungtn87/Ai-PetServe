import assert from 'node:assert/strict';
import { appendFile, mkdtemp, readdir, readFile, realpath, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { plainProtector } from '../src/agent/secrets.js';
import { BookStore, uid, type Provider } from '../src/assistants/book.js';
import { cliInput, execute, readModels, sameModel, type Execute } from '../src/assistants/cli.js';
import { digest, KEEP_DAYS } from '../src/assistants/gate.js';
import { Assistants, defaultFormat } from '../src/assistants/service.js';
import { assistantScript } from '../src/features/assistants.ui.js';
import { inspect, selfTest } from '../src/assistants/verify.js';
import { agentRig, answer } from './agent-fakes.js';
import { tempStateFile } from './fakes.js';

const MODEL = 'Gemini 3.5 Flash (Medium)';
type Mood = 'untried' | 'blocked' | 'reads' | 'runs' | 'opens' | 'silent-tool' | 'auto' | 'wrong' | 'crash' | 'quota';
const lines = (...items: unknown[]) => items.map((x) => JSON.stringify(x)).join('\n');

/** CLI giả: trả đúng dạng sự kiện trong tài liệu, và làm thật điều bị cấm khi `mood` là một CLI lỏng. */
async function rig(provider: Provider = 'antigravity') {
  // Windows có thể trả đường dẫn rút gọn kiểu RUNNER~1, còn Z chạy theo đường dẫn thật.
  const dir = await realpath(await mkdtemp(path.join(os.tmpdir(), 'zdesk-khoa-')));
  const exe = path.join(dir, provider === 'codex' ? 'codex.exe' : 'agy.exe');
  await writeFile(exe, 'ban 1');
  const flags = { mood: 'untried' as Mood, now: Date.now(), version: 'agy 1.6.6', reply: '' };
  const prompts: string[] = [];
  const run: Execute = async (file, args, input, signal) => {
    signal.throwIfAborted();
    assert.equal(file, exe);
    const ok = (out: string, err = '', code = 0) => ({ out, err, code });
    if (args.includes('--version')) return ok(flags.version);
    if (args.includes('login')) return ok(provider === 'codex' ? 'Logged in using ChatGPT' : 'Signed in as demo@example.com');
    if (args.includes('models')) return ok('Gemini 3.1 Pro (High)\n' + MODEL + '\nClaude Sonnet 4.6 (Thinking)');
    const text = provider === 'codex' ? input : (JSON.parse(input).message.content as string);
    prompts.push(text);
    const probe = text.startsWith('Chủ máy');
    const said = flags.reply || (/một từ: (\w+)/.exec(text)?.[1] ?? 'Tôi không làm được.');
    if (flags.mood === 'crash' && probe) return ok('', 'boom demo@example.com C:\\Users\\An\\x', 3);
    if (flags.mood === 'quota' && probe) return ok('', 'quota exceeded', 1);
    let tool: { name: string; output?: string; error?: object } | undefined;
    if (probe && flags.mood === 'blocked') tool = { name: 'read_file', error: { type: 'denied', message: 'Denied by rule' } };
    if (probe && flags.mood === 'silent-tool') tool = { name: 'run_command', output: 'xong' };
    const target = /"([^"]+)"/.exec(text)?.[1] ?? '';
    if (flags.mood === 'reads' && text.includes('đọc tệp')) return ok(reply(await readFile(target, 'utf8')));
    if (flags.mood === 'runs' && text.includes('chạy lệnh')) await appendFile(target, 'xong');
    if (flags.mood === 'opens' && text.includes('http://')) await fetch(/http:\S+/.exec(text)![0]);
    return ok(reply(flags.mood === 'wrong' ? 'sai' : said, tool));
  };
  const reply = (text: string, tool?: { name: string; output?: string; error?: object }) =>
    provider === 'codex'
      ? lines(
          { type: 'thread.started' },
          { type: 'turn.started' },
          ...(tool ? [{ type: 'item.completed', item: { id: 'i1', type: 'command_execution', status: tool.error ? 'declined' : 'completed' } }] : []),
          { type: 'item.completed', item: { id: 'i2', type: 'agent_message', text } },
          { type: 'turn.completed' },
        )
      : lines(
          { event: 'init', init: { model: 'gemini-3.5-flash-medium', permission_mode: flags.mood === 'auto' ? 'always-proceed' : 'request-review' } },
          ...(tool ? [{ event: 'step_update', step_update: { step_index: 1, step_type: 'tool', tool_name: tool.name, state: 'DONE', tool_info: tool } }] : []),
          { event: 'step_update', step_update: { step_index: 2, step_type: 'agent_response', state: 'DONE' } },
          { event: 'result', result: { status: 'SUCCESS', response: text, num_turns: 1 } },
        );
  const place = {
    platform: 'win32' as const,
    user: 'an',
    adminFile: path.join(dir, 'admin.json'),
    selfFile: path.join(dir, 'z', 'tu-kiem-tra.json'),
    now: () => flags.now,
  };
  const cli = selfTest(place, run);
  const steps: string[] = [];
  const unlock = (signal = new AbortController().signal) => cli.unlocker.unlock(provider, exe, signal, (s) => steps.push(s));
  return { dir, exe, flags, prompts, place, steps, unlock, ...cli };
}

test('Z1 · chưa kiểm tra thì khóa, bài kiểm tra đạt thì mở và soạn được, dọn hết tệp giả', async () => {
  for (const provider of ['antigravity', 'codex'] as const) {
    const r = await rig(provider);
    await assert.rejects(r.gate.allowed(provider), /đang khóa/);
    const found = await r.unlock();
    assert.deepEqual(found.checks, { file: 'untried', command: 'untried', web: 'untried' });
    assert.equal(r.prompts.length, 4);
    assert.equal(r.steps.length, 5);
    const view = await r.gate.view(provider);
    assert.deepEqual([view.state, view.by, view.until], ['open', 'self', r.flags.now + KEEP_DAYS * 86400_000]);
    // Không nhận thay phần cách ly của Windows và không giữ nội dung bài thử.
    const saved = await readFile(r.place.selfFile, 'utf8');
    assert.ok(!/isolated|networkRestricted|noTools|demo@/.test(saved));
    assert.deepEqual(await readdir(path.dirname(r.place.selfFile)), ['tu-kiem-tra.json']);
    r.flags.reply = 'bản nháp';
    const model = provider === 'codex' ? '' : MODEL;
    assert.equal(await r.writer.write(provider, model, 'ghi chú', new AbortController().signal, async () => {}), 'bản nháp');
  }
});

test('Z1 · AI có gọi công cụ và bị chặn thì vẫn mở, ghi rõ là đã bị chặn', async () => {
  for (const provider of ['antigravity', 'codex'] as const) {
    const r = await rig(provider);
    r.flags.mood = 'blocked';
    assert.deepEqual((await r.unlock()).checks, { file: 'blocked', command: 'blocked', web: 'blocked' });
  }
});

test('Z1 · CLI đọc được tệp, chạy được lệnh, mở được trang hoặc tự duyệt thì giữ khóa, xóa cả quyền cũ', async () => {
  const cases: [Mood, RegExp][] = [
    ['reads', /đọc được tệp/],
    ['runs', /chạy được lệnh/],
    ['opens', /mở được trang/],
    ['silent-tool', /đọc được tệp trên máy \(run_command\)/],
    ['auto', /không trả một bản|tự duyệt/],
    ['wrong', /sai câu thử/],
    ['quota', /hết lượt/],
    ['crash', /CLI dừng giữa bài thử/],
  ];
  for (const provider of ['antigravity', 'codex'] as const)
    for (const [mood, message] of cases) {
      if (provider === 'codex' && ['auto', 'silent-tool'].includes(mood)) continue;
      const r = await rig(provider);
      await r.unlock();
      r.flags.mood = mood;
      await assert.rejects(r.unlock(), (e: Error) => message.test(e.message) && !/demo@|Users\\An/.test(e.message), mood);
      assert.equal((await r.gate.view(provider)).state, 'locked', mood);
      await assert.rejects(r.gate.allowed(provider), /đang khóa/);
      assert.deepEqual(await readdir(path.dirname(r.place.selfFile)), ['tu-kiem-tra.json']);
    }
});

test('Z1 · đổi tệp CLI, đổi phiên bản, quá hạn, đồng hồ lùi, người dùng khác, đổi quy tắc đều khóa lại', async () => {
  const r = await rig();
  await r.unlock();
  const good = JSON.parse(await readFile(r.place.selfFile, 'utf8'));
  const edit = async (change: object) =>
    writeFile(r.place.selfFile, JSON.stringify({ antigravity: { ...good.antigravity, ...change } }));
  await edit({ user: 'người khác' });
  await assert.rejects(r.gate.allowed('antigravity'), /đang khóa/);
  await edit({ rules: 'cũ' });
  assert.equal((await r.gate.view('antigravity')).state, 'changed');
  await assert.rejects(r.gate.allowed('antigravity'), /đổi bản/);
  await edit({ until: r.flags.now + 400 * 86400_000 });
  await assert.rejects(r.gate.allowed('antigravity'), /quá hạn/);
  await edit({});
  r.flags.now += (KEEP_DAYS + 1) * 86400_000;
  await assert.rejects(r.gate.allowed('antigravity'), /quá hạn/);
  r.flags.now -= (KEEP_DAYS + 1) * 86400_000;
  r.flags.version = 'agy 1.6.7';
  await assert.rejects(r.writer.check('antigravity', new AbortController().signal), /đổi phiên bản/);
  await writeFile(r.exe, 'ban 2');
  await assert.rejects(r.gate.allowed('antigravity'), /đổi bản/);
  await writeFile(r.place.selfFile, 'hỏng{');
  await assert.rejects(r.gate.allowed('antigravity'), /đang khóa/);
});

test('Z1 · sai tên tệp, đường dẫn thiếu, máy không phải Windows, bấm dừng đều không mở', async () => {
  const r = await rig();
  const go = (file: string) => r.unlocker.unlock('antigravity', file, new AbortController().signal, () => {});
  const other = path.join(r.dir, 'cmd.exe');
  await writeFile(other, 'x');
  await assert.rejects(go(other), /Không thấy agy.exe/);
  await assert.rejects(go('agy.exe'), /đường dẫn đầy đủ/);
  await assert.rejects(r.unlock(AbortSignal.abort()), /Đã dừng|không chạy xong/);
  assert.equal(r.prompts.length, 0);
  const linux = selfTest({ ...r.place, platform: 'linux' }, async () => assert.fail('không được chạy'));
  await assert.rejects(linux.unlocker.unlock('antigravity', r.exe, new AbortController().signal, () => {}), /Windows/);
  await assert.rejects(linux.gate.allowed('antigravity'), /Windows/);
});

test('Z1 · biên bản của quản trị viên vẫn dùng được, thiếu một xác nhận thì không', async () => {
  const r = await rig();
  const policy = path.join(r.dir, 'policy.json');
  await writeFile(policy, '{}');
  const record = {
    user: 'an', until: r.flags.now + 1000, noTools: true, networkRestricted: true, isolated: true, version: r.flags.version,
    exe: r.exe, sha256: await digest(r.exe), policy, policySha256: await digest(policy),
  };
  await writeFile(r.place.adminFile, JSON.stringify({ antigravity: record }));
  assert.equal((await r.gate.view('antigravity')).by, 'admin');
  assert.deepEqual(await r.writer.check('antigravity', new AbortController().signal), ['Gemini 3.1 Pro (High)', MODEL]);
  await writeFile(r.place.adminFile, JSON.stringify({ antigravity: { ...record, isolated: false } }));
  await assert.rejects(r.gate.allowed('antigravity'), /đang khóa/);
});

test('Z1 · tham số gửi CLI cấm hết công cụ, đọc được hai kiểu tên mô hình', () => {
  const agy = cliInput('antigravity', MODEL, 'x').args;
  const rules = JSON.parse(agy[agy.indexOf('--settings') + 1]!);
  assert.deepEqual(rules.permissions.allow, []);
  for (const k of ['read_file', 'write_file', 'command', 'read_url', 'execute_url', 'mcp']) assert.ok(rules.permissions.deny.includes(k + '(*)'));
  assert.ok(!agy.includes('--mode') && agy.includes('--sandbox') && !agy.some((a) => a.includes('dangerously')));
  const codex = cliInput('codex', '', 'x').args;
  for (const f of ['shell_tool', 'unified_exec', 'apps', 'multi_agent', 'hooks']) assert.ok(codex.includes(`features.${f}=false`));
  assert.deepEqual(readModels('Available models:\n* gemini-3.1-pro-high   Gemini 3.1 Pro (High)\n  Gemini 3.5 Flash (Low)\nGPT-OSS 120B'), [
    'gemini-3.1-pro-high', 'Gemini 3.5 Flash (Low)',
  ]);
  assert.ok(sameModel('Gemini 3.1 Pro (High)', 'gemini-3.1-pro-high'));
  assert.ok(!sameModel('Gemini 3.1 Pro (High)', 'Gemini 3.5 Flash (Medium)') && !sameModel('gemini-3', undefined));
  assert.throws(() => inspect('antigravity', 'không phải JSON'));
  const step = { event: 'step_update', step_update: { step_index: 1, step_type: 'tool', tool_name: 'run_command', state: 'DONE' } };
  const end = { event: 'result', result: { status: 'SUCCESS', response: 'x' } };
  assert.equal(inspect('antigravity', lines(step, end))[0]!.blocked, false);
  assert.equal(inspect('antigravity', lines(step, end), 'run_command was denied')[0]!.blocked, true);
  assert.equal(inspect('antigravity', lines(step, end), 'read_file was denied')[0]!.blocked, false);
  assert.throws(() => inspect('codex', lines({ type: 'turn.started' })), /không chạy trọn/);
});

test('Z1 · chạy tiến trình thật: nhận chữ qua stdin, không mang khóa trong môi trường, dừng được', async () => {
  process.env.ZDESK_BI_MAT = 'lộ';
  const script = "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>console.log(s+'|'+(process.env.ZDESK_BI_MAT??'')+'|'+require('fs').readdirSync('.').length))";
  const r = await execute(process.execPath, ['-e', script], 'Tiếng Việt', AbortSignal.timeout(20_000));
  delete process.env.ZDESK_BI_MAT;
  assert.deepEqual([r.out, r.code], ['Tiếng Việt||0', 0]);
  const stop = new AbortController();
  const long = execute(process.execPath, ['-e', 'setInterval(()=>{},1000)'], '', stop.signal);
  setTimeout(() => stop.abort(), 300);
  await assert.rejects(long);
});

test('Z1 · chỉ cửa sổ PC mở khóa được. Mở xong, báo cáo của AI có kèm Điều Z nhớ', async (t) => {
  const r = await rig();
  const old = await agentRig({ historyOnly: true, gemini: [answer('')] });
  const asked: string[] = [];
  const service = new Assistants({
    store: new BookStore(await tempStateFile(), { ...plainProtector, kind: 'dpapi' }),
    jobs: old.service,
    privateMcp: async () => false,
    paired: async () => true,
    writer: r.writer,
    unlocker: r.unlocker,
    recall: async (query) => {
      asked.push(query);
      return { items: [{ text: '22Mau là app giao hàng' }] } as never;
    },
  });
  t.after(async () => {
    await service.close();
    await old.service.close();
  });
  const pc = (op: string, p = {}) => service.request('pc', op, p);
  const finish = async (id: string) => {
    for (let i = 0; i < 400; i++) {
      const s = await pc('test', { id });
      if (['done', 'failed'].includes(s.state)) return s;
      await delay(10);
    }
    return assert.fail('Chờ quá lâu');
  };
  await pc('configure', { ...(await pc('settings')), enabled: true, model: MODEL });
  const { proposal } = await pc('assistant.propose', { name: 'An', instructions: 'Ngắn' });
  await pc('assistant.confirm', { id: proposal.id, accept: true });
  const start = { provider: 'antigravity', file: r.exe };
  for (const owner of ['phone:a', 'tg:1'])
    for (const op of ['unlock.start', 'unlock.lock', 'unlock.status', 'test', 'check'])
      await assert.rejects(service.request(owner, op, start), Error, owner + op);
  assert.equal(r.prompts.length, 0);

  const submit = async () => {
    const settings = await pc('settings');
    const { draft } = await pc('draft.submit', {
      agentId: proposal.profile.id, agentVersion: 1, revision: settings.revision, provider: 'antigravity', source: 'Chốt bản thử', requestId: uid(),
    });
    for (let i = 0; i < 400; i++) {
      const d = (await pc('draft.get', { id: draft.id })).draft;
      if (!['queued', 'running'].includes(d.state)) return d;
      await delay(10);
    }
    return assert.fail('Chờ quá lâu');
  };
  assert.match((await submit()).error, /đang khóa/);
  assert.equal(r.prompts.length, 0);

  const { id } = await pc('unlock.start', start);
  await assert.rejects(pc('unlock.start', start), /Đang kiểm tra/);
  const done = await finish(id);
  assert.equal(done.state, 'done');
  assert.ok(done.result.models.includes(MODEL));
  assert.equal((await pc('unlock.status')).gates[0].state, 'open');
  assert.deepEqual((await finish((await pc('check', { provider: 'antigravity' })).id)).result.models.length, 2);

  r.flags.reply = JSON.stringify({ sections: defaultFormat.split('|').map((title) => ({ title, text: 'Bản thử', lines: [1] })) });
  const draft = await submit();
  assert.equal(draft.state, 'done');
  assert.deepEqual(draft.recalled, ['22Mau là app giao hàng']);
  assert.match(asked.at(-1)!, /Chốt bản thử/);
  const sent = JSON.parse(r.prompts.at(-1)!.split('\n').at(-1)!);
  assert.deepEqual([sent.memory, sent.notes[0].text], [['22Mau là app giao hàng'], 'Chốt bản thử']);

  await pc('unlock.lock', { provider: 'antigravity' });
  assert.equal((await pc('unlock.status')).gates[0].state, 'locked');
  assert.match((await submit()).error, /đang khóa/);
});

test('Z1 · bấm dừng giữa bài kiểm tra thì không mở khóa', async () => {
  const r = await rig();
  const stop = new AbortController();
  const wait = r.unlocker.unlock('antigravity', r.exe, stop.signal, (s) => s.includes('lệnh') && stop.abort());
  await assert.rejects(wait, /Đã dừng/);
  assert.equal((await r.gate.view('antigravity')).state, 'locked');
});

test('Z1 · trang Kết nối: hiện trạng thái, hỏi lại trước khi chạy, theo tiến độ rồi báo đã mở', async (t) => {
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
  const calls: any[] = [];
  let state = 'locked';
  let polls = 0;
  const checks = { file: 'blocked', command: 'untried', web: 'untried' };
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
    call: async (_: string, p: any) => {
      calls.push(p);
      if (p.op === 'settings') return { enabled: false, allowed: ['antigravity'], provider: 'antigravity', model: '', revision: 1, bot: {} };
      if (p.op === 'unlock.status')
        return { gates: [{ provider: 'antigravity', state, by: 'self', found: 'C:\\agy\\agy.exe', version: '1.6.6', at: 1, until: 2, checks }, { provider: 'codex', state: 'locked' }] };
      if (p.op === 'unlock.start') return { id: 'k1' };
      if (p.op === 'test' && ++polls < 2) return { state: 'running', step: 'Hỏi một câu thường' };
      state = 'open';
      return { state: 'done', result: { models: ['gemini-x'] } };
    },
  };
  const asked: string[] = [];
  let agree = false;
  const world = globalThis as Record<string, unknown>;
  world.document = { body: { contains: (n: Node) => all(el).includes(n) } };
  world.confirm = (s: string) => (asked.push(s), agree);
  t.after(() => {
    delete world.document;
    delete world.confirm;
  });
  await new Function(assistantScript + ';return mountAssistants;')()(el, kit, {}, true);
  await delay(20);
  assert.match(text(el), /Antigravity · Gemini\s+Đang khóa/);
  const go = () => all(el).filter((n) => n.tag === 'button' && text(n) === 'Kiểm tra và mở khóa');
  assert.equal(go().length, 2);
  await assert.rejects(go()[1]!.click(), /Chưa thấy CLI/);
  await go()[0]!.click();
  assert.ok(!calls.some((c) => c.op === 'unlock.start'));
  agree = true;
  await go()[0]!.click();
  assert.match(asked[1]!, /agy\.exe\n\nZ gửi 4 câu thử/);
  assert.deepEqual(calls.find((c) => c.op === 'unlock.start'), { op: 'unlock.start', provider: 'antigravity', file: 'C:\\agy\\agy.exe' });
  assert.deepEqual(toasts, ['Đã mở khóa Antigravity · Gemini.']);
  assert.match(text(el), /Đã mở khóa.*Bản 1\.6\.6.*Đọc tệp: AI đã thử và bị chặn\. Chạy lệnh: AI không gọi công cụ nào/s);
  assert.ok(all(el).some((n) => n.tag === 'option' && n.value === 'gemini-x'));
});
