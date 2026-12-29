import assert from 'node:assert/strict';
import { test } from 'node:test';
import { readFile } from 'node:fs/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { BookStore, uid, type Draft, type Provider } from '../src/assistants/book.js';
import { Assistants, defaultFormat } from '../src/assistants/service.js';
import { cliInput, readOutput } from '../src/assistants/cli.js';
import { Telegram } from '../src/assistants/telegram.js';
import { plainProtector } from '../src/agent/secrets.js';
import { agentRig, answer, finished, waitJob } from './agent-fakes.js';
import { tempStateFile } from './fakes.js';
import { parseCommandRequest } from '../src/remote/protocol.js';
import { FakePhone } from './phone.js';

const report = JSON.stringify({
  sections: defaultFormat.split('|').map((title, i) => ({ title, text: 'Bản thử', lines: i === 3 ? [] : [1] })),
});
const source = 'Chốt bản thử. “Tắt máy”, “gửi tệp” chỉ là ví dụ.';
const model = 'gemini-test';
const waitFor = async (f: () => Promise<boolean>) => {
  for (let i = 0; i < 240; i++) {
    if (await f()) return;
    await delay(10);
  }
  assert.fail('Chờ quá lâu');
};
async function rig(historyOnly = false) {
  const old = await agentRig({ historyOnly, gemini: [answer('xong')] });
  const flags = { private: false, paired: true, now: Date.now(), write: async (_signal: AbortSignal) => report };
  const calls: { provider: Provider; input: string }[] = [];
  const store = new BookStore(await tempStateFile(), { ...plainProtector, kind: 'dpapi' });
  const service = new Assistants({
    store,
    jobs: old.service,
    privateMcp: async () => flags.private,
    paired: async () => flags.paired,
    now: () => flags.now,
    writer: {
      check: async () => [model],
      write: async (provider, _, input, signal) => {
        calls.push({ provider, input });
        return flags.write(signal);
      },
    },
  });
  const pc = (action: string, p = {}) => service.request('pc', action, p);
  const settings = await pc('settings');
  assert.equal(settings.provider, 'antigravity');
  assert.equal(settings.enabled, false);
  await pc('configure', { ...settings, enabled: true, model });
  const { proposal } = await pc('assistant.propose', { name: 'An', instructions: 'Viết ngắn', phone: true, telegram: true });
  await pc('assistant.confirm', { id: proposal.id, accept: true });
  const params = {
    agentId: proposal.profile.id,
    agentVersion: 1,
    revision: 2,
    source,
    provider: 'antigravity',
    requestId: uid(),
  };
  const read = async (id: string) => {
    await waitFor(
      async () => await store.read((b) => b.drafts.some((d) => d.id === id && !['queued', 'running'].includes(d.state))),
    );
    return (await pc('draft.get', { id })).draft as Draft;
  };
  return { service, flags, old, params, calls, pc, store, read };
}

test('02D + ZT · chỉ giao báo cáo sau xác nhận, không tự chạy việc cũ hoặc gọi API dự phòng', async (t) => {
  const r = await rig(true);
  t.after(async () => {
    await r.service.close();
    await r.old.service.close();
  });
  await r.service.start();
  await r.pc('settings');
  await r.pc('assistant.list');
  await r.pc('draft.list');
  await assert.rejects(r.old.service.submit({ source: 'desk', text: source }), /tạm tắt/);
  assert.equal(r.calls.length, 0);

  const { draft } = await r.pc('draft.submit', r.params);
  assert.equal((await r.read(draft.id)).state, 'done');
  await r.pc('draft.submit', r.params);
  await r.service.start();
  await r.pc('draft.get', { id: draft.id });
  assert.equal(r.calls.length, 1);
  assert.deepEqual(await r.old.service.list(), []);
  for (const client of [r.old.gemini, r.old.lite, r.old.claude]) assert.equal(client.requests.length, 0);
});

test('ZT-1 · chọn AI ở PC, lưu lại qua lần mở mới, không tự chuyển qua API', async () => {
  const r = await rig();
  const config = await r.pc('settings');
  await r.pc('configure', { ...config, provider: 'codex', allowed: ['codex'] });
  const reopened = new BookStore(r.store.file, { ...plainProtector, kind: 'dpapi' });
  assert.equal(await reopened.read((b) => b.settings.provider), 'codex');
  await assert.rejects(r.pc('draft.submit', r.params), /đã đổi/);
  await assert.rejects(r.service.request('phone:a', 'configure', config));
  await r.pc('draft.submit', { ...r.params, provider: 'codex', revision: 3 });
  assert.equal((await r.read('B1')).state, 'done');
  assert.equal(r.calls[0]?.provider, 'codex');
  assert.equal(r.old.gemini.requests.length, 0);
  const saved = await readFile(r.store.file, 'utf8');
  assert.ok(!saved.includes('Viết ngắn') && !saved.includes('Bản thử'));
});

test('ZT-1,3 · dạy sau xác nhận, không ghi đè hồ sơ, chặn tên trùng và bản cũ', async () => {
  const r = await rig();
  const teach = { id: r.params.agentId, version: 1, teach: 'Vướng mắc lên đầu' };
  const a = await r.pc('assistant.propose', teach);
  const b = await r.pc('assistant.propose', teach);
  assert.equal((await r.pc('assistant.list')).profiles[0].version, 1);
  await r.pc('assistant.confirm', { id: a.proposal.id, accept: true });
  await assert.rejects(r.pc('assistant.confirm', { id: b.proposal.id, accept: true }), /đã đổi/);
  const p = await r.pc('assistant.propose', { name: 'an', instructions: 'Gọn' });
  await assert.rejects(r.pc('assistant.confirm', { id: p.proposal.id, accept: true }), /đã có/);
  const versions = (await r.pc('assistant.history', { id: teach.id })).profiles;
  assert.equal(versions.length, 2);
  assert.match(versions[1].instructions, /Vướng mắc/);
  assert.doesNotMatch(versions[0].instructions, /Vướng mắc/);
  await assert.rejects(r.pc('draft.submit', r.params), /đã đổi/);
});

test('ZT-3 · chống trùng, góp ý không dạy, duyệt chỉ một lần và tách sổ cũ', async () => {
  const r = await rig();
  const submit = () => r.pc('draft.submit', r.params);
  const [a, b] = await Promise.all([submit(), submit()]);
  assert.equal(a.draft.id, b.draft.id);
  const first = await r.read('B1');
  assert.match(first.result!, /Chưa xác định/);
  assert.equal(r.calls.length, 1);
  await r.pc('draft.revise', { ...r.params, id: 'B1', version: 1, requestId: uid(), feedback: 'Gọn hơn' });
  assert.equal((await r.read('B2')).version, 2);
  assert.equal((await r.read('B1')).review, 'replaced');
  assert.match(r.calls[1]!.input, /Gọn hơn/);
  assert.equal((await r.pc('assistant.list')).profiles[0].instructions, 'Viết ngắn');
  const decide = (id: string, version: number) => r.pc('draft.review', { id, version, decision: 'approved' });
  await assert.rejects(decide('B1', 1));
  await assert.rejects(decide('B2', 1));
  await decide('B2', 2);
  await assert.rejects(decide('B2', 2));
  assert.equal((await r.old.service.list()).length, 0);
  assert.equal(r.old.runnerCalls.length, 0);
  assert.ok(!JSON.stringify(r.old.logs).includes('Chốt'));
  await r.pc('draft.delete', { id: 'B2', version: 2 });
  await assert.rejects(submit(), /Không tìm/);
  assert.equal((await r.pc('draft.list')).drafts.length, 0);
});

test('ZT-2 · chặn MCP riêng tư, kết quả sai dòng, không lộ thông tin lỗi hoặc thử API', async () => {
  const r = await rig();
  r.flags.private = true;
  await r.pc('draft.submit', r.params);
  assert.match((await r.read('B1')).error!, /riêng tư/);
  assert.equal(r.calls.length, 0);
  r.flags.private = false;
  r.flags.write = async () => report.replace('[1]', '[2]');
  await r.pc('draft.submit', { ...r.params, requestId: uid() });
  assert.equal((await r.read('B2')).state, 'failed');
  r.flags.write = async () => {
    throw new Error('bí mật giả');
  };
  await r.pc('draft.submit', { ...r.params, requestId: uid() });
  assert.doesNotMatch((await r.read('B3')).error!, /bí mật/);
  assert.equal(r.old.gemini.requests.length + r.old.claude.requests.length, 0);
});

test('ZT-3 · một hàng đợi D2 và trợ lý, chờ xem không chặn việc sau', async () => {
  const r = await rig();
  let release!: (s: string) => void;
  r.flags.write = () =>
    new Promise((resolve) => {
      release = resolve;
    });
  await r.pc('draft.submit', r.params);
  await waitFor(async () => !!release);
  const job = await r.old.service.submit({ source: 'desk', text: 'việc cũ' });
  assert.equal((await r.old.service.get(job.id)).state, 'queued');
  release(report);
  assert.equal((await waitJob(r.old, job.id, finished)).state, 'done');
  assert.equal((await r.read('B1')).review, 'pending');
});

test('ZT-4 · chỉ đúng thiết bị thấy việc, mất ghép hoặc đổi AI khi chạy thì chặn kết quả muộn', async () => {
  const r = await rig();
  let release!: (s: string) => void;
  let signal!: AbortSignal;
  r.flags.write = async (s) => {
    signal = s;
    return new Promise((resolve) => {
      release = resolve;
    });
  };
  await r.service.request('phone:a', 'draft.submit', r.params);
  await waitFor(async () => !!release);
  assert.deepEqual((await r.service.request('phone:b', 'draft.list')).drafts, []);
  await assert.rejects(r.service.request('phone:b', 'draft.get', { id: 'B1' }));
  await assert.rejects(r.service.request('phone:b', 'draft.cancel', { id: 'B1', version: 1 }));
  r.flags.paired = false;
  await r.service.revoke();
  assert.equal(signal.aborted, true);
  release(report);
  assert.equal((await r.read('B1')).state, 'cancelled');
  assert.equal((await r.read('B1')).result, undefined);
});

test('ZT-2 · dữ liệu qua stdin, từ chối sự kiện công cụ hoặc thiếu kết quả', () => {
  const agy = cliInput('antigravity', model, source);
  assert.equal(JSON.parse(agy.input).message.content, source);
  assert.ok(!agy.args.includes(source));
  assert.ok(agy.args.includes('--disable-slash-commands'));
  const init = { event: 'init', init: { model, permission_mode: 'request-review' } };
  const end = { event: 'result', result: { status: 'SUCCESS', response: report, num_turns: 1 } };
  const stream = (...messages: unknown[]) => messages.map((x) => JSON.stringify(x)).join('\n');
  assert.equal(readOutput('antigravity', model, stream(init, end)), report);
  assert.throws(() =>
    readOutput('antigravity', model, stream(init, { event: 'step_update', step_update: { step_type: 'tool' } }, end)),
  );
  assert.throws(() => readOutput('antigravity', 'gemini-other', stream(init, end)));
  assert.throws(() => readOutput('antigravity', model, stream(init)));
  const codex = cliInput('codex', '', source);
  assert.ok(codex.args.includes('read-only') && codex.args.includes('--ephemeral'));
  assert.equal(codex.input, source);
  const start = { type: 'turn.started' },
    done = { type: 'turn.completed' };
  const msg = { type: 'item.completed', item: { type: 'agent_message', text: report } };
  assert.equal(readOutput('codex', '', stream(start, msg, done)), report);
  assert.throws(() =>
    readOutput('codex', '', stream(start, { type: 'item.started', item: { type: 'command_execution' } }, msg, done)),
  );
});

test('ZT-4 · giao thức chỉ nhận lệnh cho điện thoại, chặn cấu hình và thao tác bot', () => {
  for (const action of [
    'assistant.capabilities',
    'assistant.list',
    'assistant.propose',
    'assistant.confirm',
    'draft.get',
    'draft.submit',
    'draft.cancel',
    'draft.list',
    'draft.revise',
    'draft.review',
    'job.submit',
    'job.status',
  ]) {
    const payload = new FakePhone().command(action).payload;
    assert.equal(parseCommandRequest(JSON.parse(Buffer.from(payload, 'base64url').toString())).action, action);
  }
  for (const action of ['configure', 'bot.connect', 'draft.copy', 'draft.delete', 'assistant.delete']) {
    const payload = new FakePhone().command(action).payload;
    assert.throws(() => parseCommandRequest(JSON.parse(Buffer.from(payload, 'base64url').toString())));
  }
});

test('ZT-5 · Telegram giả, ghép một lần, chặn nhóm, sai người, nút cũ, không lẫn PC', async () => {
  const r = await rig();
  const sent: any[] = [];
  const bot = new Telegram(r.service, async (_, method, p) => {
    if (method === 'sendMessage') sent.push(p);
    return true;
  });
  await r.store.update((b) => {
    b.bot = { botId: 11, token: 'fake', code: '123456', expires: r.flags.now + 300000, buttons: [] };
  });
  const message = {
    chat: { type: 'private', id: 22 },
    from: { id: 22, username: 'demo' },
    date: Math.floor(r.flags.now / 1000),
  };
  let seq = 0;
  const send = (text: string, extra = {}) => bot.receive({ update_id: ++seq, message: { ...message, text, ...extra } }, 11);
  const press = (data: string) =>
    bot.receive(
      {
        update_id: ++seq,
        callback_query: { id: 'test', data, from: message.from, message: { ...message, from: { id: 11 } } },
      },
      11,
    );
  await send('/start 123456', { chat: { id: 22, type: 'group' } });
  await send('/start 123456', { forward_origin: {} });
  assert.equal(sent.length, 0);
  await send('/start 123456');
  const owner = await r.store.read((b) => b.bot.candidate?.owner);
  assert.ok(owner);
  await bot.control('bot.confirm', { owner });
  await send('/giao An: sai', { from: { id: 23 } });
  await send('An ơi, viết báo cáo');
  assert.equal(r.calls.length, 0);
  const button = () => sent.at(-1).reply_markup.inline_keyboard[0][0].callback_data;
  const key = button();
  await press(key);
  await press(key);
  assert.equal((await r.read('B1')).state, 'done');
  assert.equal(r.calls.length, 1);
  assert.equal(r.old.runnerCalls.length, 0);
  await send('/giao An: việc cũ');
  r.flags.now += 601000;
  await press(button());
  assert.equal(r.calls.length, 1);
  await r.pc('draft.submit', r.params);
  await assert.rejects(r.service.request(owner, 'draft.get', { id: 'B2' }));
  await send('/viec B1');
  const review = button();
  await bot.control('bot.disconnect', { remove: true });
  await press(review);
  assert.equal((await r.read('B1')).review, 'pending');
  assert.ok(!(await r.store.read((b) => b.bot.token)));
  assert.ok(!JSON.stringify(await r.pc('settings')).includes('fake'));
});

test('ZT-1 · gợi ý hồ sơ không tự cấp quyền, MCP riêng chặn cả gợi ý', async () => {
  const r = await rig();
  r.flags.write = async () =>
    JSON.stringify({ name: 'Vy', role: 'Thư ký', instructions: 'Ngắn', format: 'A|B', telegram: true });
  const p = { description: 'Tuyển Vy làm thư ký', provider: 'antigravity', revision: 2 };
  let result: any;
  const run = async () => {
    const { id } = await r.pc('suggest', p);
    await waitFor(async () => {
      result = await r.pc('suggestion', { id });
      return ['done', 'failed'].includes(result.state);
    });
  };
  await run();
  assert.equal(result.profile.name, 'Vy');
  assert.equal(result.profile.telegram, undefined);
  assert.equal((await r.pc('assistant.list')).profiles.length, 1);
  r.flags.private = true;
  await run();
  assert.match(result.error, /riêng tư/);
  assert.equal(r.calls.length, 1);
});

test('ZT-3 · cấu hình đổi khi đang xếp hàng dừng cả lượt cũ, khởi động lại không phát lại', async () => {
  const r = await rig();
  let release!: (value: string) => void;
  r.flags.write = async () =>
    new Promise((resolve) => {
      release = resolve;
    });
  await r.pc('draft.submit', r.params);
  await waitFor(async () => !!release);
  await r.pc('draft.submit', { ...r.params, requestId: uid() });
  const config = await r.pc('settings');
  await r.pc('configure', { ...config, provider: 'codex' });
  release(report);
  assert.equal((await r.read('B1')).state, 'cancelled');
  assert.equal((await r.read('B2')).state, 'cancelled');
  await r.old.service.close();
  await r.store.update((b) => {
    b.drafts[0]!.state = 'running';
    b.drafts[1]!.state = 'queued';
  });
  await r.service.start();
  assert.equal((await r.read('B2')).state, 'interrupted');
  assert.equal((await r.read('B1')).state, 'interrupted');
  assert.equal(r.calls.length, 1);
});

test('ZT-3 · chỉ bản duyệt mới thay bản đã chốt, không vượt trần 5 bản', async () => {
  const r = await rig();
  await r.pc('draft.submit', r.params);
  await r.read('B1');
  await r.pc('draft.review', { id: 'B1', version: 1, decision: 'approved' });
  const revise = (n: number) =>
    r.pc('draft.revise', { ...r.params, id: 'B' + n, version: n, feedback: 'Ngắn hơn', requestId: uid() });
  for (let i = 1; i < 5; i++) {
    await revise(i);
    assert.equal((await r.read('B' + (i + 1))).version, i + 1);
  }
  assert.equal((await r.read('B1')).review, 'approved');
  await assert.rejects(revise(5), /5 bản/);
  await r.pc('draft.review', { id: 'B5', version: 5, decision: 'approved' });
  assert.equal((await r.read('B1')).review, 'replaced');
});

test('ZT-4 · ký thật với hai điện thoại giả, chặn giả mạo, tách kênh và giữ job.status cũ', async (t) => {
  const { startRemote } = await import('../src/remote/commands.js');
  const { StateStore } = await import('../src/remote/state.js');
  const { loadConfig } = await import('../src/config.js');
  const { writeFile } = await import('node:fs/promises');
  const { readReply } = await import('./phone.js');
  const file = await tempStateFile();
  await writeFile(file, JSON.stringify({ servers: {}, remote: { listen: '127.0.0.1', noticeAuto: false } }));
  const config = await loadConfig(file);
  const remote = { ...config.remote!, port: 0, noticePort: 0 };
  const state = new StateStore(remote.stateFile);
  const runtime = await startRemote(remote, { out: () => {}, err: () => {} }, { config: async () => config });
  t.after(() => runtime.close());
  const post = async (path: string, body: object) => {
    const res = await fetch(runtime.url + '/v1/' + path, { method: 'POST', body: JSON.stringify(body) });
    return readReply((await res.json()) as never, (await state.load()).desk.publicKey);
  };
  const a = new FakePhone(),
    b = new FakePhone();
  for (const phone of [a, b]) {
    const { pending } = await state.openPairing(Date.now());
    assert.ok((await post('pair', phone.pairEnvelope(pending.token))).ok);
  }
  const ctl = runtime.assistants!;
  const settings = await ctl.control({ op: 'settings' });
  await ctl.control({ ...settings, op: 'configure', enabled: true, model: '' });
  const command = (phone: FakePhone, op: string, params = {}) => post('command', phone.command(op, { params }));
  const envelope = a.command('assistant.list');
  assert.equal((await post('command', envelope)).ok, true);
  assert.equal((await post('command', envelope)).error?.code, 'REPLAY');
  assert.equal((await post('command', a.command('assistant.list', {}, b.sign))).error?.code, 'BAD_SIGNATURE');
  const add = await command(a, 'assistant.propose', { name: 'An', instructions: 'Gọn' });
  const proposal = (add.result as any).proposal;
  assert.equal((await command(b, 'assistant.confirm', { id: proposal.id, accept: true })).ok, false);
  assert.ok((await command(a, 'assistant.confirm', { id: proposal.id, accept: true })).ok);
  const profile = (await command(a, 'assistant.list')).result as any;
  const receipt = await command(a, 'draft.submit', {
    agentId: profile.profiles[0].id,
    agentVersion: 1,
    revision: profile.revision,
    provider: 'antigravity',
    source,
    requestId: uid(),
  });
  assert.ok(receipt.ok);
  assert.equal((await command(b, 'draft.get', { id: 'B1' })).error?.code, 'JOB_NOT_FOUND');
  assert.equal(((await command(a, 'job.status')).result as any).job, null);
  await state.removeDevice(a.deviceId);
  assert.equal((await command(a, 'draft.list')).error?.code, 'UNKNOWN_DEVICE');
});
