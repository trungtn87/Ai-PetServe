import { execFile, spawn } from 'node:child_process';

export interface RunResult {
  code: number;
  stdout: string;
  stderr: string;
}

/** Chạy một chương trình, không qua shell. Tách riêng để test thay bằng bản giả. */
export type Runner = (
  file: string,
  args: string[],
  options?: { timeoutMs?: number; detached?: boolean; signal?: AbortSignal; env?: NodeJS.ProcessEnv },
) => Promise<RunResult>;

export const runProcess: Runner = (file, args, options = {}) => {
  const env = options.env ? { ...process.env, ...options.env } : process.env;
  if (options.detached) {
    return new Promise((resolve) => {
      const child = spawn(file, args, { env, detached: true, stdio: 'ignore', windowsHide: false });
      child.once('error', (error) => resolve({ code: 127, stdout: '', stderr: error.message }));
      child.once('spawn', () => {
        child.unref();
        resolve({ code: 0, stdout: '', stderr: '' });
      });
    });
  }
  return new Promise((resolve) => {
    execFile(
      file,
      args,
      { env, timeout: options.timeoutMs ?? 20_000, signal: options.signal, windowsHide: true, maxBuffer: 4 * 1024 * 1024, encoding: 'utf8' },
      (error, stdout, stderr) => {
        const err = error as (NodeJS.ErrnoException & { code?: number | string }) | null;
        let code = 0;
        if (err) code = typeof err.code === 'number' ? err.code : err.code === 'ENOENT' ? 127 : 1;
        resolve({ code, stdout: String(stdout), stderr: err && !stderr ? err.message : String(stderr) });
      },
    );
  });
};
