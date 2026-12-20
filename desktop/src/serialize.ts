import path from 'node:path';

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
