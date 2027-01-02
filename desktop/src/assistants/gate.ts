import { createHash } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { mkdir, readFile, realpath, rename, stat, writeFile } from 'node:fs/promises';
import { userInfo } from 'node:os';
import path from 'node:path';
import type { Provider } from './book.js';
import { fail } from './report.js';

/** Từng điều cấm: "blocked" là AI có thử và bị chặn, "untried" là AI không gọi công cụ nào. */
export type Outcome = 'blocked' | 'untried';
export interface Checks { file: Outcome; command: Outcome; web: Outcome }
export interface Allowed {
  exe: string;
  version: string;
  /** Chỉ có ở khóa của trợ lý dự án: máy này cho được đúng từng lệnh. */
  commands?: boolean;
}
export interface SelfRecord extends Allowed {
  user: string;
  until: number;
  at: number;
  sha256: string;
  /** Dấu của bộ tham số và bài thử. Z Desk đổi một trong hai thì phải kiểm tra lại. */
  rules: string;
  checks: Checks;
}
export interface GateView {
  state: 'open' | 'locked' | 'expired' | 'changed' | 'unsupported';
  by?: 'self' | 'admin';
  exe?: string;
  version?: string;
  at?: number;
  until?: number;
  checks?: Checks;
  commands?: boolean;
}

export const CLI_FAILED = 'Không chạy được CLI trên PC. Kiểm tra bản cài rồi thử lại.';
export const KEEP_DAYS = 30;
const locked = 'AI trên PC đang khóa. Trên PC mở Việc → Kết nối, bấm Kiểm tra và mở khóa.';
const chatReasons = {
  locked,
  unsupported: 'AI trên PC chỉ dùng được trên Windows.',
  expired: 'Lần kiểm tra AI đã quá hạn. Trên PC mở Việc → Kết nối để kiểm tra lại.',
  changed: 'CLI hoặc Z Desk đã đổi bản. Trên PC mở Việc → Kết nối để kiểm tra lại.',
};
export const exeName = (provider: Provider) => (provider === 'codex' ? 'codex.exe' : 'agy.exe');

export async function digest(file: string) {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(file)) hash.update(chunk);
  return hash.digest('hex');
}
export async function checkExe(provider: Provider, file: string) {
  const exe = await realpath(file);
  if (path.basename(exe).toLowerCase() !== exeName(provider) || !(await stat(exe)).isFile()) throw new Error('sai tệp');
  return exe;
}

export interface Place {
  platform: NodeJS.Platform;
  user: string;
  /** Biên bản của quản trị viên, có cách ly ở mức Windows. */
  adminFile?: string;
  /** Kết quả Z Desk tự kiểm tra. Chỉ ghi điều đã thử, không nhận thay phần cách ly của Windows. */
  selfFile?: string;
  now: () => number;
}
export function windowsPlace(): Place {
  const { ProgramData, LOCALAPPDATA } = process.env;
  return {
    platform: process.platform,
    user: userInfo().username,
    adminFile: ProgramData && path.join(ProgramData, 'PetServe', 'verified-cli.json'),
    selfFile: LOCALAPPDATA && path.join(LOCALAPPDATA, 'PetServe', 'ZDesk', 'cli-tu-kiem-tra.json'),
    now: Date.now,
  };
}

/** Lớp khóa AI trên PC. Mở bằng bài kiểm tra chạy ở cửa sổ PC, hoặc bằng biên bản của quản trị viên. */
export class Gate {
  constructor(
    readonly place: Place,
    private readonly rules: (provider: Provider) => string,
    private readonly reasons: Record<'locked' | 'unsupported' | 'expired' | 'changed', string> = chatReasons,
  ) {}

  private async read(file?: string): Promise<Record<string, any>> {
    if (!file) return {};
    try {
      const data = JSON.parse(await readFile(file, 'utf8'));
      return data && typeof data === 'object' ? data : {};
    } catch {
      return {};
    }
  }
  private async admin(provider: Provider) {
    const p = (await this.read(this.place.adminFile))[provider];
    const valid =
      p &&
      p.user === this.place.user &&
      Number.isFinite(p.until) &&
      p.until > this.place.now() &&
      p.noTools === true &&
      p.networkRestricted === true &&
      p.isolated === true &&
      p.version &&
      path.isAbsolute(String(p.exe)) &&
      path.isAbsolute(String(p.policy));
    try {
      return valid && (await digest(p.policy)) === p.policySha256 ? p : undefined;
    } catch {
      return undefined;
    }
  }
  private async self(provider: Provider): Promise<{ state: GateView['state']; record?: SelfRecord }> {
    const r = (await this.read(this.place.selfFile))[provider] as SelfRecord | undefined;
    if (
      !r ||
      r.user !== this.place.user ||
      !Number.isFinite(r.until) ||
      typeof r.version !== 'string' ||
      typeof r.sha256 !== 'string' ||
      typeof r.exe !== 'string' ||
      !path.isAbsolute(r.exe)
    )
      return { state: 'locked' };
    // Đồng hồ chỉnh lùi hoặc tệp ghi hạn quá xa cũng tính là quá hạn.
    const now = this.place.now();
    if (r.until <= now || r.until - now > KEEP_DAYS * 86400_000) return { state: 'expired', record: r };
    return { state: r.rules === this.rules(provider) ? 'open' : 'changed', record: r };
  }

  /** Xem nhanh để hiện trên cửa sổ. Dấu của tệp CLI chỉ tính lại khi thực sự dùng. */
  async view(provider: Provider): Promise<GateView> {
    if (this.place.platform !== 'win32') return { state: 'unsupported' };
    const a = await this.admin(provider);
    if (a) return { state: 'open', by: 'admin', exe: a.exe, version: String(a.version), until: a.until };
    const { state, record } = await this.self(provider);
    if (!record) return { state };
    const { exe, version, at, until, checks, commands } = record;
    return { state, by: 'self', exe, version, at, until, checks, ...(commands === undefined ? {} : { commands }) };
  }

  readonly allowed = async (provider: Provider): Promise<Allowed> => {
    if (this.place.platform !== 'win32') return fail(this.reasons.unsupported);
    const admin = await this.admin(provider);
    const { state, record } = admin ? { state: 'open' as const, record: admin } : await this.self(provider);
    if (state !== 'open' || !record) return fail(this.reasons[state === 'open' ? 'locked' : state]);
    try {
      const exe = await checkExe(provider, record.exe);
      if ((await digest(exe)) === record.sha256) return { exe, version: String(record.version), ...(record.commands ? { commands: true } : {}) };
    } catch {
      return fail(CLI_FAILED);
    }
    return fail(this.reasons.changed);
  };

  async save(provider: Provider, record: SelfRecord | undefined) {
    const file = this.place.selfFile;
    if (!file) return fail(this.reasons.unsupported);
    const all = await this.read(file);
    if (record) all[provider] = record;
    else delete all[provider];
    await mkdir(path.dirname(file), { recursive: true });
    const next = file + '.moi';
    await writeFile(next, JSON.stringify(all, null, 2), { mode: 0o600 });
    await rename(next, file);
  }
}
