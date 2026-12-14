import { createHash } from 'node:crypto';
import { createReadStream, createWriteStream } from 'node:fs';
import { access, mkdir, mkdtemp, rename, rm } from 'node:fs/promises';
import path from 'node:path';
import { pipeline } from 'node:stream/promises';
import { Readable } from 'node:stream';

import { runProcess } from './runner.js';

// Release assets from the upstream Windows x64 projects, verified before installation.
const assets = [
  [
    'yt-dlp.exe',
    'https://github.com/yt-dlp/yt-dlp/releases/download/2026.12.12/yt-dlp.exe',
    '4ecf269cf8d492df9a1e5c8b52658a2b531bb18cb7739045229707fa3d8c76b6',
  ],
  [
    'deno.zip',
    'https://github.com/denoland/deno/releases/download/v2.9.9/deno-x86_64-pc-windows-msvc.zip',
    'efdeb5d780faba02b4af2dddaaae6b360c188f97f0e43774df56e0240b7aeade',
  ],
] as const;
const version = '2026.12.12-deno2.9.9';
export async function musicToolPaths(root: string) {
  const folder = path.join(root, 'tools', version);
  const exe = path.join(folder, 'yt-dlp.exe'),
    js = path.join(folder, 'deno.exe');
  try {
    await Promise.all([access(exe), access(js)]);
    return { exe, js };
  } catch {
    return null;
  }
}
// Only invoked by the authenticated, loopback PC UI after a user click.
export async function installMusicTools(root: string) {
  if (await musicToolPaths(root)) return;
  if (process.platform !== 'win32' || process.arch !== 'x64')
    throw Error('Trên máy này hãy cài yt-dlp và Deno vào PATH.');
  const base = path.join(root, 'tools');
  await mkdir(base, { recursive: true });
  const temp = await mkdtemp(path.join(base, 'setup-'));
  try {
    for (const [name, url, digest] of assets) {
      const response = await fetch(url, { signal: AbortSignal.timeout(300000) });
      if (!response.ok || !response.body) throw Error('Không tải được bộ công cụ từ GitHub.');
      const file = path.join(temp, name);
      await pipeline(
        Readable.fromWeb(response.body as Parameters<typeof Readable.fromWeb>[0]),
        createWriteStream(file),
      );
      const hash = createHash('sha256');
      for await (const chunk of createReadStream(file)) hash.update(chunk);
      if (hash.digest('hex') !== digest) throw Error('Chữ ký băm của bộ tải không khớp.');
    }
    const zip = path.resolve(temp, 'deno.zip');
    const result = await runProcess('tar.exe', ['-xf', zip, '-C', path.resolve(temp)], { timeoutMs: 120000 });
    if (result.code !== 0) throw Error('Không giải nén được Deno.');
    await access(path.join(temp, 'deno.exe'));
    await rm(zip);
    try {
      await rename(temp, path.join(base, version));
    } catch (err) {
      if (!(await musicToolPaths(root))) throw err;
    }
  } finally {
    await rm(temp, { recursive: true, force: true });
  }
}
