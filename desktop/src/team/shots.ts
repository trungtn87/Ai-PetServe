import { createHash, randomUUID } from 'node:crypto';
import { createReadStream, createWriteStream } from 'node:fs';
import { copyFile, lstat, mkdir, readdir, readFile, rm, rmdir, stat, unlink, utimes, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { replaceFile } from '../serialize.js';
import { Transform } from 'node:stream';
import { pipeline } from 'node:stream/promises';

/** Bản chụp thư mục dự án trước và sau mỗi việc, để biết tệp nào đổi và trả lại đúng từng byte. */
export interface Entry {
  /** Đường dẫn trong dự án, dùng dấu /. */
  p: string;
  s: number;
  m: number;
  c: number;
  /** Dấu nội dung. Thiếu nghĩa là tệp không được chụp. */
  h?: string;
}
export interface Shot {
  files: Entry[];
  dirs: string[];
  /** Lối tắt: không đi theo, không chụp. */
  links: string[];
}
export interface Change {
  p: string;
  kind: 'new' | 'edit' | 'gone';
  /** false: tệp quá lớn hoặc đang bị khóa lúc chụp. */
  undo: boolean;
}
export interface UndoResult {
  /** Tệp đã bị sửa sau việc này. Chưa đụng tới tệp nào khi có mục này. */
  changed: string[];
  failed: string[];
  done: number;
}

export const MAX_FILE = 50 * 1024 * 1024;
const MAX_TOTAL = 2 * 1024 * 1024 * 1024;
const MAX_FILES = 50_000;
const SKIP = new Set(['node_modules', '.git']);
const LANES = 8;

async function lanes<T>(items: T[], work: (item: T) => Promise<void>) {
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(LANES, items.length) }, async () => {
    while (next < items.length) await work(items[next++]!);
  }));
}
const gone = (e: unknown) => ['ENOENT', 'ENOTDIR'].includes(String((e as NodeJS.ErrnoException).code));

export async function hashFile(file: string): Promise<string | undefined> {
  try {
    if (!(await lstat(file)).isFile()) return 'khac';
    const hash = createHash('sha256');
    for await (const chunk of createReadStream(file)) hash.update(chunk);
    return hash.digest('hex');
  } catch (e) {
    if (gone(e)) return undefined;
    throw e;
  }
}

/** Chặn đi ra ngoài dự án qua lối tắt được đặt sau lúc chụp. */
export async function guard(folder: string, rel: string) {
  const parts = rel.split('/');
  if (!rel || path.isAbsolute(rel) || parts.some((x) => !x || x === '..' || x === '.')) throw new Error('Đường dẫn sai.');
  let at = folder;
  for (const part of parts) {
    at = path.join(at, part);
    try {
      if ((await lstat(at)).isSymbolicLink()) throw new Error('Có lối tắt trên đường dẫn.');
    } catch (e) {
      if (gone(e)) break;
      throw e;
    }
  }
  return path.join(folder, ...parts);
}

export class Shots {
  constructor(readonly dir: string, private readonly limit = { file: MAX_FILE, total: MAX_TOTAL, files: MAX_FILES }) {}
  private blob = (hash: string) => path.join(this.dir, 'noi-dung', hash.slice(0, 2), hash);
  private page = (id: string, side: 'truoc' | 'sau') => {
    if (!/^[\w-]+$/.test(id)) throw new Error('Mã sai.');
    return path.join(this.dir, `${id}.${side}.json`);
  };

  private async keep(file: string): Promise<string> {
    const temp = path.join(this.dir, 'noi-dung', randomUUID() + '.tmp');
    await mkdir(path.dirname(temp), { recursive: true, mode: 0o700 });
    const hash = createHash('sha256');
    try {
      await pipeline(createReadStream(file), new Transform({ transform(chunk, _, next) { hash.update(chunk); next(null, chunk); } }), createWriteStream(temp, { mode: 0o600 }));
      const key = hash.digest('hex');
      const to = this.blob(key);
      if (await stat(to).then(() => true, () => false)) await unlink(temp);
      else {
        await mkdir(path.dirname(to), { recursive: true, mode: 0o700 });
        await replaceFile(temp, to);
      }
      return key;
    } catch (e) {
      await rm(temp, { force: true });
      throw e;
    }
  }

  /** `previous` giúp bỏ qua tệp không đổi kích thước và thời điểm sửa. */
  async take(folder: string, previous?: Shot, signal?: AbortSignal): Promise<Shot> {
    const shot: Shot = { files: [], dirs: [], links: [] };
    const walk = async (rel: string): Promise<void> => {
      signal?.throwIfAborted();
      for (const d of await readdir(path.join(folder, rel), { withFileTypes: true }).catch((e) => {
        if (!rel) throw e;
        return [];
      })) {
        const p = rel ? rel + '/' + d.name : d.name;
        if (d.isSymbolicLink()) shot.links.push(p);
        else if (d.isDirectory()) {
          if (SKIP.has(d.name.toLowerCase())) continue;
          shot.dirs.push(p);
          await walk(p);
        } else if (d.isFile()) {
          const s = await lstat(path.join(folder, p)).catch(() => undefined);
          if (s) shot.files.push({ p, s: s.size, m: s.mtimeMs, c: s.ctimeMs });
        }
        if (shot.files.length > this.limit.files) throw new TooBig();
      }
    };
    await walk('');
    const old = new Map(previous?.files.map((f) => [f.p, f]));
    let room = this.limit.total;
    await lanes(shot.files, async (f) => {
      signal?.throwIfAborted();
      const o = old.get(f.p);
      if (o?.h && o.s === f.s && o.m === f.m && o.c === f.c) {
        f.h = o.h;
        return;
      }
      if (f.s > this.limit.file || f.s > room) return;
      room -= f.s;
      // Tệp đang bị chương trình khác khóa thì vẫn làm việc, chỉ là tệp đó không hoàn tác được.
      f.h = await this.keep(path.join(folder, f.p)).catch((e) => {
        if (e?.code === 'ENOSPC') throw e;
        return undefined;
      });
    });
    return shot;
  }

  async save(id: string, side: 'truoc' | 'sau', shot: Shot) {
    await mkdir(this.dir, { recursive: true, mode: 0o700 });
    await writeFile(this.page(id, side), JSON.stringify(shot), { mode: 0o600 });
  }
  async load(id: string, side: 'truoc' | 'sau'): Promise<Shot | undefined> {
    try {
      return JSON.parse(await readFile(this.page(id, side), 'utf8'));
    } catch {
      return undefined;
    }
  }
  read(hash: string) {
    return readFile(this.blob(hash));
  }

  /** Xóa bản chụp không còn trong `keep` và nội dung không còn bản chụp nào dùng. */
  async prune(keep: Set<string>) {
    const names = await readdir(this.dir).catch(() => []);
    const used = new Set<string>();
    for (const name of names) {
      const m = /^([\w-]+)\.(truoc|sau)\.json$/.exec(name);
      if (!m) continue;
      if (!keep.has(m[1]!)) await rm(path.join(this.dir, name), { force: true });
      else for (const f of (await this.load(m[1]!, m[2] as 'truoc'))?.files ?? []) if (f.h) used.add(f.h);
    }
    const store = path.join(this.dir, 'noi-dung');
    for (const sub of await readdir(store, { withFileTypes: true }).catch(() => [])) {
      const at = path.join(store, sub.name);
      if (!sub.isDirectory()) await rm(at, { force: true });
      else for (const hash of await readdir(at)) if (!used.has(hash)) await rm(path.join(at, hash), { force: true });
    }
  }

  /** Trả nội dung về trước việc đó. `force` là Owner đã đồng ý ghi đè tệp sửa sau. */
  async undo(folder: string, before: Shot, after: Shot, changes: Change[], force = false): Promise<UndoResult> {
    const was = new Map(before.files.map((f) => [f.p, f]));
    const now = new Map(after.files.map((f) => [f.p, f]));
    const list = changes.filter((c) => c.undo);
    const names = new Map<string, Promise<string[]>>();
    // Windows coi "Doi.txt" và "doi.txt" là một, nên phải so đúng chữ hoa thường mới biết tệp nào đang có.
    const exact = async (rel: string) => {
      let at = folder;
      for (const part of rel.split('/')) {
        if (!names.has(at)) names.set(at, readdir(at).catch(() => []));
        if (!(await names.get(at)!).includes(part)) return false;
        at = path.join(at, part);
      }
      return true;
    };
    const todo: Change[] = [];
    const changed: string[] = [];
    const failed: string[] = [];
    for (const c of list) {
      let current: string | undefined;
      try {
        const file = await guard(folder, c.p);
        current = (await exact(c.p)) ? await hashFile(file) : undefined;
      } catch {
        failed.push(c.p);
        continue;
      }
      if (current === was.get(c.p)?.h) continue;
      if (current !== now.get(c.p)?.h) changed.push(c.p);
      todo.push(c);
    }
    if (changed.length && !force) return { changed, failed: [], done: 0 };
    const attempt = async (c: Change, work: (file: string) => Promise<void>) => {
      try {
        await work(await guard(folder, c.p));
      } catch {
        failed.push(c.p);
      }
    };
    // Xóa tệp mới trước, vì đổi tên chỉ khác chữ hoa là cùng một tệp trên Windows.
    for (const c of todo.filter((c) => c.kind === 'new')) await attempt(c, (file) => rm(file, { force: true }));
    const oldDirs = new Set(before.dirs);
    for (const d of after.dirs.filter((d) => !oldDirs.has(d)).sort((a, b) => b.length - a.length))
      await guard(folder, d).then((file) => rmdir(file)).catch(() => {});
    for (const d of before.dirs) await guard(folder, d).then((file) => mkdir(file, { recursive: true })).catch(() => {});
    for (const c of todo.filter((c) => c.kind !== 'new'))
      await attempt(c, async (file) => {
        const f = was.get(c.p)!;
        const temp = file + '.' + randomUUID().slice(0, 8) + '.tmp';
        await mkdir(path.dirname(file), { recursive: true });
        try {
          await copyFile(this.blob(f.h!), temp);
          await utimes(temp, new Date(), new Date(f.m));
          await replaceFile(temp, file);
        } catch (e) {
          await rm(temp, { force: true });
          throw e;
        }
      });
    return { changed: [], failed, done: todo.length - failed.length };
  }
}

export class TooBig extends Error {}

export function changesOf(before: Shot, after: Shot): Change[] {
  const was = new Map(before.files.map((f) => [f.p, f]));
  const now = new Map(after.files.map((f) => [f.p, f]));
  const out: Change[] = [];
  for (const f of after.files) {
    const o = was.get(f.p);
    if (!o) out.push({ p: f.p, kind: 'new', undo: Boolean(f.h) });
    else if (o.h && f.h ? o.h !== f.h : o.s !== f.s || o.m !== f.m) out.push({ p: f.p, kind: 'edit', undo: Boolean(o.h && f.h) });
  }
  for (const f of before.files) if (!now.has(f.p)) out.push({ p: f.p, kind: 'gone', undo: Boolean(f.h) });
  return out.sort((a, b) => a.p.localeCompare(b.p));
}
