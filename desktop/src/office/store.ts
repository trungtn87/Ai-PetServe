import { createHash, randomUUID } from 'node:crypto';
import { mkdir, open, readFile, rename, unlink, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import { dispatch, type IncomingTask } from './dispatch.js';
import { defaultProtector, type Protector } from '../agent/secrets.js';
import { serializeFile } from '../serialize.js';
import { OfficeError, newOffice, officeSchema, officeView, updateOffice, type Office } from './model.js';

export function officeFile(config: string) {
  if (process.platform !== 'win32') return path.resolve(config) + '.office';
  if (!process.env.LOCALAPPDATA) throw new Error('Thiếu thư mục dữ liệu Windows.');
  const hash = createHash('sha256').update(path.resolve(config).toLowerCase()).digest('hex');
  return path.join(process.env.LOCALAPPDATA, 'PetServe', 'ZDesk', hash, 'office.v1');
}

type Task = Office['projects'][number]['tasks'][number];

export function taskHash(task: Task) {
  return createHash('sha256').update(JSON.stringify([task.id, task.title, task.detail, task.memberId])).digest('hex');
}

export function officeFor(config: string) {
  return new OfficeStore(officeFile(config), undefined, path.join(path.dirname(config), 'zdesk.office-names.json'));
}

async function optionalFile(file: string) {
  try { return await readFile(file, 'utf8'); }
  catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return undefined;
    throw error;
  }
}

export class OfficeStore {
  constructor(
    readonly file: string,
    private readonly protection: Protector = defaultProtector(),
    private readonly namesFile?: string,
  ) {}

  // ui và serve là hai tiến trình riêng. Giữ khóa từ trước lúc đọc
  // đến sau khi đổi tên tệp, cả lúc khởi tạo sổ lần đầu.
  private async exclusive<T>(run: () => Promise<T>) {
    const lock = this.file + '.lock';
    await mkdir(path.dirname(this.file), { recursive: true, mode: 0o700 });
    const deadline = Date.now() + 8_000;
    for (;;) {
      let handle;
      try { handle = await open(lock, 'wx', 0o600); }
      catch (e) {
        if ((e as NodeJS.ErrnoException).code !== 'EEXIST') throw e;
        if (Date.now() > deadline) throw new OfficeError('Sổ đang được ghi. Thử lại sau hoặc kiểm tra tệp khóa .lock nếu PC đã dừng đột ngột.');
        await sleep(50);
        continue;
      }
      try { return await run(); }
      finally { await handle.close(); await unlink(lock); }
    }
  }

  private async read(locked = false): Promise<Office> {
    const raw = await optionalFile(this.file);
    if (raw === undefined) {
      if (!locked) return this.exclusive((): Promise<Office> => this.read(true));
      const starter = this.namesFile ? await optionalFile(this.namesFile) : undefined;
      const data = newOffice(starter === undefined ? undefined : JSON.parse(starter));
      await this.write(data);
      return data;
    }
    const packet = JSON.parse(raw);
    if (packet.version !== 1 || packet.kind !== this.protection.kind || typeof packet.data !== 'string') {
      throw new Error('Không mở được sổ văn phòng.');
    }
    // Truyền chuỗi ASCII qua PowerShell để giữ nguyên tiếng Việt trên Windows.
    const json = Buffer.from(await this.protection.unprotect(packet.data), 'base64').toString('utf8');
    return officeSchema.parse(JSON.parse(json));
  }

  private async write(data: Office) {
    const payload = Buffer.from(JSON.stringify(data), 'utf8').toString('base64');
    const packet = { version: 1, kind: this.protection.kind, data: await this.protection.protect(payload) };
    const temp = this.file + '.' + randomUUID() + '.tmp';
    await mkdir(path.dirname(this.file), { recursive: true, mode: 0o700 });
    try {
      await writeFile(temp, JSON.stringify(packet), { mode: 0o600, flag: 'wx', flush: true });
      await rename(temp, this.file);
    } catch (e) {
      await unlink(temp).catch(() => {});
      throw e;
    }
  }

  view(projectId?: unknown) {
    return serializeFile(this.file, async () => officeView(await this.read(), projectId));
  }

  save(command: unknown) {
    return this.change(data => updateOffice(data, command));
  }

  receive(input: IncomingTask) {
    return this.change(data => {
      const { task, ...receipt } = dispatch(data, input);
      return { ...receipt, hash: task ? taskHash(task) : undefined };
    });
  }

  // Không ghi đè việc người dùng vừa sửa trong cửa sổ khác.
  transition(run: { projectId: string; taskId: string; taskHash: string }, from: Task['status'], to: Task['status']) {
    return this.change(data => {
      const project = data.projects.find(p => p.id === run.projectId);
      const item = project?.tasks.find(t => t.id === run.taskId);
      if (!item || item.status !== from || taskHash(item) !== run.taskHash) return false;
      if (from !== to) { item.status = to; data.revision++; }
      return true;
    });
  }

  private change<T>(run: (data: Office) => T) {
    return serializeFile(this.file, () => this.exclusive(async () => {
      const data = await this.read(true);
      const before = data.revision;
      const receipt = run(data);
      if (before !== data.revision) await this.write(data);
      return receipt;
    }));
  }
}
