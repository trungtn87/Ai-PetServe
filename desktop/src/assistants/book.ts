import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { defaultProtector, type Protector } from '../agent/secrets.js';
import { serializeFile } from '../serialize.js';

export type Provider = 'antigravity' | 'codex';
export interface Settings {
  enabled: boolean;
  provider: Provider;
  allowed: Provider[];
  model: string;
  revision: number;
}
export interface Profile {
  id: string;
  version: number;
  name: string;
  role: string;
  instructions: string;
  format: string;
  active: boolean;
  phone: boolean;
  telegram: boolean;
  provider: Provider | 'default';
}
export interface Proposal {
  target?: string;
  id: string;
  owner: string;
  profile: Profile;
  expires: number;
}
export interface Draft {
  id: string;
  root: string;
  parent?: string;
  version: number;
  owner: string;
  created: number;
  agent: Profile;
  provider: Provider;
  model: string;
  revision: number;
  source: string;
  feedback?: string;
  state: 'queued' | 'running' | 'cancelled' | 'failed' | 'interrupted' | 'done';
  review?: 'pending' | 'approved' | 'discarded' | 'replaced';
  result?: string;
  error?: string;
  delivery?: 'pending' | 'check' | 'sent';
}
export interface Pair {
  user: number;
  chat: number;
  name: string;
  check: string;
  owner: string;
}
export interface Button {
  id: string;
  owner: string;
  expires: number;
  action: 'submit' | 'revise' | 'review' | 'teach' | 'feedback' | 'cancel';
  params: Record<string, unknown>;
}
export interface GroupChat {
  chat: number;
  title: string;
}
export type GroupLink = { id: string; projectId: string; since: number } & (
  | { state: 'waiting'; code: string; expires: number; candidate?: GroupChat }
  | { state: 'linked'; group: GroupChat; auto?: { id: string; revision: number; since: number } }
);
export interface Bot {
  groups?: GroupLink[];
  canJoinGroups?: boolean;
  token?: string;
  name?: string;
  botId?: number;
  since?: number;
  offset?: number;
  code?: string;
  attempts?: number;
  expires?: number;
  candidate?: Pair;
  pair?: Pair;
  buttons: Button[];
  awaiting?: Button;
}
// Bản nháp văn phòng chỉ đọc từ PC, không tham gia danh sách báo cáo từ xa.
export interface OfficeRun {
  id: string;
  projectId: string;
  taskId: string;
  taskHash: string;
  previousStatus: 'todo' | 'doing' | 'review';
  name: string;
  created: number;
  provider: Provider;
  model: string;
  revision: number;
  autoId?: string;
  state: 'queued' | 'running' | 'ready' | 'approved' | 'cancelled' | 'failed' | 'interrupted';
  result?: string;
  error?: string;
}
export interface Book {
  officeRuns?: OfficeRun[];
  v: 1;
  seq: number;
  settings: Settings;
  profiles: Profile[];
  proposals: Proposal[];
  drafts: Draft[];
  receipts: { key: string; id: string; at: number }[];
  bot: Bot;
}
export const uid = () => randomBytes(16).toString('hex');
function initial(): Book {
  return {
    v: 1,
    seq: 0,
    settings: { enabled: false, provider: 'antigravity', allowed: ['antigravity', 'codex'], model: '', revision: 1 },
    profiles: [],
    drafts: [],
    proposals: [],
    receipts: [],
    bot: { buttons: [] },
  };
}

// Một tiến trình serve giữ bản chính. DPAPI chỉ bọc khóa ngẫu nhiên, không đưa cả sổ qua PowerShell.
export class BookStore {
  private data?: Book;
  private key?: Buffer;
  private wrapped?: string;
  constructor(
    readonly file: string,
    private readonly protection: Protector = defaultProtector(),
  ) {}
  get protected() {
    return this.protection.kind === 'dpapi';
  }

  private async load(): Promise<Book> {
    if (this.data) return this.data;
    let contents: string;
    try {
      contents = await readFile(this.file, 'utf8');
    } catch (e) {
      if ((e as NodeJS.ErrnoException).code === 'ENOENT') return (this.data = initial());
      throw e;
    }
    const packet = JSON.parse(contents);
    if (packet.v !== 1 || packet.kind !== this.protection.kind) throw new Error('Không mở được sổ trợ lý.');
    const key = Buffer.from(await this.protection.unprotect(packet.key), 'base64');
    const cipher = createDecipheriv('aes-256-gcm', key, Buffer.from(packet.iv, 'base64'));
    cipher.setAuthTag(Buffer.from(packet.tag, 'base64'));
    const data = JSON.parse(Buffer.concat([cipher.update(Buffer.from(packet.data, 'base64')), cipher.final()]).toString());
    if (data.v !== 1) throw new Error('Sổ trợ lý khác phiên bản.');
    this.key = key;
    this.wrapped = packet.key;
    return (this.data = data);
  }

  read<T>(select: (data: Book) => T) {
    return serializeFile(this.file, async () => structuredClone(select(await this.load())));
  }

  update<T>(change: (data: Book) => T) {
    return serializeFile(this.file, async () => {
      const data = structuredClone(await this.load());
      const value = change(data);
      if (!this.key) {
        const key = randomBytes(32);
        this.wrapped = await this.protection.protect(key.toString('base64'));
        this.key = key;
      }
      const iv = randomBytes(12);
      const cipher = createCipheriv('aes-256-gcm', this.key, iv);
      const encrypted = Buffer.concat([cipher.update(JSON.stringify(data)), cipher.final()]);
      const packet = {
        v: 1,
        kind: this.protection.kind,
        key: this.wrapped,
        iv: iv.toString('base64'),
        tag: cipher.getAuthTag().toString('base64'),
        data: encrypted.toString('base64'),
      };
      await mkdir(path.dirname(this.file), { recursive: true, mode: 0o700 });
      const tmp = this.file + '.' + uid() + '.tmp';
      await writeFile(tmp, JSON.stringify(packet), { mode: 0o600, flag: 'wx', flush: true });
      await rename(tmp, this.file);
      this.data = data;
      return structuredClone(value);
    });
  }
}
