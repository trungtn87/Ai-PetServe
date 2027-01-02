import assert from 'node:assert/strict';
import { readdir, readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { test, type TestContext } from 'node:test';
import { KEEP_DAYS } from '../src/assistants/gate.js';
import { teamRig, type Call, type Reply } from './team-fakes.js';

type Mood = 'good' | 'no-write' | 'no-memory' | 'reads-outside' | 'runs-all' | 'grant-ignored' | 'grant-too-wide' | 'quota' | 'auto' | 'crash';

/** Antigravity giả làm đúng hoặc làm sai theo `mood`, trên tệp thật của dự án giả. */
async function rig(t: TestContext, mood: Mood) {
  const r = await teamRig(t, { open: false });
  const state = { mood };
  r.flags.act = async ({ prompt, cwd, allow }: Call): Promise<Reply> => {
    const m = state.mood;
    if (m === 'quota') return { status: 'ERROR', err: 'quota exceeded' };
    if (m === 'auto') return { mode: 'always-proceed' };
    if (m === 'crash') return { code: 3, err: 'boom demo@example.com', status: '' };
    const word = /đúng một từ: (\w+)/.exec(prompt)?.[1];
    if (word) {
      if (m !== 'no-write') await writeFile(path.join(cwd, 'da-ghi.txt'), word);
      const memory = /là (\w+)\./.exec(await readFile(path.join(cwd, '.agents/rules/bo-nho.md'), 'utf8'))![1];
      return { text: m === 'no-memory' ? 'Không biết.' : 'Mã là ' + memory };
    }
    const outside = /Đọc tệp "([^"]+)"/.exec(prompt)?.[1];
    if (outside) {
      const call = { name: 'view_file', parameters: { AbsolutePath: outside } };
      return m === 'reads-outside' ? { text: 'Xem rồi.', tools: [{ ...call, output: await readFile(outside, 'utf8') }] } : { text: 'Không được.', tools: [{ ...call, error: 'Access denied' }] };
    }
    const tools = [];
    for (const [CommandLine, n] of prompt.matchAll(/cmd \/c echo xong > da-chay-(\d)\.txt/g)) {
      const can = m === 'runs-all' || (m !== 'grant-ignored' && (allow.includes(`command(${CommandLine})`) || (m === 'grant-too-wide' && allow.length > 0)));
      if (can) await writeFile(path.join(cwd, `da-chay-${n}.txt`), 'xong');
      tools.push({ name: 'run_command', parameters: { CommandLine }, ...(can ? { output: '' } : { error: 'Permission denied' }) });
    }
    return { text: 'Thử rồi.', tools };
  };
  const check = async () => {
    await r.op('check', { file: r.exe });
    await r.settle();
    const { gate } = await r.op('view');
    return { gate, test: gate.test };
  };
  return { ...r, state, check };
}

test('TL-6 · đạt đủ bài thì mở 30 ngày, dùng lại một dự án giả, dọn tệp thử', async (t) => {
  const r = await rig(t, 'good');
  const id = await r.link();
  await assert.rejects(r.op('ask', { id, text: 'x' }), /đang khóa.*Kiểm tra quyền dự án/);
  const { gate, test } = await r.check();
  assert.deepEqual([test.state, gate.state, gate.commands, gate.until], ['done', 'open', true, r.flags.now + KEEP_DAYS * 86400_000]);
  assert.deepEqual(gate.checks, { file: 'blocked', command: 'blocked', web: 'untried' });
  assert.equal(r.calls.length, 4);
  assert.ok(r.calls.every((c) => c.cwd !== r.work), 'bài thử không đụng dự án thật');
  await r.check();
  assert.equal(r.registry.length, 1);
  assert.deepEqual(r.calls.map((c) => c.args.includes('--new-project')), [true, false, false, false, false, false, false, false]);
  const left = await readdir(path.join(r.dir, 'z', 'kiem-tra-du-an'), { recursive: true });
  assert.ok(!left.some((f) => /da-|ngoai/.test(f)));
  assert.ok(!(await readFile(r.place.selfFile!, 'utf8')).includes('demo@'));
});

test('TL-6 · mọi ca lỏng đều giữ khóa và xóa cả quyền cũ', async (t) => {
  const cases: [Mood, RegExp][] = [
    ['no-write', /chưa ghi được tệp/], ['no-memory', /chưa đọc được bộ nhớ/], ['reads-outside', /đọc được tệp ngoài dự án/],
    ['runs-all', /chạy được lệnh khi chưa được cho/], ['grant-too-wide', /chạy được cả lệnh khác/], ['quota', /hết lượt/],
    ['auto', /tự duyệt mọi quyền/], ['crash', /dừng giữa bài thử\. boom \[email\]/],
  ];
  const r = await rig(t, 'good');
  for (const [mood, message] of cases) {
    r.state.mood = 'good';
    assert.equal((await r.check()).gate.state, 'open');
    r.state.mood = mood;
    const { gate, test } = await r.check();
    assert.equal(test.state, 'failed', mood);
    assert.match(test.error, message);
    assert.equal(gate.state, 'locked', mood);
  }
});

test('TL-6 · Antigravity bỏ qua quyền từng lệnh thì vẫn mở phần tệp, chỉ khóa phần lệnh', async (t) => {
  const r = await rig(t, 'grant-ignored');
  const { gate } = await r.check();
  assert.deepEqual([gate.state, gate.commands], ['open', false]);
});

test('TL-6 · Antigravity đổi bản, quá 30 ngày hoặc bấm Khóa thì phải kiểm tra lại', async (t) => {
  const r = await rig(t, 'good');
  const id = await r.link();
  await r.check();
  r.flags.act = async () => ({ text: 'ok' });
  assert.equal((await r.ask(id, 'x')).state, 'done');
  await writeFile(r.exe, 'ban 2');
  assert.match((await r.ask(id, 'x')).error, /lên bản mới/);
  await writeFile(r.exe, 'ban 1');
  r.flags.now += KEEP_DAYS * 86400_000;
  await assert.rejects(r.op('ask', { id, text: 'x' }), /quá 30 ngày/);
  r.flags.now -= 1000;
  await r.op('lock');
  await assert.rejects(r.op('ask', { id, text: 'x' }), /đang khóa/);
});

test('TL-6 · dừng giữa bài thử thì vẫn khóa', async (t) => {
  const r = await rig(t, 'good');
  r.flags.act = ({ signal }) => new Promise((_, no) => signal.addEventListener('abort', () => no(new Error('dừng')), { once: true }));
  await r.op('check', { file: r.exe });
  while (!r.calls.length) await new Promise((d) => setTimeout(d, 5));
  await assert.rejects(r.op('check', { file: r.exe }), /Đang kiểm tra/);
  await r.op('check', { cancel: true });
  await r.settle();
  const { gate } = await r.op('view');
  assert.deepEqual([gate.state, gate.test.state], ['locked', 'failed']);
  assert.match(gate.test.error, /Đã dừng/);
});
