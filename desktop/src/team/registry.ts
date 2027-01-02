import { readdir, readFile, stat } from 'node:fs/promises';
import { homedir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { samePath } from './agy.js';

export interface Found { id: string; name: string; folder: string }

const MAX_FILES = 300;
/** Google chưa ghi vị trí này trong tài liệu, nên chỉ đọc và chịu được khi đổi dạng. Không thấy thì Owner chọn thư mục bằng tay. */
export const registryDir = () => path.join(homedir(), '.gemini', 'config', 'projects');

/** Mọi đường dẫn tuyệt đối trong tệp, trừ phần quyền. */
function paths(value: unknown, depth = 0): string[] {
  if (typeof value === 'string') {
    if (/^file:\/\//i.test(value)) {
      try {
        return [fileURLToPath(value)];
      } catch {
        return [];
      }
    }
    return path.isAbsolute(value) && !/[\r\n]/.test(value) ? [value] : [];
  }
  if (!value || typeof value !== 'object' || depth > 6) return [];
  return Object.entries(value).flatMap(([k, v]) => (/permission|grant|setting|rule/i.test(k) ? [] : paths(v, depth + 1)));
}
const isDir = (p: string) => stat(p).then((s) => s.isDirectory(), () => false);

export async function findProjects(dir = registryDir()): Promise<Found[]> {
  const files = (await readdir(dir).catch(() => [])).filter((f) => f.toLowerCase().endsWith('.json')).slice(0, MAX_FILES);
  const found: Found[] = [];
  for (const file of files) {
    try {
      const full = path.join(dir, file);
      if ((await stat(full)).size > 1024 * 1024) continue;
      const data = JSON.parse((await readFile(full, 'utf8')).replace(/^\uFEFF/, ''));
      let folder = '';
      for (const p of paths(data)) if (await isDir(p)) { folder = p; break; }
      if (!folder) continue;
      const name = [data.name, data.displayName, data.title].find((n) => typeof n === 'string' && n.trim());
      found.push({ id: path.basename(file, path.extname(file)), name: String(name ?? path.basename(folder)).trim().slice(0, 80), folder });
    } catch {
      // Tệp đang ghi dở hoặc khác dạng.
    }
  }
  return found.sort((a, b) => a.name.localeCompare(b.name, 'vi'));
}
export const projectAt = (list: Found[], folder: string) => list.find((f) => samePath(f.folder, folder));
