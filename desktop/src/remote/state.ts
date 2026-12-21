import { randomBytes } from 'node:crypto';
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { serializeFile } from '../serialize.js';
import { b64url, generateSigningPair, type Ed25519Pair } from './crypto.js';

/** Một điện thoại đã ghép cặp. Chỉ giữ khóa công khai, không giữ bí mật của điện thoại. */
export interface PairedDevice {
  id: string;
  name: string;
  signKey: string;
  pairedAt: string;
}

export interface PendingPairing {
  token: string;
  expiresAt: number;
}

export interface RemoteState {
  v: 1;
  deskName: string;
  /** Khóa ký của Z Desk, để điện thoại kiểm tra câu trả lời đúng là của máy này. */
  desk: Ed25519Pair;
  devices: PairedDevice[];
  pending?: PendingPairing;
  /** ID UltraViewer hoặc RustDesk đọc được lần gần nhất (không bao giờ có mật khẩu). */
  lastRemote?: LastRemote;
  /** Mã cục bộ cho zdesk notify trên chính máy này (không bao giờ gửi ra ngoài). */
  localCode?: string;
}

export interface LastRemote {
  provider: 'ultraviewer' | 'rustdesk';
  id: string;
  /** Lúc đọc được (ms). */
  at: number;
}

export const PAIRING_TTL_MS = 5 * 60_000;
export const MAX_DEVICES = 5;

/**
 * Tệp trạng thái nằm cạnh cấu hình, không đưa vào Git. Ghi bằng tệp tạm rồi đổi tên
 * để lỗi giữa chừng không làm hỏng danh sách đã ghép cặp.
 */
export class StateStore {
  constructor(readonly file: string) {}

  exclusive<T>(action: () => Promise<T>): Promise<T> {
    return serializeFile(this.file, action);
  }

  async load(): Promise<RemoteState> {
    let text: string;
    try {
      text = await readFile(this.file, 'utf8');
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== 'ENOENT') throw error;
      const fresh: RemoteState = { v: 1, deskName: os.hostname(), desk: generateSigningPair(), devices: [] };
      await this.save(fresh);
      return fresh;
    }
    const state = JSON.parse(text) as RemoteState;
    if (state.v !== 1 || !state.desk?.publicKey || !Array.isArray(state.devices)) {
      throw new Error(`Tệp ${this.file} không đúng dạng. Đổi tên tệp này để Z Desk tạo lại, rồi ghép cặp lại điện thoại.`);
    }
    return state;
  }

  async save(state: RemoteState): Promise<void> {
    await mkdir(path.dirname(this.file), { recursive: true });
    const tmp = `${this.file}.${process.pid}.${randomBytes(4).toString('hex')}.tmp`;
    await writeFile(tmp, `${JSON.stringify(state, null, 2)}\n`, { mode: 0o600 });
    await rename(tmp, this.file);
  }

  /** Mở một lượt ghép cặp mới, mã cũ chưa dùng bị thay. */
  async openPairing(now = Date.now()): Promise<{ state: RemoteState; pending: PendingPairing }> {
    return this.exclusive(async () => {
      const state = await this.load();
      const pending = { token: b64url(randomBytes(16)), expiresAt: now + PAIRING_TTL_MS };
      state.pending = pending;
      await this.save(state);
      return { state, pending };
    });
  }

  /** Nhớ ID vừa đọc được. Chỉ nhận ID, không nhận mật khẩu. */
  async rememberRemote(provider: LastRemote['provider'], id: string, at = Date.now()): Promise<LastRemote> {
    return this.exclusive(async () => {
      const state = await this.load();
      state.lastRemote = { provider, id, at };
      await this.save(state);
      return state.lastRemote;
    });
  }

  /** Mã cục bộ cho chương trình trên máy này đẩy thông báo. Tạo một lần, giữ trong tệp trạng thái (chỉ chủ đọc được). */
  async localCode(): Promise<string> {
    return this.exclusive(async () => {
      const state = await this.load();
      if (!state.localCode) {
        state.localCode = b64url(randomBytes(24));
        await this.save(state);
      }
      return state.localCode;
    });
  }

  async removeDevice(id: string): Promise<boolean> {
    return this.exclusive(async () => {
      const state = await this.load();
      const before = state.devices.length;
      state.devices = state.devices.filter((d) => d.id !== id);
      if (state.devices.length === before) return false;
      await this.save(state);
      return true;
    });
  }
}
