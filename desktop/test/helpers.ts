import { mkdtemp, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { main } from '../src/app.js';

/** Đường dẫn bản đã biên dịch của server giả (dist/test/fixtures/fake-server.js). */
export const FAKE_SERVER = path.join(path.dirname(fileURLToPath(import.meta.url)), 'fixtures', 'fake-server.js');

export function fakeServer(extra: Record<string, unknown> = {}): Record<string, unknown> {
  return { command: process.execPath, args: [FAKE_SERVER], timeoutMs: 5_000, ...extra };
}

export async function writeConfig(servers: Record<string, unknown>): Promise<string> {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-test-'));
  const file = path.join(dir, 'zdesk.config.json');
  await writeFile(file, JSON.stringify({ servers }, null, 2));
  return file;
}

export interface Run {
  code: number;
  out: string;
  err: string;
}

export async function run(argv: string[]): Promise<Run> {
  const out: string[] = [];
  const err: string[] = [];
  const code = await main(argv, { out: (l) => out.push(l), err: (l) => err.push(l), env: {} });
  return { code, out: out.join('\n'), err: err.join('\n') };
}
