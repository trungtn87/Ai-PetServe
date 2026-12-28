import { randomBytes } from 'node:crypto';
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import path from 'node:path';

export type JobState = 'queued' | 'running' | 'waiting' | 'done' | 'failed' | 'cancelled' | 'interrupted';
export const FINISHED: readonly JobState[] = ['done', 'failed', 'cancelled', 'interrupted'];

export interface JobStep {
  at: number;
  /** model: AI trả lời hoặc gọi công cụ; tool: kết quả công cụ; approval: hỏi/duyệt; note: ghi chú. */
  kind: 'model' | 'tool' | 'approval' | 'note';
  text: string;
  tone?: 'ok' | 'warn' | 'error';
}

export interface PendingApproval {
  id: string;
  /** Tên hiển thị, ví dụ "Tắt máy" hoặc "notes › add_note". */
  title: string;
  /** Tham số AI muốn dùng, đã rút gọn để Owner đọc. */
  detail: string;
  kind: 'write' | 'power';
  askedAt: number;
  expiresAt: number;
}

export interface Job {
  id: string;
  /** Mã yêu cầu của điện thoại, để gửi lại cùng yêu cầu không tạo việc thứ hai. */
  requestId?: string;
  source: 'phone' | 'desk';
  deviceId?: string;
  deviceName?: string;
  text: string;
  state: JobState;
  createdAt: number;
  updatedAt: number;
  steps: JobStep[];
  approval?: PendingApproval;
  result?: string;
  error?: string;
  /** Ghi chú riêng cho Owner, không đưa cho AI (ví dụ ID UltraViewer). */
  ownerNotes: string[];
  /** Model đã dùng, theo thứ tự. */
  models: string[];
  /** Đã gọi công cụ của server riêng tư: các bước sau chỉ gửi cho Claude. */
  private: boolean;
}

interface JobsFile {
  v: 1;
  jobs: Job[];
  usage: { day: string; claude: number };
}

export const MAX_JOBS = 50;
export const MAX_STEPS_KEPT = 60;
export const INTERRUPTED_MESSAGE = 'Bị dừng do máy khởi động lại';

/** Ngày theo giờ máy, dạng 2026-12-14, để đếm lượt Claude trong ngày. */
export function localDay(at: number): string {
  const d = new Date(at);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

export function newJobId(): string {
  return `job_${randomBytes(9).toString('base64url')}`;
}

/**
 * Sổ việc của Z Desk (zdesk.jobs.json, ngoài Git). Giữ 50 việc gần nhất và số lượt Claude trong ngày.
 * Mọi thay đổi ghi ra đĩa theo thứ tự, ghi tệp tạm rồi đổi tên để không hỏng tệp khi mất điện.
 */
export class JobStore {
  private data?: JobsFile;
  private writing: Promise<void> = Promise.resolve();

  constructor(
    readonly file: string,
    private readonly now: () => number = Date.now,
  ) {}

  /**
   * Đọc sổ. Việc còn dở từ lần chạy trước (máy khởi động lại, Z Desk bị tắt) được đánh dấu dừng;
   * bước ghi đang chờ duyệt không bao giờ được chạy lại.
   */
  async load(recovery: 'interrupt' | 'preserve' = 'interrupt'): Promise<JobsFile> {
    if (this.data) return this.data;
    let data: JobsFile;
    try {
      const raw = JSON.parse(await readFile(this.file, 'utf8')) as JobsFile;
      if (raw.v !== 1 || !Array.isArray(raw.jobs)) throw new Error('sai dạng');
      data = { v: 1, jobs: raw.jobs, usage: raw.usage ?? { day: localDay(this.now()), claude: 0 } };
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== 'ENOENT') {
        // Tệp hỏng: giữ lại bản cũ để xem, bắt đầu sổ mới.
        await rename(this.file, `${this.file}.broken`).catch(() => undefined);
      }
      data = { v: 1, jobs: [], usage: { day: localDay(this.now()), claude: 0 } };
    }
    // History mode must not rewrite a pending job or drop its approval.
    if (recovery === 'preserve') {
      this.data = data;
      return data;
    }
    let changed = false;
    for (const job of data.jobs) {
      if (!FINISHED.includes(job.state)) {
        job.state = 'interrupted';
        job.error = INTERRUPTED_MESSAGE;
        delete job.approval;
        job.updatedAt = this.now();
        job.steps.push({ at: this.now(), kind: 'note', text: `${INTERRUPTED_MESSAGE}. Các bước chưa làm không được chạy lại.`, tone: 'warn' });
        changed = true;
      }
    }
    this.data = data;
    if (changed) await this.save();
    return data;
  }

  /** Các hàm đọc trả bản sao, để người gọi giữ được ảnh chụp đúng lúc đọc. */
  async list(): Promise<Job[]> {
    return structuredClone([...(await this.load()).jobs].sort((a, b) => b.createdAt - a.createdAt));
  }

  async get(id: string): Promise<Job | undefined> {
    const job = (await this.load()).jobs.find((j) => j.id === id);
    return job ? structuredClone(job) : undefined;
  }

  async findRequest(deviceId: string | undefined, requestId: string): Promise<Job | undefined> {
    const job = (await this.load()).jobs.find((j) => j.requestId === requestId && j.deviceId === deviceId);
    return job ? structuredClone(job) : undefined;
  }

  async latest(deviceId?: string): Promise<Job | undefined> {
    return (await this.list()).find((j) => deviceId === undefined || j.deviceId === deviceId);
  }

  async add(job: Job): Promise<void> {
    const data = await this.load();
    data.jobs.push(structuredClone(job));
    // Giữ 50 việc mới nhất, nhưng không bỏ việc đang chạy.
    data.jobs.sort((a, b) => b.createdAt - a.createdAt);
    const keep: Job[] = [];
    for (const j of data.jobs) if (keep.length < MAX_JOBS || !FINISHED.includes(j.state)) keep.push(j);
    data.jobs = keep;
    await this.save();
  }

  /** Sửa một việc rồi ghi ra đĩa. */
  async update(id: string, change: (job: Job) => void): Promise<Job | undefined> {
    const job = (await this.load()).jobs.find((j) => j.id === id);
    if (!job) return undefined;
    change(job);
    if (job.steps.length > MAX_STEPS_KEPT) job.steps = job.steps.slice(-MAX_STEPS_KEPT);
    job.updatedAt = this.now();
    await this.save();
    return structuredClone(job);
  }

  /** Xóa hẳn một việc khỏi sổ. Trả về việc đã xóa. */
  async remove(id: string): Promise<Job | undefined> {
    const data = await this.load();
    const index = data.jobs.findIndex((j) => j.id === id);
    if (index < 0) return undefined;
    const [job] = data.jobs.splice(index, 1);
    await this.save();
    return structuredClone(job);
  }

  async claudeUsedToday(): Promise<number> {
    const data = await this.load();
    return data.usage.day === localDay(this.now()) ? data.usage.claude : 0;
  }

  /** Lấy một lượt Claude trong hạn mức ngày. Trả về false nếu đã hết. */
  async takeClaude(limit: number): Promise<boolean> {
    const data = await this.load();
    const today = localDay(this.now());
    if (data.usage.day !== today) data.usage = { day: today, claude: 0 };
    if (data.usage.claude >= limit) return false;
    data.usage.claude += 1;
    await this.save();
    return true;
  }

  private save(): Promise<void> {
    const snapshot = `${JSON.stringify(this.data, null, 2)}\n`;
    this.writing = this.writing.catch(() => undefined).then(async () => {
      await mkdir(path.dirname(this.file), { recursive: true });
      const tmp = `${this.file}.${process.pid}.${randomBytes(4).toString('hex')}.tmp`;
      await writeFile(tmp, snapshot, { mode: 0o600 });
      await rename(tmp, this.file);
    });
    return this.writing;
  }
}
