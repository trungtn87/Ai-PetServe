import { mkdtemp, readFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { DEFAULT_AGENT, type AgentConfig, type MemoryConfig, type ServerConfig } from '../src/config.js';
import { JobStore, type Job } from '../src/agent/jobs.js';
import { plainProtector, SecretStore, type Protector } from '../src/agent/secrets.js';
import { AgentQueue, AgentService } from '../src/agent/service.js';
import { builtinTools } from '../src/agent/tools.js';
import { ModelError, type ModelClient, type ModelReply, type ModelRequest, type Vendor } from '../src/agent/types.js';
import { PowerController } from '../src/remote/power.js';
import { fakeRunner, type Call } from './fakes.js';
import { FAKE_SERVER } from './helpers.js';

/** Khóa giả, chỉ để kiểm tra chúng không lọt ra tệp hay nhật ký. */
export const GEMINI_KEY = 'AIzaFAKE-gemini-key-0123456789';
export const CLAUDE_KEY = 'sk-ant-FAKE-claude-key-0123456789';

export type Step = (request: ModelRequest) => ModelReply | Promise<ModelReply>;

let seq = 0;
export const call = (name: string, args: Record<string, unknown> = {}, text = ''): Step => () => ({
  text,
  calls: [{ id: `zd_t${++seq}`, name, args }],
  raw: null,
});
export const answer = (text: string): Step => () => ({ text, calls: [], raw: null });
export const fail = (code: string, kind: 'fallback' | 'stop' = 'fallback'): Step => () => {
  throw new ModelError(code, `Lỗi giả ${code}`, kind);
};

/** Model giả chạy theo kịch bản, ghi lại mọi yêu cầu nhận được. */
export class ScriptedModel implements ModelClient {
  readonly requests: ModelRequest[] = [];
  constructor(
    readonly vendor: Vendor,
    readonly model: string,
    private readonly steps: Step[],
  ) {}

  async send(request: ModelRequest): Promise<ModelReply> {
    this.requests.push({ ...request, turns: [...request.turns] });
    const step = this.steps.shift();
    if (!step) throw new Error(`${this.model} hết kịch bản`);
    return step(request);
  }
}

export function fakeServerConfig(extra: Partial<ServerConfig> = {}): ServerConfig {
  return { name: 'notes', command: process.execPath, args: [FAKE_SERVER], env: {}, allowWriteTools: ['add_note'], timeoutMs: 5000, private: false, ...extra };
}

export interface AgentRig {
  service: AgentService;
  store: JobStore;
  agent: AgentConfig;
  gemini: ScriptedModel;
  lite: ScriptedModel;
  claude: ScriptedModel;
  runnerCalls: Call[];
  logs: string[];
  dir: string;
}

export async function agentRig(options: {
  historyOnly?: boolean;
  gemini?: Step[];
  lite?: Step[];
  claude?: Step[];
  servers?: ServerConfig[];
  agent?: Partial<AgentConfig>;
  keys?: { gemini?: boolean; claude?: boolean };
  protector?: Protector;
  memory?: MemoryConfig;
  knownSecrets?: string[];
} = {}): Promise<AgentRig> {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-agent-'));
  const agent: AgentConfig = {
    ...DEFAULT_AGENT,
    secretsFile: path.join(dir, 'zdesk.secrets.json'),
    jobsFile: path.join(dir, 'zdesk.jobs.json'),
    ...options.agent,
  };
  const protector = options.protector ?? plainProtector;
  const secrets = new SecretStore(agent.secretsFile, protector);
  if (options.keys?.gemini !== false) await secrets.set('gemini', GEMINI_KEY);
  if (options.keys?.claude !== false) await secrets.set('claude', CLAUDE_KEY);
  const gemini = new ScriptedModel('gemini', agent.primaryModel, options.gemini ?? []);
  const lite = new ScriptedModel('gemini', agent.fallbackModel, options.lite ?? []);
  const claude = new ScriptedModel('claude', agent.claudeModel, options.claude ?? []);
  const { runner, calls } = fakeRunner();
  const power = new PowerController({ runner, platform: 'win32', delaySeconds: 60, setTimer: () => ({}), clearTimer: () => {} });
  const logs: string[] = [];
  const store = new JobStore(agent.jobsFile);
  // Only exercise the dormant queue with scripted clients.
  const Service = options.historyOnly ? AgentService : AgentQueue;
  const service = new Service({
    load: async () => ({ agent, servers: options.servers ?? [], ...(options.memory ? { memory: options.memory } : {}) }),
    ...(options.knownSecrets ? { knownSecrets: async () => options.knownSecrets! } : {}),
    store,
    deskName: 'Máy thử',
    protector,
    builtins: () => builtinTools({ power, deskName: 'Máy thử', openRemote: async () => ({ provider: 'ultraviewer', id: '123 456 789' }) }),
    makeClient: (vendor, model, key) => {
      if (key !== (vendor === 'gemini' ? GEMINI_KEY : CLAUDE_KEY)) throw new Error('khóa giải mã sai');
      return model === agent.primaryModel ? gemini : model === agent.fallbackModel ? lite : claude;
    },
    log: (line) => logs.push(line),
  });
  await service.start();
  return { service, store, agent, gemini, lite, claude, runnerCalls: calls, logs, dir };
}

/** Chờ việc tới trạng thái mong muốn. */
export async function waitJob(rig: AgentRig, id: string, until: (job: Job) => boolean, ms = 8000): Promise<Job> {
  const end = Date.now() + ms;
  for (;;) {
    const job = await rig.service.get(id);
    if (until(job)) return job;
    if (Date.now() > end) throw new Error(`Hết giờ chờ việc ${id}: ${job.state} ${JSON.stringify(job.steps.map((s) => s.text))}`);
    await new Promise((r) => setTimeout(r, 15));
  }
}

export const finished = (job: Job) => ['done', 'failed', 'cancelled', 'interrupted'].includes(job.state);
export const waiting = (job: Job) => job.state === 'waiting';

export async function readText(file: string): Promise<string> {
  return readFile(file, 'utf8').catch(() => '');
}
