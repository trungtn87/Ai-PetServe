import path from 'node:path';

export const WINDOWS_POWERSHELL = path.win32.join(
  process.env.SystemRoot || 'C:\\Windows', 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe',
);
