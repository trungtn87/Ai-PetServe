import type { Launcher } from '../autostart.js';
import { UsageError, type Io } from './types.js';

/** Cách Z Desk đang được chạy: bản .exe, hoặc node cộng cli.js. */
export function launcherOf(io: Io): Launcher {
  if (io.launcher) return io.launcher;
  const script = process.argv[1];
  if (!script) throw new UsageError('Không biết Z Desk đang chạy từ đâu.');
  return { kind: 'node', node: process.execPath, script };
}
