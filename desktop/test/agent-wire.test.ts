import assert from 'node:assert/strict';
import { mkdtemp } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { ClaudeClient, claudeId } from '../src/agent/claude.js';
import { GeminiClient, SKIP_SIGNATURE } from '../src/agent/gemini.js';
import { ModelError, type FetchLike, type Turn } from '../src/agent/types.js';
import { AgentService } from '../src/agent/service.js';
import { JobStore } from '../src/agent/jobs.js';
import { jobRoutes } from '../src/remote/commands.js';
import { callJobs, ControlUnavailable, startControl } from '../src/remote/control.js';
import { agentRig, answer, call, finished, waiting, waitJob } from './agent-fakes.js';
import { makeRig, type Rig } from './fakes.js';
import { FakePhone, readReply } from './phone.js';

function fakeFetch(status: number, body: unknown, seen: { url: string; headers: Record<string, string>; body?: string }[] = []): FetchLike {
  return async (url, init) => {
    seen.push({ url, headers: init.headers, body: init.body });
    return { status, text: async () => JSON.stringify(body) };
  };
}

const tools = [{ name: 'desk_info', description: 'Xem máy', schema: { type: 'object', properties: {} } }];

test('Gemini: gửi khai báo công cụ, đọc lượt gọi, bỏ phần suy nghĩ; lỗi 429 thì chuyển model, 401 thì dừng', async () => {
  const seen: { url: string; headers: Record<string, string>; body?: string }[] = [];
  const reply = {
    candidates: [{ content: { role: 'model', parts: [
      { text: 'suy nghĩ', thought: true },
      { text: 'Để xem.' },
      { functionCall: { name: 'desk_info', args: {} }, thoughtSignature: 'sig-goc' },
    ] } }],
  };
  const client = new GeminiClient('gemini-3.6-flash', 'k-gemini', fakeFetch(200, reply, seen));
  const out = await client.send({ system: 'hệ thống', turns: [{ role: 'user', text: 'Máy tên gì?' }], tools });
  assert.equal(out.text, 'Để xem.');
  assert.equal(out.calls[0]!.name, 'desk_info');
  assert.match(out.calls[0]!.id, /^zd_/);
  assert.equal(seen[0]!.headers['x-goog-api-key'], 'k-gemini');
  assert.ok(!seen[0]!.url.includes('k-gemini'), 'khóa không nằm trên địa chỉ');
  const body = JSON.parse(seen[0]!.body!);
  assert.equal(body.tools[0].functionDeclarations[0].name, 'desk_info');
  assert.equal(body.systemInstruction.parts[0].text, 'hệ thống');

  // Lượt của chính model này gửi lại nguyên vẹn (giữ chữ ký); lượt của model khác dùng chữ ký thay thế.
  const turns: Turn[] = [
    { role: 'user', text: 'Máy tên gì?' },
    { role: 'assistant', text: out.text, calls: out.calls, vendor: 'gemini', model: 'gemini-3.6-flash', raw: out.raw },
    { role: 'tool', results: [{ callId: out.calls[0]!.id, name: 'desk_info', output: 'Máy thử', isError: false }] },
  ];
  const same = client.buildBody({ system: '', turns, tools });
  assert.equal((same.contents as { parts: { thoughtSignature?: string }[] }[])[1]!.parts[2]!.thoughtSignature, 'sig-goc');
  const lite = new GeminiClient('gemini-3.5-flash-lite', 'k', fakeFetch(200, reply));
  const other = lite.buildBody({ system: '', turns, tools }) as { contents: { parts: Record<string, unknown>[] }[] };
  const callPart = other.contents[1]!.parts.find((p) => p.functionCall)!;
  assert.equal(callPart.thoughtSignature, SKIP_SIGNATURE);
  assert.equal((callPart.functionCall as { id?: string }).id, undefined, 'mã Z Desk tự đặt không gửi cho Gemini');
  assert.deepEqual(other.contents[2]!.parts[0], { functionResponse: { name: 'desk_info', response: { output: 'Máy thử' } } });

  await assert.rejects(new GeminiClient('m', 'k', fakeFetch(429, { error: { message: 'quota' } })).send({ system: '', turns, tools }), (e: ModelError) => e.kind === 'fallback' && e.code === 'RATE_LIMITED');
  await assert.rejects(new GeminiClient('m', 'k', fakeFetch(401, {})).send({ system: '', turns, tools }), (e: ModelError) => e.kind === 'stop' && e.code === 'BAD_KEY');
  await assert.rejects(new GeminiClient('m', 'k', fakeFetch(200, { candidates: [{ finishReason: 'SAFETY' }] })).send({ system: '', turns, tools }), (e: ModelError) => e.kind === 'fallback');
  await assert.rejects(new GeminiClient('m', 'k', fakeFetch(404, {})).send({ system: '', turns, tools }), (e: ModelError) => e.status === 404 && e.kind === 'fallback');
  await assert.rejects(new GeminiClient('m', 'k', async () => { throw new Error('mất mạng'); }).send({ system: '', turns, tools }), (e: ModelError) => e.code === 'NETWORK' && e.kind === 'stop');
  const disconnected: FetchLike = async () => ({ status: 200, text: async () => { throw new Error('mất mạng giữa chừng'); } });
  await assert.rejects(new GeminiClient('m', 'k', disconnected).send({ system: '', turns, tools }), (e: ModelError) => e.code === 'NETWORK' && e.kind === 'stop');
});

test('Claude: tool_use và tool_result đúng dạng, gửi lại nội dung gốc, nhận lượt của Gemini; từ chối thì dừng', async () => {
  const seen: { url: string; headers: Record<string, string>; body?: string }[] = [];
  const raw = [{ type: 'thinking', thinking: '', signature: 'abc' }, { type: 'tool_use', id: 'toolu_1', name: 'desk_info', input: {} }];
  const client = new ClaudeClient('claude-haiku-5-5', 'k-claude', fakeFetch(200, { content: raw, stop_reason: 'tool_use' }, seen));
  const out = await client.send({ system: 'hệ thống', turns: [{ role: 'user', text: 'Máy?' }], tools });
  assert.deepEqual(out.calls, [{ id: 'toolu_1', name: 'desk_info', args: {} }]);
  assert.equal(seen[0]!.headers['x-api-key'], 'k-claude');
  assert.equal(seen[0]!.headers['anthropic-version'], '2023-06-01');
  const sent = JSON.parse(seen[0]!.body!);
  assert.equal(sent.model, 'claude-haiku-5-5');
  assert.equal(sent.tools[0].input_schema.type, 'object');
  assert.equal(sent.temperature, undefined);
  assert.equal(sent.thinking, undefined);

  const turns: Turn[] = [
    { role: 'user', text: 'Máy?' },
    { role: 'assistant', text: '', calls: [{ id: 'zd_g1.x', name: 'desk_info', args: {} }], vendor: 'gemini', model: 'gemini-3.6-flash', raw: [] },
    { role: 'tool', results: [{ callId: 'zd_g1.x', name: 'desk_info', output: 'Máy thử', isError: false }] },
    { role: 'assistant', text: '', calls: out.calls, vendor: 'claude', model: 'claude-haiku-5-5', raw },
    { role: 'tool', results: [{ callId: 'toolu_1', name: 'desk_info', output: '', isError: true }] },
  ];
  const body = client.buildBody({ system: '', turns, tools }) as { messages: { role: string; content: Record<string, unknown>[] }[] };
  assert.deepEqual(body.messages[1]!.content, [{ type: 'tool_use', id: 'zd_g1_x', name: 'desk_info', input: {} }]);
  assert.equal(body.messages[2]!.content[0]!.tool_use_id, 'zd_g1_x');
  assert.deepEqual(body.messages[3]!.content, raw, 'khối suy nghĩ gửi lại nguyên vẹn');
  assert.equal(body.messages[4]!.content[0]!.is_error, true);
  assert.equal(claudeId('a.b/c'), 'a_b_c');

  assert.throws(() => client.parse({ content: [raw[0]] }), (e: ModelError) => e.code === 'EMPTY' && e.kind === 'stop');

  await assert.rejects(new ClaudeClient('m', 'k', fakeFetch(200, { content: [], stop_reason: 'refusal' })).send({ system: '', turns, tools }), (e: ModelError) => e.code === 'REFUSED' && e.kind === 'stop');
  await assert.rejects(new ClaudeClient('m', 'k', fakeFetch(529, {})).send({ system: '', turns, tools }), (e: ModelError) => e.kind === 'fallback');
});

async function paired(rig: Rig): Promise<{ phone: FakePhone; deskKey: string }> {
  const phone = new FakePhone(undefined, undefined, () => rig.clock.now);
  const { state, pending } = await rig.store.openPairing(rig.clock.now);
  await rig.agent.pair(phone.pairEnvelope(pending.token));
  return { phone, deskKey: state.desk.publicKey };
}

test('02D signed phone requests stop before loading keys, MCP or model HTTP', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-paused-'));
  const seen: string[] = [];
  const jobs = new AgentService({
    deskName: 'PC', store: new JobStore(path.join(dir, 'history.json')),
    load: async () => { seen.push('load'); throw Error('unexpected setup'); },
    builtins: () => { seen.push('tools'); return []; },
    fetchFn: async url => { seen.push(url); throw Error('unexpected HTTP'); },
  });
  await jobs.start();
  const rig = await makeRig({ jobs });
  rig.clock.now = Date.now();
  const { phone, deskKey } = await paired(rig);
  const send = async (envelope: unknown) => readReply((await rig.agent.command(envelope)).body, deskKey);
  const envelope = phone.command('job.submit', { params: { text: 'Mẫu', requestId: 'req-phone-0001' } });
  assert.equal((await send(envelope)).error?.code, 'JOBS_OFF');
  assert.equal((await send(envelope)).error?.code, 'REPLAY');
  assert.equal((await send(phone.command('job.decide', { params: { jobId:'job_1', approvalId:'ap_1', approve:true } }))).error?.code, 'JOBS_OFF');
  assert.deepEqual(await jobs.list(), []);
  assert.deepEqual(seen, []);
  await jobs.close();
});

test('hàng giả cô lập, điện thoại giao việc, xem, duyệt và dừng qua lệnh có chữ ký; lệnh lạ, giả và gửi lại bị từ chối', async () => {
  const jobs = await agentRig({ gemini: [call('desk_power_shutdown'), answer('Đã hẹn tắt máy.'), call('desk_power_sleep')] });
  const rig = await makeRig({ jobs: jobs.service });
  rig.clock.now = Date.now();
  const { phone, deskKey } = await paired(rig);
  const send = async (envelope: unknown) => readReply((await rig.agent.command(envelope)).body, deskKey);

  const submit = phone.command('job.submit', { params: { text: 'Tắt máy giúp mình', requestId: 'req-phone-0001' } });
  const first = await send(submit);
  assert.equal(first.ok, true, JSON.stringify(first.error));
  const jobId = (first.result as { job: { id: string } }).job.id;
  assert.equal((await send(submit)).error?.code, 'REPLAY');
  // Gửi lại cùng requestId bằng lệnh mới (mất mạng giữa chừng) thì trả lại đúng việc cũ.
  const again = await send(phone.command('job.submit', { params: { text: 'Tắt máy giúp mình', requestId: 'req-phone-0001' } }));
  assert.equal((again.result as { job: { id: string } }).job.id, jobId);

  await waitJob(jobs, jobId, waiting);
  const status = await send(phone.command('job.status', { params: {} }));
  const view = (status.result as { job: { id: string; state: string; approval: { id: string; title: string } } }).job;
  assert.equal(view.id, jobId);
  assert.equal(view.state, 'waiting');
  assert.equal(view.approval.title, 'Tắt máy');

  const stranger = new FakePhone(undefined, undefined, () => rig.clock.now);
  assert.equal((await send(stranger.command('job.decide', { params: { jobId, approvalId: view.approval.id, approve: true } }))).error?.code, 'UNKNOWN_DEVICE');
  assert.equal((await send(phone.command('job.decide', { params: { jobId, approvalId: view.approval.id, approve: true } }, stranger.sign))).error?.code, 'BAD_SIGNATURE');
  assert.equal(jobs.runnerCalls.length, 0, 'lệnh giả không duyệt được');

  const other = await paired(rig);
  for (const action of ['job.status', 'job.decide', 'job.cancel']) {
    const denied = await send(other.phone.command(action, { params: { jobId, approvalId: view.approval.id, approve: true } }));
    assert.equal(denied.error?.code, 'JOB_NOT_FOUND', action);
    assert.equal(denied.result, undefined);
  }
  assert.equal((await jobs.service.get(jobId)).state, 'waiting');
  assert.equal(jobs.runnerCalls.length, 0);

  const decided = await send(phone.command('job.decide', { params: { jobId, approvalId: view.approval.id, approve: true } }));
  assert.equal(decided.ok, true, JSON.stringify(decided.error));
  assert.equal((decided.result as { job: { approval: unknown } }).job.approval, null);
  const done = await waitJob(jobs, jobId, finished);
  assert.equal(done.state, 'done');
  assert.deepEqual(jobs.runnerCalls.map((c) => c.args[0]), ['/s']);

  assert.equal((await send(phone.command('job.submit', { params: { text: '', requestId: 'req-phone-0002' } }))).error?.code, 'BAD_REQUEST');
  assert.equal((await send(phone.command('job.status', { params: { jobId: 'job_khongco' } }))).error?.code, 'JOB_NOT_FOUND');
  assert.equal((await send(phone.command('job.status', { params: 'x' }))).error?.code, 'BAD_REQUEST');

  const second = await send(phone.command('job.submit', { params: { text: 'Cho máy ngủ', requestId: 'req-phone-0003' } }));
  const secondId = (second.result as { job: { id: string } }).job.id;
  await waitJob(jobs, secondId, waiting);
  const cancelled = await send(phone.command('job.cancel', { params: { jobId: secondId } }));
  assert.equal((cancelled.result as { job: { state: string } }).job.state, 'cancelled');

  const plain = await makeRig();
  const p2 = await paired(plain);
  const off = readReply((await plain.agent.command(p2.phone.command('job.status', { params: {} }))).body, p2.deskKey);
  assert.equal(off.error?.code, 'JOBS_OFF');
});

test('cửa sổ Z Desk gọi hàng việc qua cổng điều khiển có mã bí mật', async () => {
  const jobs = await agentRig({ gemini: [answer('Chào bạn.')] });
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-control-'));
  const stateFile = path.join(dir, 'state.json');
  await assert.rejects(callJobs(stateFile, 'list'), ControlUnavailable);
  const control = await startControl(stateFile, () => {}, jobRoutes(jobs.service));
  try {
    const submitted = (await callJobs(stateFile, 'submit', { text: 'Chào' })) as { job: { id: string } };
    await waitJob(jobs, submitted.job.id, finished);
    const listed = (await callJobs(stateFile, 'list')) as { jobs: { id: string; result: string }[]; claudeUsed: number };
    assert.equal(listed.jobs[0]!.result, 'Chào bạn.');
    assert.equal(listed.claudeUsed, 0);
    await assert.rejects(callJobs(stateFile, 'get', { jobId: 'job_khongco' }), /Không tìm thấy việc/);
    await assert.rejects(callJobs(stateFile, 'xoa'), ControlUnavailable);
    const port = (JSON.parse(await (await import('node:fs/promises')).readFile(path.join(dir, 'zdesk.serve.json'), 'utf8')) as { port: number }).port;
    const res = await fetch(`http://127.0.0.1:${port}/jobs/list`, { method: 'POST', headers: { 'x-zdesk-control': 'sai' } });
    assert.equal(res.status, 403);
  } finally {
    await control.close();
  }
});
