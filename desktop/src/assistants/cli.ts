import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { mkdtemp, readFile, realpath, rm } from 'node:fs/promises';
import { tmpdir, userInfo } from 'node:os';
import path from 'node:path';
import type { Provider } from './book.js';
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
const blocked = 'Chưa xác minh cách ly CLI trên Windows. Xem hướng dẫn Kết nối hoặc sao chép yêu cầu.';
const badOutput = 'CLI không trả một bản hoàn chỉnh hoặc đã yêu cầu công cụ. Không lưu kết quả.';
const login = 'Chưa xác nhận được tài khoản. Đăng nhập CLI bằng Google hoặc ChatGPT trên PC.';

async function digest(file: string) {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(file)) hash.update(chunk);
  return hash.digest('hex');
}

// Tệp kiểm định nằm ngoài cấu hình Z Desk. Không có đường cấp quyền từ UI, chat hoặc bot.
async function verified(provider: Provider) {
  if (process.platform !== 'win32' || !process.env.ProgramData) return fail(blocked);
  try {
    const policy = JSON.parse(await readFile(path.join(process.env.ProgramData, 'PetServe', 'verified-cli.json'), 'utf8'))[
      provider
    ];
    if (
      !policy ||
      policy.user !== userInfo().username ||
      !Number.isFinite(policy.until) ||
      policy.until <= Date.now() ||
      policy.noTools !== true ||
      policy.networkRestricted !== true ||
      policy.isolated !== true ||
      !policy.version ||
      !path.isAbsolute(policy.exe) ||
      !path.isAbsolute(policy.policy)
    )
      return fail(blocked);
    const exe = await realpath(policy.exe);
    if (
      path.basename(exe).toLowerCase() !== (provider === 'codex' ? 'codex.exe' : 'agy.exe') ||
      (await digest(exe)) !== policy.sha256 ||
      (await digest(policy.policy)) !== policy.policySha256
    )
      return fail(blocked);
    return { exe, version: String(policy.version) };
  } catch {
    return fail(blocked);
  }
}

async function execute(exe: string, args: string[], input: string, signal: AbortSignal) {
  const cwd = await mkdtemp(path.join(tmpdir(), 'zdesk-'));
  try {
    const env: NodeJS.ProcessEnv = { TEMP: cwd, TMP: cwd };
    for (const key of ['SystemRoot', 'USERPROFILE', 'APPDATA', 'LOCALAPPDATA', 'USERNAME', 'ProgramData']) {
      if (process.env[key]) env[key] = process.env[key];
    }
    env.PATH = path.join(env.SystemRoot ?? 'C:\\Windows', 'System32');
    return await new Promise<{ out: string; err: string; code: number | null }>((resolve, reject) => {
      signal.throwIfAborted();
      const child = spawn(exe, args, { cwd, env, shell: false, windowsHide: true, stdio: 'pipe' });
      let out = '',
        err = '',
        stopped = false;
      const stop = () => {
        if (stopped) return;
        stopped = true;
        if (!child.pid) return;
        const killer = spawn(path.join(env.PATH!, 'taskkill.exe'), ['/PID', String(child.pid), '/T', '/F'], {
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
          if (stream === child.stdout) out += s;
          else err += s;
          if (Buffer.byteLength(out) + Buffer.byteLength(err) > 512 * 1024) stop();
        });
      }
      child.on('error', () => reject(new Error(blocked)));
      child.once('close', (code) => {
        signal.removeEventListener('abort', stop);
        if (stopped || signal.aborted) reject(new Error(badOutput));
        else resolve({ code, out: out.trim(), err: err.trim() });
      });
      child.stdin.on('error', () => {});
      child.stdin.end(input, 'utf8');
    });
  } finally {
    await rm(cwd, { recursive: true, force: true }).catch(() => {});
  }
}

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
        '-',
      ],
      input: prompt,
    };
  return {
    args: [
      '--no-server',
      '--mode',
      'default',
      '--sandbox',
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
        item.init?.model === model &&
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

async function prepare(provider: Provider, signal: AbortSignal) {
  const { exe, version } = await verified(provider);
  const v = await execute(exe, ['--version'], '', signal);
  if (v.code !== 0 || v.out !== version) return fail(blocked);
  const google = provider === 'antigravity';
  const status = await execute(exe, google ? ['--no-server', 'login', '--status'] : ['login', 'status'], '', signal);
  const text = status.out + ' ' + status.err;
  if (
    status.code !== 0 ||
    /api[ _-]?key|not (?:signed|logged) in/i.test(text) ||
    !(google ? /google|[\w.+-]+@[\w.-]+/i : /logged in using chatgpt/i).test(text)
  )
    return fail(login);
  let models: string[] = [];
  if (google) {
    const list = await execute(exe, ['--no-server', 'models'], '', signal);
    models = list.out
      .split(/\r?\n/)
      .map((line) => line.trim().split(/\s+/)[0]!)
      .filter((m) => /^gemini-[a-z0-9-]{1,80}$/.test(m));
    if (list.code !== 0 || !models.length) return fail('Không tìm thấy mô hình Gemini trong tài khoản Antigravity.');
  }
  return { exe, models };
}

export const windowsWriter: Writer = {
  async check(provider, signal) {
    return (await prepare(provider, signal)).models;
  },
  async write(provider, model, prompt, signal, beforeSend) {
    const { exe, models } = await prepare(provider, signal);
    if (provider === 'antigravity' && !models.includes(model)) return fail('Chọn lại mô hình Gemini trên PC.');
    const { args, input } = cliInput(provider, model, prompt);
    await beforeSend();
    const { out, err, code } = await execute(exe, args, input, signal);
    if (/quota|rate.limit|limit reached/i.test(err)) return fail('AI đã hết lượt. Thử lại sau.');
    if (code !== 0 || /denied|permission required|refused|tool call/i.test(err)) return fail(badOutput);
    return readOutput(provider, model, out);
  },
};
