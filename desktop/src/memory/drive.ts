import { open, readFile, stat } from 'node:fs/promises';
import path from 'node:path';
import { parseTalk, type Talk } from './talk.js';
import { MAX_FILE_BYTES, MemoryError, parseItems, type Item, type Side } from './model.js';

/**
 * Hai tệp trong "PetServe Z/memory". Mỗi tệp chỉ một máy ghi, máy kia chỉ đọc.
 * App điện thoại tạo cả hai, vì quyền drive.file chỉ cho nó thấy tệp do chính nó tạo.
 */
export const MEMORY_DIR = 'memory';
export const FILES: Record<Side, string> = { phone: 'chung-dien-thoai.v1.json', desk: 'chung-may-tinh.v1.json' };

export interface Snapshot {
  v: 1;
  /** Mã của kho, để hai tài khoản Google khác nhau không trộn vào nhau. */
  space: string;
  by: Side;
  savedAt: number;
  /** Lần gần nhất máy ghi tệp đọc được bản của máy kia. */
  syncedAt: number;
  items: Item[];
  /** Chuyện máy ghi tệp muốn nói tiếp ở máy kia. Bản cũ bỏ qua phần này. */
  talk?: Talk;
}

export const SPACE = /^[A-Za-z0-9_-]{8,40}$/;

/**
 * Mã kho: "g-…" theo tài khoản Google, "l-…" khi điện thoại chưa đăng nhập Google.
 * Kho chưa gắn tài khoản ghép được với mọi kho, hai tài khoản khác nhau thì không.
 */
export const canJoin = (mine: string, other: string) =>
  !mine || !other || mine === other || mine.startsWith('l-') || other.startsWith('l-');

export function parseSnapshot(raw: string, side: Side): Snapshot {
  const bad = (why: string) => new MemoryError(`Tệp ${FILES[side]} trên Drive ${why}. Z Desk giữ bản trên máy và ngừng ghép phần này.`);
  if (Buffer.byteLength(raw) > MAX_FILE_BYTES) throw bad('quá lớn');
  let v: Record<string, unknown>;
  try {
    v = JSON.parse(raw) as Record<string, unknown>;
  } catch {
    throw bad('bị hỏng');
  }
  if (typeof v !== 'object' || v === null) throw bad('bị hỏng');
  if (v.v !== 1) throw bad('do bản Z mới hơn ghi, hãy cập nhật Z Desk');
  const time = (n: unknown): n is number => typeof n === 'number' && Number.isSafeInteger(n) && n >= 0;
  if (v.by !== side || typeof v.space !== 'string' || !SPACE.test(v.space) || !time(v.savedAt) || !time(v.syncedAt)) throw bad('sai dạng');
  try {
    const talk = parseTalk(v.talk);
    return { v: 1, space: v.space, by: side, savedAt: v.savedAt, syncedAt: v.syncedAt, items: parseItems(v.items), ...(talk && { talk }) };
  } catch {
    throw bad('có mục sai dạng');
  }
}

export const fileOf = (folder: string, side: Side) => path.join(folder, MEMORY_DIR, FILES[side]);

/** Dấu thay đổi của tệp, undefined nếu tệp chưa có. */
export async function stampOf(file: string): Promise<string | undefined> {
  try {
    const s = await stat(file);
    return `${s.mtimeMs}:${s.size}`;
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return undefined;
    throw error;
  }
}

export async function readSnapshot(folder: string, side: Side): Promise<Snapshot | undefined> {
  let raw: string;
  try {
    raw = await readFile(fileOf(folder, side), 'utf8');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return undefined;
    throw error;
  }
  return parseSnapshot(raw, side);
}

/**
 * Ghi thẳng vào tệp có sẵn. Không tạo tệp mới và không đổi tên: Drive sẽ coi đó là tệp khác
 * và điện thoại không thấy nữa. Trả về false nếu tệp chưa có.
 */
export async function overwriteSnapshot(folder: string, snapshot: Snapshot): Promise<boolean> {
  const bytes = Buffer.from(`${JSON.stringify(snapshot)}\n`, 'utf8');
  if (bytes.length > MAX_FILE_BYTES) throw new MemoryError('Bộ nhớ đã quá lớn để ghép qua Drive. Quên bớt điều cũ.');
  let handle;
  try {
    handle = await open(fileOf(folder, snapshot.by), 'r+');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return false;
    throw error;
  }
  try {
    let at = 0;
    while (at < bytes.length) at += (await handle.write(bytes, at, bytes.length - at, at)).bytesWritten;
    await handle.truncate(bytes.length);
    await handle.sync();
  } finally {
    await handle.close();
  }
  return true;
}
