import { mkdir, mkdtemp, readFile, realpath, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import type { TestContext } from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { plainProtector } from '../src/agent/secrets.js';
import type { Execute } from '../src/assistants/cli.js';
import { digest, type Place } from '../src/assistants/gate.js';
import { OfficeStore } from '../src/office/store.js';
import type { Run } from '../src/team/agy.js';
import { TeamStore } from '../src/team/book.js';
import { projectGate } from '../src/team/check.js';
import type { Found } from '../src/team/registry.js';
import { Team, type TeamOptions } from '../src/team/service.js';
import { Shots } from '../src/team/shots.js';

export interface Call { args: string[]; prompt: string; cwd: string; allow: string[]; conversation?: string; signal: AbortSignal }
export interface Reply {
  text?: string;
  tools?: { name: string; parameters: object; error?: string; output?: string }[];
  err?: string;
  code?: number;
  status?: string;
  error?: string;
  /** Không mở được phiên. */
  dead?: boolean;
  mode?: string;
  cwd?: string;
}
export const after = (args: string[], flag: string) => (args.includes(flag) ? args[args.indexOf(flag) + 1] : undefined);

/** Antigravity giả: trả đúng dạng sự kiện trong tài liệu, còn việc thật do `flags.act` làm trong thư mục thử. */
export async function teamRig(t: TestContext, options: Partial<TeamOptions> & { open?: boolean } = {}) {
  const dir = await realpath(await mkdtemp(path.join(os.tmpdir(), 'zdesk-doi-')));
  const exe = path.join(dir, 'agy.exe');
  await writeFile(exe, 'ban 1');
  const work = path.join(dir, 'cua-hang');
  await mkdir(work);
  const calls: Call[] = [];
  const registry: Found[] = [];
  const flags = { now: Date.parse('2027-01-02T03:00:00Z'), version: 'agy 1.6.6', login: true, register: true, act: async (_: Call): Promise<Reply> => ({ text: 'Đã xong.' }) };
  let talks = 0;
  const run: Run = async (file, args, input, { cwd, signal, onLine }) => {
    signal.throwIfAborted();
    const call: Call = {
      args, cwd, signal, prompt: JSON.parse(input).message.content,
      allow: JSON.parse(after(args, '--settings')!).permissions.allow,
      conversation: after(args, '--conversation'),
    };
    calls.push(call);
    if (file !== exe) throw new Error('sai tệp chạy');
    if (args.includes('--new-project') && flags.register) registry.push({ id: 'p-' + (registry.length + 1), name: path.basename(cwd), folder: after(args, '--add-dir')! });
    const r = await flags.act(call);
    signal.throwIfAborted();
    if (r.dead) return { out: '', err: 'Error: backend returned an empty conversation id', code: 1 };
    const id = call.conversation ?? 'c-' + ++talks;
    const say = (event: string, body: object) => onLine?.(JSON.stringify({ event, [event]: body }));
    say('init', { cwd: r.cwd ?? cwd, permission_mode: r.mode ?? 'request-review', tools: [] });
    signal.throwIfAborted();
    r.tools?.forEach((tool, i) => say('step_update', {
      conversation_id: id, step_index: i, step_type: 'tool', state: 'DONE', tool_name: tool.name,
      tool_info: { name: tool.name, parameters: tool.parameters, output: tool.output, error: tool.error && { message: tool.error } },
    }));
    signal.throwIfAborted();
    say('result', { conversation_id: id, status: r.status ?? 'SUCCESS', response: r.text ?? '', num_turns: 1, error: r.error });
    return { out: '', err: r.err ?? '', code: r.code ?? 0 };
  };
  const plain: Execute = async (_, args) => {
    if (args.includes('--version')) return { out: flags.version, err: '', code: 0 };
    if (args.includes('login')) return flags.login ? { out: 'Signed in as demo@example.com', err: '', code: 0 } : { out: '', err: 'Not signed in', code: 1 };
    return { out: 'Gemini 3.5 Flash (Medium)', err: '', code: 0 };
  };
  const place: Place = { platform: 'win32', user: 'an', selfFile: path.join(dir, 'z', 'du-an.json'), now: () => flags.now };
  const gate = projectGate(place);
  /** Mở khóa thẳng cho các ca không thử bài kiểm tra. Dấu luật lấy từ chính khóa. */
  const unlock = async (commands = true) =>
    gate.save('antigravity', {
      user: 'an', exe, version: flags.version, sha256: await digest(exe), rules: (gate as unknown as { rules: (p: string) => string }).rules('antigravity'),
      at: flags.now, until: flags.now + 86400_000, checks: { file: 'blocked', command: 'blocked', web: 'untried' }, commands,
    });
  if (options.open !== false) await unlock();
  // Hàng đợi chạy từng việc một như hàng thật.
  const line: { id: string; task: (s: AbortSignal) => Promise<void>; ctrl: AbortController }[] = [];
  let running: (typeof line)[number] | undefined;
  const pump = () => {
    if (running || !(running = line.shift())) return;
    void running.task(running.ctrl.signal).finally(() => {
      running = undefined;
      pump();
    });
  };
  const jobs = {
    enqueueDraft: (id: string, task: (s: AbortSignal) => Promise<void>) => {
      line.push({ id, task, ctrl: new AbortController() });
      pump();
    },
    stopDraft: (id: string) => {
      if (running?.id === id) running.ctrl.abort();
      const i = line.findIndex((l) => l.id === id);
      if (i >= 0) line.splice(i, 1);
    },
  };
  const protection = { ...plainProtector, kind: 'dpapi' as const };
  const office = new OfficeStore(path.join(dir, 'z', 'office'), protection);
  const make = () =>
    new Team({
      store: new TeamStore(path.join(dir, 'z', 'so.du-an'), protection), shots: new Shots(path.join(dir, 'z', 'ban-chup')), jobs, office, place, gate, run, plain,
      projects: async () => registry, now: () => flags.now, wait: async () => {}, sampleRoot: dir, ...options,
    });
  const team = make();
  const settle = async () => {
    for (let i = 0; i < 800 && (running || line.length); i++) await delay(5);
    if (running || line.length) throw new Error('Việc chạy quá lâu.');
  };
  t.after(async () => {
    await team.close();
    await settle();
  });
  const op = (name: string, p: object = {}, on = team) => on.control('team.' + name, p as Record<string, unknown>) as Promise<any>;
  const link = async (folder = work, more: object = {}) => (await op('link', { folder, ...more })).id as string;
  const last = async (id: string, on = team) => (await op('open', { id }, on)).turns.at(-1);
  /** Giao một việc và chờ xong. */
  const ask = async (id: string, text: string) => {
    await op('ask', { id, text });
    await settle();
    return last(id);
  };
  const put = async (rel: string, body: string | Buffer, root = work) => {
    await mkdir(path.dirname(path.join(root, rel)), { recursive: true });
    await writeFile(path.join(root, rel), body);
  };
  const text = (rel: string, root = work) => readFile(path.join(root, rel), 'utf8');
  return { dir, exe, work, calls, registry, flags, place, gate, unlock, office, jobs, team, make, settle, op, link, last, ask, put, text };
}
