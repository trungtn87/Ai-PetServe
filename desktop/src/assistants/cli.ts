import { spawn } from 'node:child_process';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import type { Provider } from './book.js';
import { CLI_FAILED, type Allowed } from './gate.js';
import { fail } from './report.js';

export interface Writer {
  check(provider: Provider, signal: AbortSignal): Promise<string[]>;
  write(
    provider: Provider,
    model: string,
    input: string,
    signal: AbortSignal,
    beforeSend: () => Promise<void>,
  ): Promise<string>;
}
export interface Ran { out: string; err: string; code: number | null }
export type Execute = (exe: string, args: string[], input: string, signal: AbortSignal) => Promise<Ran>;

const badOutput = 'CLI không trả một bản hoàn chỉnh hoặc đã yêu cầu công cụ. Không lưu kết quả.';
const login = 'Chưa xác nhận được tài khoản. Đăng nhập CLI bằng Google hoặc ChatGPT trên PC.';

export interface Launch {
  cwd: string;
  env: NodeJS.ProcessEnv;
  signal: AbortSignal;
  /** Trần chữ nhận về, tính theo byte. */
  limit: number;
  /** Nhận từng dòng ngay khi có. Khi dùng thì không giữ lại stdout. */
  onLine?: (line: string) => void;
}
const system32 = () => path.join(process.env.SystemRoot ?? 'C:\\Windows', 'System32');

/** Chạy một CLI không qua shell. Dừng là dừng cả tiến trình con. */
export function launch(exe: string, args: string[], input: string, { cwd, env, signal, limit, onLine }: Launch): Promise<Ran> {
  return new Promise<Ran>((resolve, reject) => {
    signal.throwIfAborted();
    const child = spawn(exe, args, { cwd, env, shell: false, windowsHide: true, stdio: 'pipe' });
    let out = '',
      err = '',
      rest = '',
      size = 0,
      stopped = false;
    const stop = () => {
      if (stopped) return;
      stopped = true;
      if (!child.pid) return;
      const killer = spawn(path.join(system32(), 'taskkill.exe'), ['/PID', String(child.pid), '/T', '/F'], {
        windowsHide: true,
        stdio: 'ignore',
        timeout: 4000,
      });
      killer.on('error', () => child.kill());
      killer.on('exit', () => {
        if (child.exitCode === null) child.kill();
      });
    };
    signal.addEventListener('abort', stop, { once: true });
    for (const stream of [child.stdout, child.stderr]) {
      stream.setEncoding('utf8').on('data', (s: string) => {
        if (stopped) return;
        size += Buffer.byteLength(s);
        if (stream === child.stderr) err += s;
        else if (!onLine) out += s;
        else {
          const lines = (rest + s).split(/\r?\n/);
          rest = lines.pop()!;
          for (const line of lines) if (line.trim()) onLine(line);
        }
        if (size > limit) stop();
      });
    }
    child.on('error', () => reject(new Error(CLI_FAILED)));
    child.once('close', (code) => {
      signal.removeEventListener('abort', stop);
      if (stopped || signal.aborted) return reject(new Error(badOutput));
      if (rest.trim()) onLine?.(rest);
      resolve({ code, out: out.trim(), err: err.trim() });
    });
    child.stdin.on('error', () => {});
    child.stdin.end(input, 'utf8');
  });
}

export const execute: Execute = async (exe, args, input, signal) => {
  const cwd = await mkdtemp(path.join(tmpdir(), 'zdesk-'));
  try {
    const env: NodeJS.ProcessEnv = { TEMP: cwd, TMP: cwd, PATH: system32() };
    for (const key of ['SystemRoot', 'USERPROFILE', 'APPDATA', 'LOCALAPPDATA', 'USERNAME', 'ProgramData']) {
      if (process.env[key]) env[key] = process.env[key];
    }
    return await launch(exe, args, input, { cwd, env, signal, limit: 512 * 1024 });
  } finally {
    await rm(cwd, { recursive: true, force: true }).catch(() => {});
  }
};

/** Quy tắc gửi kèm mỗi lượt của Antigravity. Luật cấm của CLI thắng mọi luật cho phép có sẵn trên máy. */
const antigravityRules = JSON.stringify({
  agentMode: '',
  toolPermission: 'request-review',
  allowNonWorkspaceAccess: false,
  permissions: {
    allow: [],
    ask: [],
    deny: ['read_file(*)', 'write_file(*)', 'read_url(*)', 'execute_url(*)', 'command(*)', 'unsandboxed(*)', 'mcp(*)'],
  },
});
/** Codex: tắt hẳn phần chạy lệnh, ứng dụng nối thêm, trợ lý phụ và lệnh tự chạy. */
const codexOff = ['shell_tool', 'unified_exec', 'apps', 'multi_agent', 'hooks'].flatMap((f) => ['-c', `features.${f}=false`]);

export function cliInput(provider: Provider, model: string, prompt: string) {
  if (provider === 'codex')
    return {
      args: [
        'exec',
        '--ephemeral',
        '--skip-git-repo-check',
        '--ignore-user-config',
        '--ignore-rules',
        '--sandbox',
        'read-only',
        '--json',
        '-c',
        'forced_login_method="chatgpt"',
        '-c',
        'web_search="disabled"',
        ...codexOff,
        '-',
      ],
      input: prompt,
    };
  return {
    args: [
      '--no-server',
      '--sandbox',
      '--settings',
      antigravityRules,
      '--disable-slash-commands',
      '--model',
      model,
      '--input-format',
      'stream-json',
      '--output-format',
      'stream-json',
    ],
    input: JSON.stringify({ event: 'user', message: { content: prompt } }) + '\n',
  };
}

/** Tên hiện trong danh sách và tên CLI báo lại có thể khác kiểu viết: "Gemini 3.1 Pro (High)" và "gemini-3.1-pro-high". */
const slug = (name: unknown) => String(name ?? '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
export function sameModel(asked: string, reported: unknown) {
  const a = slug(asked), b = slug(reported);
  return Boolean(a && b) && (a === b || a.startsWith(b + '-') || b.startsWith(a + '-'));
}
export const geminiName = /^gemini[- ][a-z0-9][a-z0-9 .()+-]{0,78}$/i;
/** `agy models` in mỗi dòng một mô hình, có bản in tên hiển thị, có bản in mã. */
export function readModels(out: string) {
  const names = out.split(/\r?\n/).map((line) => line.replace(/^[\s*•>-]+/, '').split(/\s{2,}|\t/)[0]!.trim());
  return [...new Set(names.map((n) => /^gemini-\S+/i.exec(n)?.[0] ?? n).filter((n) => geminiName.test(n)))];
}

export function readOutput(provider: Provider, model: string, out: string) {
  let answer: string | undefined;
  let started = false,
    done = false;
  for (const line of out.trim().split(/\r?\n/)) {
    let item;
    try {
      item = JSON.parse(line);
    } catch {
      return fail(badOutput);
    }
    if (!item || done) return fail(badOutput);
    if (provider === 'antigravity') {
      if (
        item.event === 'init' &&
        !started &&
        sameModel(model, item.init?.model) &&
        item.init?.permission_mode === 'request-review'
      ) {
        started = true;
      } else if (
        started &&
        item.event === 'step_update' &&
        ['user_input', 'checkpoint', 'agent_response'].includes(item.step_update?.step_type) &&
        !item.step_update?.tool_name
      )
        continue;
      else if (
        started &&
        item.event === 'result' &&
        item.result?.status === 'SUCCESS' &&
        !item.result.error &&
        item.result.num_turns === 1
      ) {
        answer = item.result.response;
        done = true;
      } else return fail(badOutput);
    } else {
      if (item.type === 'thread.started' && !started) continue;
      if (item.type === 'turn.started' && !started) started = true;
      else if (started && item.type === 'turn.completed') done = true;
      else if (
        started &&
        ['item.started', 'item.completed'].includes(item.type) &&
        ['agent_message', 'reasoning'].includes(item.item?.type)
      ) {
        if (item.type === 'item.completed' && item.item.type === 'agent_message') answer = item.item.text;
      } else return fail(badOutput);
    }
  }
  if (!done || typeof answer !== 'string' || !answer.trim()) return fail(badOutput);
  return answer;
}

/** Phiên bản, tài khoản và mô hình của đúng tệp đã được phép. */
export async function prepare(run: Execute, provider: Provider, exe: string, signal: AbortSignal) {
  const v = await run(exe, ['--version'], '', signal);
  if (v.code !== 0 || !v.out) return fail(CLI_FAILED);
  const google = provider === 'antigravity';
  const status = await run(exe, google ? ['--no-server', 'login', '--status'] : ['login', 'status'], '', signal);
  const text = status.out + ' ' + status.err;
  if (
    status.code !== 0 ||
    /api[ _-]?key|not (?:signed|logged) in/i.test(text) ||
    !(google ? /google|[\w.+-]+@[\w.-]+/i : /logged in using chatgpt/i).test(text)
  )
    return fail(login);
  let models: string[] = [];
  if (google) {
    const list = await run(exe, ['--no-server', 'models'], '', signal);
    models = readModels(list.out);
    if (list.code !== 0 || !models.length) return fail('Không tìm thấy mô hình Gemini trong tài khoản Antigravity.');
  }
  return { version: v.out, models };
}
export const outOfQuota = (err: string) => /quota|rate.limit|limit reached/i.test(err);

/** Một lượt soạn chỉ được nhận khi CLI kết thúc sạch và không đụng tới công cụ. */
export function accept(provider: Provider, model: string, { out, err, code }: Ran) {
  if (outOfQuota(err)) return fail('AI đã hết lượt. Thử lại sau.');
  if (code !== 0 || /denied|permission required|refused|tool call/i.test(err)) return fail(badOutput);
  return readOutput(provider, model, out);
}

export function cliWriter(allowed: (provider: Provider) => Promise<Allowed>, run: Execute = execute): Writer {
  const open = async (provider: Provider, signal: AbortSignal) => {
    const { exe, version } = await allowed(provider);
    const ready = await prepare(run, provider, exe, signal);
    if (ready.version !== version) return fail('CLI đã đổi phiên bản. Kiểm tra lại trong Việc → Kết nối.');
    return { exe, models: ready.models };
  };
  return {
    check: async (provider, signal) => (await open(provider, signal)).models,
    async write(provider, model, prompt, signal, beforeSend) {
      const { exe, models } = await open(provider, signal);
      if (provider === 'antigravity' && !models.includes(model)) return fail('Chọn lại mô hình Gemini trên PC.');
      const { args, input } = cliInput(provider, model, prompt);
      await beforeSend();
      return accept(provider, model, await run(exe, args, input, signal));
    },
  };
}
