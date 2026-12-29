import { createHash, randomUUID } from 'node:crypto';
import { mkdir, readFile, rename, unlink, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { defaultProtector, type Protector } from '../agent/secrets.js';
import { serializeFile } from '../serialize.js';
import { newOffice, officeSchema, officeView, updateOffice, type Office } from './model.js';

export function officeFile(config: string) {
  if (process.platform !== 'win32') return path.resolve(config) + '.office';
  if (!process.env.LOCALAPPDATA) throw new Error('Thiếu thư mục dữ liệu Windows.');
  const hash = createHash('sha256').update(path.resolve(config).toLowerCase()).digest('hex');
  return path.join(process.env.LOCALAPPDATA, 'PetServe', 'ZDesk', hash, 'office.v1');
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

  private async read() {
    const raw = await optionalFile(this.file);
    if (raw === undefined) {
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
    return serializeFile(this.file, async () => {
      const data = await this.read();
      const receipt = updateOffice(data, command);
      await this.write(data);
      return receipt;
    });
  }
}
