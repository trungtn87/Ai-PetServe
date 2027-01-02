import { readdir, stat } from 'node:fs/promises';
import path from 'node:path';
import { WINDOWS_POWERSHELL } from '../windowsPowerShell.js';
import type { Runner } from './runner.js';

/** Tên tệp chạy của UltraViewer bản cài thường. */
export const ULTRAVIEWER_EXE = 'UltraViewer_Desktop.exe';

/** Cách xem tệp và thư mục, tách riêng để test thay bằng bản giả. */
export interface FileLookup {
  kind: (file: string) => Promise<'file' | 'dir' | undefined>;
  list: (dir: string) => Promise<string[]>;
}

export const realFiles: FileLookup = {
  kind: async (file) => {
    try {
      const s = await stat(file);
      return s.isDirectory() ? 'dir' : s.isFile() ? 'file' : undefined;
    } catch {
      return undefined;
    }
  },
  list: async (dir) => {
    try {
      return await readdir(dir);
    } catch {
      return [];
    }
  },
};

/**
 * Các chỗ UltraViewer hay được cài. Lấy theo biến môi trường của Windows, vì máy có thể
 * cài Windows ở ổ khác C: hoặc cài UltraViewer cho riêng một người dùng.
 */
export function defaultUltraViewerPaths(env: NodeJS.ProcessEnv = process.env): string[] {
  const roots = [env['ProgramFiles(x86)'], env.ProgramFiles, env.ProgramW6432, 'C:\\Program Files (x86)', 'C:\\Program Files'];
  const out: string[] = [];
  for (const root of roots) if (root) out.push(path.win32.join(root, 'UltraViewer', ULTRAVIEWER_EXE));
  if (env.LOCALAPPDATA) {
    out.push(path.win32.join(env.LOCALAPPDATA, 'Programs', 'UltraViewer', ULTRAVIEWER_EXE));
    out.push(path.win32.join(env.LOCALAPPDATA, 'UltraViewer', ULTRAVIEWER_EXE));
  }
  return [...new Map(out.map((p) => [p.toLowerCase(), p])).values()];
}

/** Bỏ dấu ngoặc kép và phần ",0" của biểu tượng trong registry. */
function cleanPath(raw: string): string {
  return raw.trim().replace(/^"(.*)"$/, '$1').replace(/,\s*-?\d+$/, '').replace(/^"(.*)"$/, '$1').trim();
}

/** Tìm tệp chạy UltraViewer trong một thư mục. Ưu tiên UltraViewer_Desktop.exe, bỏ qua tệp gỡ cài đặt. */
async function exeInFolder(dir: string, files: FileLookup): Promise<string | undefined> {
  const names = await files.list(dir);
  const exact = names.find((n) => n.toLowerCase() === ULTRAVIEWER_EXE.toLowerCase());
  if (exact) return path.join(dir, exact);
  const other = names
    .filter((n) => /^ultraviewer.*\.exe$/i.test(n) && !/unins|uninstall|setup|update|service/i.test(n))
    .sort((a, b) => a.length - b.length)[0];
  return other ? path.join(dir, other) : undefined;
}

/**
 * Từ một thư mục hoặc một tệp mà Owner chọn, tìm ra tệp chạy UltraViewer.
 * Chấp nhận thư mục cài, thư mục cha có thư mục UltraViewer bên trong, hoặc chính tệp .exe.
 */
export async function resolveUltraViewerExe(input: string, files: FileLookup = realFiles): Promise<string | undefined> {
  const chosen = cleanPath(input);
  if (!chosen) return undefined;
  const kind = await files.kind(chosen);
  if (kind === 'file') return chosen;
  if (kind !== 'dir') return undefined;
  const direct = await exeInFolder(chosen, files);
  if (direct) return direct;
  for (const name of await files.list(chosen)) {
    if (!/ultra\s*viewer/i.test(name)) continue;
    const sub = path.join(chosen, name);
    if ((await files.kind(sub)) !== 'dir') continue;
    const found = await exeInFolder(sub, files);
    if (found) return found;
  }
  return undefined;
}

/** PowerShell đọc chỗ cài UltraViewer mà bộ cài ghi vào registry (mục gỡ cài đặt). Chỉ đọc. */
export function registryScript(): string {
  return [
    '$ErrorActionPreference = "SilentlyContinue"',
    '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8',
    "$keys = 'HKLM:\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*', 'HKLM:\\Software\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*', 'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*'",
    "Get-ItemProperty $keys | Where-Object { $_.DisplayName -like '*UltraViewer*' } | ForEach-Object { $_.InstallLocation; $_.DisplayIcon }",
  ].join('\n');
}

export function parseRegistryOutput(stdout: string): string[] {
  return stdout
    .split(/\r?\n/)
    .map(cleanPath)
    .filter((l) => l !== '');
}

/**
 * PowerShell mở hộp chọn thư mục của Windows và in ra thư mục đã chọn (mã thoát 4 khi bấm Hủy).
 * Hộp chọn gắn vào một cửa sổ trong suốt luôn nằm trên cùng, để không bị khuất sau cửa sổ Z Desk.
 */
export function folderPickerScript(): string {
  return [
    '$ErrorActionPreference = "Stop"',
    '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8',
    'Add-Type -AssemblyName System.Windows.Forms, System.Drawing',
    '[System.Windows.Forms.Application]::EnableVisualStyles()',
    '$owner = New-Object System.Windows.Forms.Form',
    '$owner.TopMost = $true',
    '$owner.ShowInTaskbar = $false',
    '$owner.Opacity = 0',
    "$owner.StartPosition = 'Manual'",
    '$owner.Location = New-Object System.Drawing.Point(-32000, -32000)',
    '$owner.Size = New-Object System.Drawing.Size(1, 1)',
    '$owner.Show()',
    '$owner.Activate()',
    '$dlg = New-Object System.Windows.Forms.FolderBrowserDialog',
    '$dlg.Description = $env:ZDESK_PICK_TITLE',
    '$dlg.ShowNewFolderButton = ($env:ZDESK_PICK_NEW -eq "1")',
    '$start = $env:ZDESK_PICK_START',
    'if ($start -and (Test-Path -LiteralPath $start)) { $dlg.SelectedPath = $start }',
    '$result = $dlg.ShowDialog($owner)',
    '$owner.Close()',
    "if ($result -ne [System.Windows.Forms.DialogResult]::OK) { exit 4 }",
    'Write-Output $dlg.SelectedPath',
  ].join('\n');
}

function encode(script: string): string {
  return Buffer.from(script, 'utf16le').toString('base64');
}

function powershellArgs(script: string, sta = false): string[] {
  return ['-NoProfile', '-NonInteractive', ...(sta ? ['-STA'] : []), '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encode(script)];
}

/** Đọc các chỗ cài UltraViewer ghi trong registry. Lỗi thì coi như không có. */
export async function registryUltraViewerPaths(runner: Runner): Promise<string[]> {
  const result = await runner(WINDOWS_POWERSHELL, powershellArgs(registryScript()), { timeoutMs: 15_000 });
  return result.code === 0 ? parseRegistryOutput(result.stdout) : [];
}

export class FolderPickError extends Error {}

/** Mở hộp chọn thư mục trên máy tính. Trả về undefined khi Owner bấm Hủy. */
export async function pickFolder(runner: Runner, title: string, start?: string, canCreate = false): Promise<string | undefined> {
  const result = await runner(WINDOWS_POWERSHELL, powershellArgs(folderPickerScript(), true), {
    timeoutMs: 10 * 60_000,
    env: {
      ZDESK_PICK_START: start ?? '',
      ZDESK_PICK_TITLE: title,
      ZDESK_PICK_NEW: canCreate ? '1' : '',
    },
  });
  if (result.code === 4) return undefined;
  const folder = result.stdout.trim().split(/\r?\n/).pop()?.trim();
  if (result.code !== 0 || !folder) {
    throw new FolderPickError(`Không mở được hộp chọn thư mục: ${result.stderr.trim().split(/\r?\n/)[0] || 'lỗi lạ'}`);
  }
  return folder;
}
