import { randomBytes } from 'node:crypto';
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { redact } from '../agent/driveMemory.js';
import { serializeFile } from '../serialize.js';

/**
 * Hàng "Thông báo từ máy tính": tin do Z Stock, script hay AI đẩy vào, điện thoại hỏi lấy.
 * Giữ 7 ngày, tối đa 200 tin. Chỉ là chữ thường: điện thoại không mở hay chạy gì theo nội dung.
 */
export type NoticeLevel = 'thuong' | 'gap';

export interface Notice {
  id: string;
  nguon: string;
  muc: NoticeLevel;
  tieuDe: string;
  noiDung: string;
  /** Lúc tin vào hàng (hoặc lần lặp gần nhất). */
  luc: number;
  /** Lúc tin được phép đưa cho điện thoại. Tin thường vào giờ yên lặng chờ tới 7:00. */
  hienLuc: number;
  daNhan: boolean;
  soLan: number;
  tieuDeGoc: string;
}

export interface NoticeFile {
  v: 1;
  notices: Notice[];
  /** Các lần nhận tin gần đây của từng nguồn (ms), để giới hạn 6 tin một giờ. */
  rate: Record<string, number[]>;
}

export interface NoticeInput {
  nguon: string;
  muc?: string;
  tieuDe: string;
  noiDung?: string;
}

export type AddResult =
  | { status: 'moi' | 'gop'; id: string; hienLuc: number; muc: NoticeLevel }
  | { status: 'gioi-han' };

export const MAX_TITLE = 60;
export const MAX_BODY = 300;
export const KEEP_MS = 7 * 24 * 3_600_000;
export const KEEP_MAX = 200;
export const PER_SOURCE_PER_HOUR = 6;
export const MERGE_MS = 30 * 60_000;
export const QUIET_START = 22;
export const QUIET_END = 7;
const HOUR = 3_600_000;
const SOURCE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$/;

export class NoticeError extends Error {}

export function clip(text: string, max: number): string {
  const flat = text.replace(/\s+/g, ' ').trim();
  return flat.length <= max ? flat : `${flat.slice(0, max - 1)}…`;
}

/** Trong giờ yên lặng (22:00 đến 7:00 giờ máy) thì trả về 7:00 kế tiếp, ngoài giờ trả về chính lúc đó. */
export function releaseTime(now: number): number {
  const d = new Date(now);
  const h = d.getHours();
  if (h >= QUIET_START) {
    d.setDate(d.getDate() + 1);
    d.setHours(QUIET_END, 0, 0, 0);
    return d.getTime();
  }
  if (h < QUIET_END) {
    d.setHours(QUIET_END, 0, 0, 0);
    return d.getTime();
  }
  return now;
}

export class NoticeStore {
  constructor(
    readonly file: string,
    private readonly clock: () => number = Date.now,
  ) {}

  private async load(): Promise<NoticeFile> {
    let text: string;
    try {
      text = await readFile(this.file, 'utf8');
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return { v: 1, notices: [], rate: {} };
      throw error;
    }
    try {
      const data = JSON.parse(text) as NoticeFile;
      if (data.v === 1 && Array.isArray(data.notices)) return { v: 1, notices: data.notices, rate: data.rate ?? {} };
    } catch {
      // rơi xuống dưới
    }
    throw new NoticeError(`Tệp ${this.file} không đúng dạng. Đổi tên tệp này để Z Desk tạo lại.`);
  }

  private async save(data: NoticeFile): Promise<void> {
    await mkdir(path.dirname(this.file), { recursive: true });
    const tmp = `${this.file}.${process.pid}.${randomBytes(4).toString('hex')}.tmp`;
    await writeFile(tmp, `${JSON.stringify(data, null, 2)}\n`, { mode: 0o600 });
    await rename(tmp, this.file);
  }

  private prune(data: NoticeFile, now: number): void {
    data.notices = data.notices.filter((n) => now - n.luc <= KEEP_MS).slice(-KEEP_MAX);
    for (const [source, times] of Object.entries(data.rate)) {
      const recent = times.filter((t) => now - t < HOUR);
      if (recent.length) data.rate[source] = recent;
      else delete data.rate[source];
    }
  }

  /**
   * Nhận một tin. Che số thẻ, mật khẩu, mã OTP bằng bộ lọc của bộ nhớ Drive (M2).
   * Quá 6 tin một giờ của một nguồn thì bỏ; trùng tiêu đề trong 30 phút thì gộp.
   */
  async add(input: NoticeInput, knownSecrets: string[] = []): Promise<AddResult> {
    const source = input.nguon;
    if (typeof source !== 'string' || !SOURCE.test(source)) {
      throw new NoticeError('nguon chỉ gồm chữ, số, ".", "_" và "-", tối đa 32 ký tự.');
    }
    const level = input.muc ?? 'thuong';
    if (level !== 'thuong' && level !== 'gap') throw new NoticeError('muc phải là "thuong" hoặc "gap".');
    if (typeof input.tieuDe !== 'string' || redactClip(input.tieuDe, MAX_TITLE, knownSecrets) === '') {
      throw new NoticeError('Thiếu tiêu đề tin.');
    }
    const title = redactClip(input.tieuDe, MAX_TITLE, knownSecrets);
    const body = redactClip(typeof input.noiDung === 'string' ? input.noiDung : '', MAX_BODY, knownSecrets);
    return serializeFile(this.file, async () => {
      const now = this.clock();
      const data = await this.load();
      this.prune(data, now);
      const times = data.rate[source] ?? [];
      if (times.length >= PER_SOURCE_PER_HOUR) {
        await this.save(data);
        return { status: 'gioi-han' } as const;
      }
      data.rate[source] = [...times, now];
      const release = level === 'gap' ? now : releaseTime(now);
      const same = [...data.notices].reverse().find((n) => n.nguon === source && n.tieuDeGoc === title && now - n.luc <= MERGE_MS);
      let notice: Notice;
      let status: 'moi' | 'gop';
      if (same) {
        same.soLan += 1;
        same.luc = now;
        same.noiDung = body;
        same.daNhan = false;
        if (level === 'gap') same.muc = 'gap';
        same.hienLuc = same.muc === 'gap' ? now : releaseTime(now);
        same.tieuDe = same.soLan > 1 ? mergedTitle(title, same.soLan) : title;
        notice = same;
        status = 'gop';
      } else {
        notice = {
          id: `n_${randomBytes(6).toString('base64url')}`,
          nguon: source,
          muc: level,
          tieuDe: title,
          tieuDeGoc: title,
          noiDung: body,
          luc: now,
          hienLuc: release,
          daNhan: false,
          soLan: 1,
        };
        data.notices.push(notice);
        status = 'moi';
      }
      this.prune(data, now);
      await this.save(data);
      return { status, id: notice.id, hienLuc: notice.hienLuc, muc: notice.muc };
    });
  }

  /** Tin chưa nhận, đã tới giờ hiện, mới hơn `since`. Tin gấp đứng trước. */
  list(since = 0): Promise<{ now: number; notices: NoticeView[] }> {
    return serializeFile(this.file, async () => {
      const now = this.clock();
      const data = await this.load();
      const notices = data.notices
        .filter((n) => !n.daNhan && n.hienLuc <= now && n.hienLuc > since)
        .sort((a, b) => a.hienLuc - b.hienLuc)
        .map(view);
      return { now, notices };
    });
  }

  /** Đánh dấu đã nhận. Id lạ bị bỏ qua. */
  ack(ids: string[]): Promise<{ acked: number }> {
    return serializeFile(this.file, async () => {
      const data = await this.load();
      const set = new Set(ids);
      let acked = 0;
      for (const n of data.notices) {
        if (set.has(n.id) && !n.daNhan) {
          n.daNhan = true;
          acked++;
        }
      }
      if (acked) await this.save(data);
      return { acked };
    });
  }
}

export interface NoticeView {
  id: string;
  nguon: string;
  muc: NoticeLevel;
  tieuDe: string;
  noiDung: string;
  luc: number;
  hienLuc: number;
  soLan: number;
}

function view(n: Notice): NoticeView {
  return { id: n.id, nguon: n.nguon, muc: n.muc, tieuDe: n.tieuDe, noiDung: n.noiDung, luc: n.luc, hienLuc: n.hienLuc, soLan: n.soLan };
}

function mergedTitle(base: string, count: number): string {
  const suffix = ` (${count} lần)`;
  return `${clip(base, MAX_TITLE - suffix.length)}${suffix}`;
}

function redactClip(text: string, max: number, known: string[]): string {
  return clip(redact(text.replace(/\s+/g, ' ').trim(), known), max);
}
