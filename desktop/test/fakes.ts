import { WINDOWS_POWERSHELL } from '../src/windowsPowerShell.js';
import { mkdtemp } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import type { AgentService } from '../src/agent/service.js';
import { RemoteAgent } from '../src/remote/agent.js';
import { PowerController } from '../src/remote/power.js';
import { RemoteAccess, type UiElement } from '../src/remote/remoteAccess.js';
import type { RunResult, Runner } from '../src/remote/runner.js';
import { StateStore } from '../src/remote/state.js';

export interface Call {
  file: string;
  args: string[];
  env?: NodeJS.ProcessEnv;
}

/** Bộ chạy lệnh giả: ghi lại lệnh, trả kết quả theo bảng. */
export function fakeRunner(respond: (call: Call) => Partial<RunResult> = () => ({})): { runner: Runner; calls: Call[] } {
  const calls: Call[] = [];
  const runner: Runner = async (file, args, options) => {
    const call: Call = { file, args };
    if (options?.env) call.env = options.env;
    calls.push(call);
    return { code: 0, stdout: '', stderr: '', ...respond(call) };
  };
  return { runner, calls };
}

export const ULTRA_ELEMENTS: UiElement[] = [
  { type: 'ControlType.Text', name: 'ID của bạn' },
  { type: 'ControlType.Edit', id: 'txtID', value: '123 456 789' },
  { type: 'ControlType.Text', name: 'Mật khẩu' },
  { type: 'ControlType.Edit', id: 'txtPass', value: 'k7p2' },
  { type: 'ControlType.Button', name: 'Kết nối' },
];

export async function tempStateFile(): Promise<string> {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-remote-'));
  return path.join(dir, 'state.json');
}

export interface Rig {
  agent: RemoteAgent;
  store: StateStore;
  calls: Call[];
  logs: string[];
  clock: { now: number };
  timers: { fn: () => void; ms: number; cleared: boolean }[];
}

export async function makeRig(options: { platform?: NodeJS.Platform; respond?: (call: Call) => Partial<RunResult>; provider?: 'auto' | 'ultraviewer' | 'rustdesk'; jobs?: AgentService; notices?: import('../src/notices/store.js').NoticeStore } = {}): Promise<Rig> {
  const clock = { now: Date.now() };
  const { runner, calls } = fakeRunner(
    options.respond ??
      ((call) => (call.file === WINDOWS_POWERSHELL ? { stdout: JSON.stringify(ULTRA_ELEMENTS) } : {})),
  );
  const timers: Rig['timers'] = [];
  const store = new StateStore(await tempStateFile());
  const logs: string[] = [];
  const platform = options.platform ?? 'win32';
  const agent = new RemoteAgent({
    store,
    jobs: options.jobs,
    notices: options.notices,
    now: () => clock.now,
    log: (line) => logs.push(line),
    power: new PowerController({
      runner,
      platform,
      delaySeconds: 60,
      now: () => clock.now,
      setTimer: (fn, ms) => {
        const t = { fn, ms, cleared: false };
        timers.push(t);
        return t;
      },
      clearTimer: (h) => {
        (h as { cleared: boolean }).cleared = true;
      },
    }),
    access: new RemoteAccess({
      runner,
      provider: options.provider ?? 'ultraviewer',
      platform,
      exists: async () => true,
      wait: async () => {},
      readAttempts: 2,
    }),
  });
  return { agent, store, calls, logs, clock, timers };
}
