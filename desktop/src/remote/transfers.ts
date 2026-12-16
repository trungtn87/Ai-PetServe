import { createHash, randomUUID } from 'node:crypto';
import { createReadStream, createWriteStream } from 'node:fs';
import { pipeline } from 'node:stream/promises';
import type { Readable } from 'node:stream';
import { copyFile, mkdir, open, readFile, readdir, rename, rm, stat, writeFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import path from 'node:path';
import { RemoteError } from './errors.js';
import { runProcess, type Runner } from './runner.js';
import { musicToolPaths } from './music-tools.js';

export const CHUNK = 1024 * 1024;
interface Entry {
  id: string;
  device: string;
  direction: 'upload' | 'offer' | 'music';
  name: string;
  size: number;
  sha: string;
  state: 'queued' | 'ready' | 'done' | 'failed' | 'cancelled';
  url?: string;
  error?: string;
  destination?: string;
}
function fail(message: string): never {
  throw new RemoteError('BAD_REQUEST', message);
}
function safeName(v: unknown): string {
  if (
    typeof v !== 'string' ||
    !v.trim() ||
    v.length > 180 ||
    /[<>:"/\\|?*\x00-\x1f]/.test(v) ||
    /[. ]$/.test(v) ||
    /^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)/i.test(v)
  )
    fail('Tên tệp không hợp lệ.');
  return v;
}
export function youtubeLink(value: unknown): string {
  let url: URL;
  try {
    url = new URL(String(value));
  } catch {
    return fail('Liên kết YouTube không hợp lệ.');
  }
  const hosts = ['www.youtube.com', 'youtube.com', 'm.youtube.com', 'music.youtube.com'];
  const id =
    url.hostname === 'youtu.be'
      ? url.pathname.slice(1)
      : hosts.includes(url.hostname)
        ? url.pathname === '/watch'
          ? url.searchParams.get('v')
          : /^\/(?:shorts|live)\/([^/]+)$/.exec(url.pathname)?.[1]
        : null;
  if (url.protocol !== 'https:' || !id || !/^[\w-]{11}$/.test(id)) return fail('Cần link HTTPS của một video YouTube.');
  return 'https://www.youtube.com/watch?v=' + id;
}
export async function shaFile(file: string) {
  const hash = createHash('sha256');
  for await (const block of createReadStream(file)) hash.update(block);
  return hash.digest('hex');
}
export const shaBytes = (data: Buffer) => createHash('sha256').update(data).digest('hex');

export class Transfers {
  private locks = new Set<string>();
  private downloads = new Map<string, AbortController>();
  constructor(
    private root: string,
    private runner: Runner = runProcess,
    private inbox = path.join(homedir(), 'Downloads', 'Z Desk'),
  ) {}
  async inboxFolder(): Promise<string> {
    try {
      return (await readFile(path.join(this.root, 'inbox.txt'), 'utf8')).trim() || this.inbox;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== 'ENOENT') throw error;
      return this.inbox;
    }
  }
  async setInbox(folder: string) {
    if (!path.isAbsolute(folder) || !(await stat(folder)).isDirectory()) fail('Thư mục nhận không hợp lệ.');
    await mkdir(this.root, { recursive: true });
    const tmp = path.join(this.root, randomUUID() + '.tmp');
    await writeFile(tmp, folder);
    await rename(tmp, path.join(this.root, 'inbox.txt'));
  }
  private folder(device: string, id: string) {
    if (!/^[\w-]{8,64}$/.test(device) || !/^[\da-f-]{36}$/i.test(id)) fail('Mã chuyển tệp sai.');
    return path.join(this.root, device, id);
  }
  private async save(e: Entry) {
    const dir = this.folder(e.device, e.id);
    const tmp = path.join(dir, randomUUID() + '.tmp');
    await writeFile(tmp, JSON.stringify(e));
    await rename(tmp, path.join(dir, 'entry.json'));
  }
  private async entry(dir: string): Promise<Entry | undefined> {
    try {
      return JSON.parse(await readFile(path.join(dir, 'entry.json'), 'utf8'));
    } catch (err) {
      if ((err as NodeJS.ErrnoException).code === 'ENOENT') return;
      throw err;
    }
  }
  async offer(device: string, file: string) {
    if (!(await stat(file)).isFile()) fail('Hãy chọn tệp.');
    return this.offerStream(device, path.basename(file), createReadStream(file));
  }
  async offerStream(device: string, filename: string, input: Readable) {
    const id = randomUUID(),
      dir = this.folder(device, id);
    const name = safeName(filename);
    await mkdir(dir, { recursive: true });
    const blob = path.join(dir, 'data');
    try {
      await pipeline(input, createWriteStream(blob, { flags: 'wx' }));
    } catch (error) {
      await rm(dir, { recursive: true, force: true });
      throw error;
    }
    await this.save({
      id,
      device,
      direction: 'offer',
      name,
      state: 'ready',
      size: (await stat(blob)).size,
      sha: await shaFile(blob),
    });
    return id;
  }
  async run(device: string, action: string, p: Record<string, unknown>, body?: Buffer): Promise<unknown> {
    if (action === 'file.list') {
      const base = path.dirname(this.folder(device, '0'.repeat(36)));
      await mkdir(base, { recursive: true });
      const entries: Entry[] = [];
      for (const id of await readdir(base)) {
        const e = await this.entry(this.folder(device, id));
        if (e && e.state !== 'done' && e.state !== 'cancelled') {
          if (e.direction === 'music' && e.state === 'queued') this.startMusic(e);
          entries.push(e);
        }
      }
      return { entries };
    }
    const id = String(p.id),
      dir = this.folder(device, id),
      blob = path.join(dir, 'data');
    if (this.locks.has(dir)) throw new RemoteError('BUSY', 'Tệp đang được xử lý.', 409);
    this.locks.add(dir);
    try {
      let e = await this.entry(dir);
      if (!e && (action === 'file.create' || action === 'file.music')) {
        const music = action === 'file.music';
        const size = music ? 0 : Number(p.size),
          sha = music ? '' : String(p.sha);
        if (!Number.isSafeInteger(size) || size < 0 || (!music && !/^[a-f0-9]{64}$/.test(sha)))
          fail('Thông tin tệp sai.');
        e = {
          id,
          device,
          direction: music ? 'music' : 'upload',
          name: music ? 'Nhạc YouTube' : safeName(p.name),
          size,
          sha,
          state: music ? 'queued' : 'ready',
          url: music ? youtubeLink(p.url) : undefined,
        };
        await mkdir(dir, { recursive: true });
        if (!music) {
          e.destination = await this.inboxFolder();
          await writeFile(blob, Buffer.alloc(0));
        }
        await this.save(e);
      }
      if (!e) fail('Không tìm thấy tệp của thiết bị này.');
      if (action === 'file.cancel') {
        if (e.state !== 'done') {
          e.state = 'cancelled';
          await this.save(e);
          this.downloads.get(dir)?.abort();
          await rm(blob, { force: true });
        }
        return e;
      }
      if (e.state === 'cancelled' || e.state === 'done') return e;
      if (action === 'file.music' && e.direction === 'music') {
        if (e.state === 'failed') {
          e.state = 'queued';
          delete e.error;
          await this.save(e);
        }
        if (e.state === 'queued') this.startMusic(e);
        return e;
      }
      if (e.state !== 'ready') fail('Tệp chưa sẵn sàng.');
      if (action === 'file.ack' && e.direction !== 'upload' && p.sha === e.sha) {
        e.state = 'done';
        await this.save(e);
        await rm(blob, { force: true });
        return e;
      }
      const dest = path.join(e.destination ?? this.inbox, device, id, e.name);
      if (action === 'file.finish' && e.direction === 'upload') {
        const source = await stat(blob).then(
          () => blob,
          () => dest,
        );
        if ((await stat(source)).size !== e.size || (await shaFile(source)) !== e.sha)
          fail('Tệp nhận được không khớp SHA-256.');
        if (source === blob) {
          await mkdir(path.dirname(dest), { recursive: true });
          try {
            await rename(blob, dest);
          } catch (error) {
            if ((error as NodeJS.ErrnoException).code !== 'EXDEV') throw error;
            await copyFile(blob, dest + '.part');
            await rename(dest + '.part', dest);
            await rm(blob);
          }
        }
        e.state = 'done';
        await this.save(e);
        return e;
      }
      if (action === 'file.create' && e.direction === 'upload') {
        const offset = await stat(blob).then(
          (s) => s.size,
          async () => (await stat(dest)).size,
        );
        return { ...e, offset };
      }
      const offset = Number(p.offset);
      if (!Number.isSafeInteger(offset) || offset < 0 || offset >= e.size) fail('Vị trí chuyển sai.');
      if (action === 'file.read' && e.direction !== 'upload') {
        const f = await open(blob, 'r');
        try {
          const buf = Buffer.alloc(Math.min(CHUNK, e.size - offset));
          const { bytesRead } = await f.read(buf, 0, buf.length, offset);
          if (!bytesRead) fail('Tệp nguồn bị thiếu.');
          return buf.subarray(0, bytesRead);
        } finally {
          await f.close();
        }
      }
      if (
        action === 'file.write' &&
        e.direction === 'upload' &&
        body &&
        body.length &&
        body.length <= CHUNK &&
        offset + body.length <= e.size &&
        p.sha === shaBytes(body)
      ) {
        const f = await open(blob, 'a');
        try {
          if ((await f.stat()).size !== offset) fail('Cần đồng bộ lại vị trí chuyển.');
          await f.writeFile(body);
          await f.sync();
        } finally {
          await f.close();
        }
        return { offset: offset + body.length };
      }
      return fail('Lệnh chuyển tệp không hợp lệ.');
    } finally {
      this.locks.delete(dir);
    }
  }
  private startMusic(e: Entry) {
    const dir = this.folder(e.device, e.id);
    if (this.downloads.has(dir) || this.downloads.size >= 2) return;
    const controller = new AbortController();
    this.downloads.set(dir, controller);
    void this.download({ ...e }, dir, controller.signal)
      .catch(() => {})
      .finally(() => this.downloads.delete(dir));
  }
  private async download(e: Entry, dir: string, signal: AbortSignal) {
    try {
      const tools = await musicToolPaths(this.root);
      // yt-dlp.exe in tên bài ra stdout theo bảng mã của Windows, nên chữ Việt bị hỏng.
      // Ghi tên bài ra tệp UTF-8 rồi đọc lại.
      const titleFile = path.join(dir, 'title.txt');
      await rm(titleFile, { force: true });
      const res = await this.runner(
        tools?.exe ?? 'yt-dlp',
        [
          '--ignore-config',
          '--no-playlist',
          '--no-progress',
          '--no-warnings',
          ...(tools ? ['--js-runtimes', 'deno:' + tools.js] : []),
          '-f',
          'bestaudio[ext=m4a]/bestaudio',
          '--quiet',
          '--encoding',
          'utf-8',
          '--print-to-file',
          'after_move:title',
          titleFile,
          '-o',
          path.join(dir, 'track.%(ext)s'),
          '--',
          e.url!,
        ],
        { timeoutMs: 30 * 60_000, signal },
      );
      if (res.code !== 0)
        throw new Error(
          res.code === 127
            ? 'Cài yt-dlp trên PC và thêm vào PATH, rồi thử lại.'
            : 'PC chưa tải được âm thanh. Kiểm tra link và phiên bản yt-dlp.',
        );
      const file = (await readdir(dir)).find((n) => /^track\.(m4a|webm|opus|ogg|mp3|aac|flac|wav)$/i.test(n));
      if (!file) throw new Error('Không tìm thấy tệp âm thanh.');
      const printed = await readFile(titleFile, 'utf8').catch(() => res.stdout);
      await rm(titleFile, { force: true });
      const title =
        (printed.split(/\r?\n/).filter((l) => l.trim()).pop() ?? '')
          .trim()
          .replace(/[<>:"/\\|?*\x00-\x1f]/g, ' ')
          .trim()
          .slice(0, 140) || 'YouTube';
      e.name = 'YT - ' + title + path.extname(file);
      const src = path.join(dir, file);
      e.sha = await shaFile(src);
      e.size = (await stat(src)).size;
      if ((await this.entry(dir))?.state !== 'queued') {
        await rm(src, { force: true });
        return;
      }
      await rename(src, path.join(dir, 'data'));
      e.state = 'ready';
    } catch (err) {
      if ((await this.entry(dir))?.state !== 'queued') return;
      e.state = 'failed';
      e.error = err instanceof Error ? err.message : 'Lỗi tải nhạc.';
    } finally {
      if (signal.aborted) {
        for (const f of await readdir(dir)) if (f.startsWith('track.')) await rm(path.join(dir, f), { force: true });
      }
    }
    while (this.locks.has(dir)) await new Promise((r) => setTimeout(r, 10));
    this.locks.add(dir);
    try {
      if ((await this.entry(dir))?.state === 'queued') await this.save(e);
      else await rm(path.join(dir, 'data'), { force: true });
    } finally {
      this.locks.delete(dir);
    }
  }
}
