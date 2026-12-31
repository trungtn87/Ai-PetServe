import { randomBytes } from 'node:crypto';
import { mkdir, readFile, rename, unlink, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { serializeFile } from '../serialize.js';
import { MemoryError, parseItems, type Item } from './model.js';
import { parseTalk, type Talk } from './talk.js';

/** Kho trên máy. Chỉ tiến trình nhận lệnh nền ghi tệp này; cửa sổ Z Desk gọi qua nó. */
export interface MemoryBook {
  v: 1;
  /** Trống khi chưa gặp điện thoại lần nào. */
  space: string;
  /** Lần gần nhất đọc được bản của điện thoại, qua Drive hoặc Tailscale. */
  syncedAt: number;
  driveAt: number;
  linkAt: number;
  items: Item[];
  review: Item[];
  /** Chuyện PC gửi sang điện thoại, giữ tối đa 12 giờ. */
  talk?: Talk;
  /** Chuyện điện thoại gửi sang, chờ người dùng bấm. */
  inbox?: Talk;
  /** Chuyện gần nhất đã nhận hoặc bỏ qua, để tệp Drive cũ không đưa nó trở lại. */
  talkSeen?: { id: string; at: number };
}

const empty = (): MemoryBook => ({ v: 1, space: '', syncedAt: 0, driveAt: 0, linkAt: 0, items: [], review: [] });

export class MemoryStore {
  constructor(readonly file: string) {}

  read(): Promise<MemoryBook> {
    return serializeFile(this.file, () => this.load());
  }

  /** Đọc, sửa rồi ghi trong một lượt. Không ghi nếu không có gì đổi. */
  update<T>(run: (book: MemoryBook) => T): Promise<T> {
    return serializeFile(this.file, async () => {
      const book = await this.load();
      const before = JSON.stringify(book);
      const result = run(book);
      if (JSON.stringify(book) !== before) await this.save(book);
      return result;
    });
  }

  private async load(): Promise<MemoryBook> {
    let raw: string;
    try {
      raw = await readFile(this.file, 'utf8');
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return empty();
      throw new MemoryError('Không đọc được kho Điều Z nhớ trên máy.');
    }
    try {
      const v = JSON.parse(raw) as MemoryBook;
      if (v.v !== 1 || typeof v.space !== 'string') throw new Error();
      const time = (n: unknown) => (typeof n === 'number' && n >= 0 ? n : 0);
      return {
        v: 1, space: v.space, syncedAt: time(v.syncedAt), driveAt: time(v.driveAt), linkAt: time(v.linkAt),
        items: parseItems(v.items), review: parseItems(v.review),
        ...(v.talk && { talk: parseTalk(v.talk) }), ...(v.inbox && { inbox: parseTalk(v.inbox) }),
        ...(typeof v.talkSeen?.id === 'string' && typeof v.talkSeen.at === 'number' && { talkSeen: { id: v.talkSeen.id, at: v.talkSeen.at } }),
      };
    } catch {
      // Không tạo kho trống đè lên tệp hỏng.
      throw new MemoryError(`Tệp ${path.basename(this.file)} bị hỏng nên Z Desk ngừng ghép. Đổi tên tệp này rồi bật lại nhận lệnh để lấy lại từ Drive.`);
    }
  }

  private async save(book: MemoryBook): Promise<void> {
    await mkdir(path.dirname(this.file), { recursive: true });
    const temp = `${this.file}.${process.pid}.${randomBytes(4).toString('hex')}.tmp`;
    try {
      await writeFile(temp, `${JSON.stringify(book)}\n`, { mode: 0o600, flush: true });
      await rename(temp, this.file);
    } catch (error) {
      await unlink(temp).catch(() => {});
      throw error;
    }
  }
}
