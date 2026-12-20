import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { mkdir, readFile, rename, stat, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { serializeFile } from '../serialize.js';
import { WINDOWS_POWERSHELL } from '../windowsPowerShell.js';

export type SecretName = 'gemini' | 'claude';

/** Cách khóa được bảo vệ trên đĩa. */
export interface Protector {
  /** "dpapi": mã hóa bằng tài khoản Windows. "none": chỉ chặn người khác đọc tệp (máy không phải Windows). */
  kind: 'dpapi' | 'none';
  protect: (plain: string) => Promise<string>;
  unprotect: (stored: string) => Promise<string>;
}

interface SecretsFile {
  v: 1;
  protection: Protector['kind'];
  keys: Partial<Record<SecretName, string>>;
}

const DPAPI_PROTECT = [
  'Add-Type -AssemblyName System.Security',
  '$t = [Console]::In.ReadToEnd().Trim()',
  '$b = [Text.Encoding]::UTF8.GetBytes($t)',
  "$p = [Security.Cryptography.ProtectedData]::Protect($b, $null, 'CurrentUser')",
  '[Console]::Out.Write([Convert]::ToBase64String($p))',
].join('; ');

const DPAPI_UNPROTECT = [
  'Add-Type -AssemblyName System.Security',
  '$t = [Console]::In.ReadToEnd().Trim()',
  "$b = [Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($t), $null, 'CurrentUser')",
  '[Console]::Out.Write([Text.Encoding]::UTF8.GetString($b))',
].join('; ');

/**
 * Chạy PowerShell và đưa dữ liệu qua stdin, để khóa không bao giờ nằm trên dòng lệnh
 * (dòng lệnh của tiến trình thì chương trình khác trên máy đọc được).
 */
export function runPowerShellWithInput(script: string, input: string, timeoutMs = 20_000): Promise<string> {
  const encoded = Buffer.from(script, 'utf16le').toString('base64');
  return new Promise((resolve, reject) => {
    const child = spawn(WINDOWS_POWERSHELL, ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encoded], {
      windowsHide: true,
      stdio: ['pipe', 'pipe', 'pipe'],
    });
    let out = '';
    let err = '';
    const timer = setTimeout(() => child.kill(), timeoutMs);
    child.stdout.setEncoding('utf8').on('data', (c: string) => (out += c));
    child.stderr.setEncoding('utf8').on('data', (c: string) => (err += c));
    child.on('error', (e) => {
      clearTimeout(timer);
      reject(e);
    });
    child.on('close', (code) => {
      clearTimeout(timer);
      if (code === 0) resolve(out.trim());
      else reject(new Error(`PowerShell thoát mã ${String(code)}${err ? `: ${err.split(/\r?\n/)[0]}` : ''}`));
    });
    child.stdin.on('error', () => {});
    child.stdin.end(input, 'utf8');
  });
}

export const dpapiProtector: Protector = {
  kind: 'dpapi',
  protect: (plain) => runPowerShellWithInput(DPAPI_PROTECT, plain),
  unprotect: (stored) => runPowerShellWithInput(DPAPI_UNPROTECT, stored),
};

export const plainProtector: Protector = {
  kind: 'none',
  protect: async (plain) => Buffer.from(plain, 'utf8').toString('base64'),
  unprotect: async (stored) => Buffer.from(stored, 'base64').toString('utf8'),
};

export function defaultProtector(platform: NodeJS.Platform = process.platform): Protector {
  return platform === 'win32' ? dpapiProtector : plainProtector;
}

export class SecretError extends Error {}

/**
 * Giữ khóa Gemini và Claude của Owner trong một tệp cạnh cấu hình, ngoài Git.
 * Trên Windows, khóa được mã hóa bằng DPAPI: chỉ tài khoản Windows đã lưu mới giải mã được.
 * Khóa không bao giờ được ghi ra log, tệp việc hay câu trả lời gửi điện thoại.
 */
export class SecretStore {
  private snapshot?: { version: string; data: SecretsFile; keys: Map<string, string> };

  constructor(
    readonly file: string,
    private readonly protector: Protector = defaultProtector(),
  ) {}

  get protection(): Protector['kind'] {
    return this.protector.kind;
  }

  private async read(): Promise<SecretsFile> {
    try {
      const data = JSON.parse(await readFile(this.file, 'utf8')) as SecretsFile;
      if (data.v !== 1 || typeof data.keys !== 'object' || data.keys === null) throw new Error('sai dạng');
      return data;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return { v: 1, protection: this.protector.kind, keys: {} };
      throw new SecretError(`Tệp khóa ${this.file} hỏng. Xóa tệp này rồi nhập lại khóa trong cửa sổ Z Desk.`);
    }
  }

  private current() {
    return serializeFile(this.file, () => this.loadSnapshot());
  }

  private async loadSnapshot() {
    try {
      const info = await stat(this.file, { bigint: true });
      const version = `${info.ino}:${info.mtimeNs}:${info.size}`;
      if (this.snapshot?.version === version) return this.snapshot;
      this.snapshot = { version, data: await this.read(), keys: new Map<string, string>() };
      return this.snapshot;
    } catch (error) {
      this.snapshot = undefined;
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') {
        const data: SecretsFile = { v: 1, protection: this.protector.kind, keys: {} };
        return { data, keys: new Map<string, string>() };
      }
      if (error instanceof SecretError) throw error;
      throw new SecretError('Không đọc được tệp khóa. Kiểm tra quyền truy cập của Z Desk.');
    }
  }

  private async write(data: SecretsFile): Promise<void> {
    await mkdir(path.dirname(this.file), { recursive: true });
    const tmp = `${this.file}.${process.pid}.${randomBytes(4).toString('hex')}.tmp`;
    await writeFile(tmp, `${JSON.stringify(data, null, 2)}\n`, { mode: 0o600 });
    await rename(tmp, this.file);
    this.snapshot = undefined;
  }

  /** Khóa nào đã lưu (không trả giá trị). */
  async status(): Promise<Record<SecretName, boolean>> {
    const { data } = await this.current();
    return { gemini: Boolean(data.keys.gemini), claude: Boolean(data.keys.claude) };
  }

  async set(name: SecretName, value: string): Promise<void> {
    const key = value.trim();
    if (key.length < 10 || key.length > 300 || /\s/.test(key)) throw new SecretError('Khóa không đúng dạng: cần một chuỗi liền, không có dấu cách.');
    return serializeFile(this.file, () => this.saveKey(name, key));
  }

  private async saveKey(name: SecretName, key: string): Promise<void> {
    const data = await this.read();
    if (data.protection !== this.protector.kind) data.keys = {};
    data.protection = this.protector.kind;
    let stored: string;
    try {
      stored = await this.protector.protect(key);
    } catch (error) {
      throw new SecretError(`Không mã hóa được khóa: ${(error as Error).message}`);
    }
    data.keys[name] = stored;
    await this.write(data);
  }

  async remove(name: SecretName): Promise<void> {
    return serializeFile(this.file, async () => {
      const data = await this.read();
      delete data.keys[name];
      await this.write(data);
    });
  }

  /** Giải mã khóa khi cần gọi model. Trả về undefined nếu chưa lưu. */
  async get(name: SecretName): Promise<string | undefined> {
    const { data, keys } = await this.current();
    const stored = data.keys[name];
    if (!stored) return undefined;
    if (data.protection !== this.protector.kind) {
      throw new SecretError('Khóa được lưu trên máy hoặc tài khoản khác. Nhập lại khóa trong cửa sổ Z Desk.');
    }
    const cached = keys.get(stored);
    if (cached) return cached;
    let plain: string;
    try {
      plain = await this.protector.unprotect(stored);
    } catch {
      throw new SecretError('Không giải mã được khóa (có thể đã lưu bằng tài khoản Windows khác). Nhập lại khóa trong cửa sổ Z Desk.');
    }
    keys.set(stored, plain);
    return plain;
  }
}
