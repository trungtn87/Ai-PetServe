import { readFile } from 'node:fs/promises';
import { redact } from './agent/driveMemory.js';
import { SecretStore, type Protector } from './agent/secrets.js';
import { loadConfig } from './config.js';
import type { Io } from './features/types.js';
import { readControl } from './remote/control.js';
import type { RemoteState } from './remote/state.js';

/** Đọc trạng thái mà không tạo khóa nếu chưa ghép cặp. */
async function remoteSecrets(file: string): Promise<string[]> {
  try {
    const state = JSON.parse(await readFile(file, 'utf8')) as RemoteState;
    const control = await readControl(file);
    return [state.desk.privateKey, state.pending?.token ?? '', state.lastRemote?.id ?? '', control?.token ?? ''];
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return [];
    throw error;
  }
}

export const STORE_ERROR_NOTICE = 'Không đọc được kho khóa của Z Desk. Nhật ký tạm chỉ che bí mật theo mẫu.';

/** Cùng một hàng đợi cho stdout và stderr. Chờ lọc xong cả dòng cuối khi thoát. */
export function maskedLog(configPath: string, io: Pick<Io, 'out' | 'err'>, protector?: Protector) {
  let store: SecretStore | undefined;
  let queue = Promise.resolve();

  async function clean(line: string): Promise<string> {
    const config = await loadConfig(configPath);
    // SecretStore làm mới khi tệp khóa thay đổi.
    if (store?.file !== config.agent.secretsFile) store = new SecretStore(config.agent.secretsFile, protector);
    const [gemini, claude, remote] = await Promise.all([
      store.get('gemini'),
      store.get('claude'),
      config.remote ? remoteSecrets(config.remote.stateFile) : [],
    ]);
    return redact(line, [gemini ?? '', claude ?? '', ...remote]);
  }

  // Báo một lần cho mỗi đợt kho khóa lỗi, để Owner biết vì sao nhật ký chỉ che theo mẫu.
  let noticed = false;

  function sink(write: (line: string) => void) {
    return (line: string) => {
      queue = queue.then(async () => {
        let text: string;
        try {
          text = await clean(line);
          noticed = false;
        } catch {
          // Kho khóa hoặc tệp cấu hình lỗi: vẫn ghi dòng, chỉ che theo mẫu.
          if (!noticed) write(STORE_ERROR_NOTICE);
          noticed = true;
          text = redact(line);
        }
        write(text);
      }).catch(() => {
        // Lỗi đầu ra không được làm hỏng lệnh đã chạy hoặc ngắt hàng đợi.
      });
      return queue;
    };
  }
  return { out: sink(io.out), err: sink(io.err), flush: () => queue };
}
