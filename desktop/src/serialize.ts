import { rename } from 'node:fs/promises';
import path from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

const pending = new Map<string, Promise<void>>();

/** Tuần tự hóa cả lượt đọc, sửa và đổi tên tệp giữa các store trong cùng tiến trình. */
export async function serializeFile<T>(file: string, action: () => Promise<T>): Promise<T> {
  const absolute = path.resolve(file);
  const key = process.platform === 'win32' ? absolute.toLowerCase() : absolute;
  const previous = pending.get(key) ?? Promise.resolve();
  const result = previous.then(action);
  const tail = result.then(() => {}, () => {});
  pending.set(key, tail);
  try {
    return await result;
  } finally {
    if (pending.get(key) === tail) pending.delete(key);
  }
}

/**
 * Đổi tên đè lên tệp đích. Trên Windows, trình diệt virus hoặc bộ tìm kiếm có thể giữ tệp vừa ghi trong chốc lát,
 * nên thử lại vài lần trước khi coi là lỗi.
 */
export async function replaceFile(from: string, to: string, move: typeof rename = rename): Promise<void> {
  for (let wait = 20; ; wait *= 2) {
    try {
      return await move(from, to);
    } catch (error) {
      if (!['EPERM', 'EACCES', 'EBUSY'].includes(String((error as NodeJS.ErrnoException).code)) || wait > 700) throw error;
      await sleep(wait);
    }
  }
}
