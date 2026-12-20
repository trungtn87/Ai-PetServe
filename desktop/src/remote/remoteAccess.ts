import { randomInt } from 'node:crypto';
import { access } from 'node:fs/promises';
import path from 'node:path';
import { WINDOWS_POWERSHELL } from '../windowsPowerShell.js';
import type { RemoteProvider } from '../config.js';
import { RemoteError } from './errors.js';
import type { Runner } from './runner.js';
import { defaultUltraViewerPaths, realFiles, registryUltraViewerPaths, resolveUltraViewerExe, type FileLookup } from './ultraviewerPath.js';

/** Chỗ cài UltraViewer mặc định trên máy này (theo biến môi trường của Windows). */
export const DEFAULT_ULTRAVIEWER_PATHS = defaultUltraViewerPaths();
export const DEFAULT_RUSTDESK_PATHS = ['C:\\Program Files\\RustDesk\\rustdesk.exe'];

export interface RemoteCredentials {
  provider: 'ultraviewer' | 'rustdesk';
  id: string;
  /**
   * Chỉ có với RustDesk (Z Desk đặt mật khẩu mới mỗi lần). UltraViewer dùng mật khẩu riêng
   * Owner tự đặt, Z Desk không đọc.
   */
  password?: string;
}

/** Một phần tử giao diện UltraViewer, đọc qua UI Automation của Windows. */
export interface UiElement {
  isPassword?: boolean;
  type?: string;
  id?: string;
  name?: string;
  value?: string | null;
}

export interface RemoteAccessOptions {
  runner: Runner;
  provider: RemoteProvider;
  ultraviewerPath?: string;
  rustdeskPath?: string;
  platform?: NodeJS.Platform;
  exists?: (file: string) => Promise<boolean>;
  /** Xem thư mục Owner chọn có những tệp gì. */
  files?: FileLookup;
  /** Biến môi trường để tìm chỗ cài mặc định. */
  env?: NodeJS.ProcessEnv;
  wait?: (ms: number) => Promise<void>;
  /** Số lần đọc lại giao diện UltraViewer trong lúc app đang mở. */
  readAttempts?: number;
}

/** ID UltraViewer: 8 đến 12 chữ số, có thể chia nhóm bằng dấu cách, có thể đứng sau nhãn "ID:". */
const ID_IN_TEXT = /^(?:(?:your\s*)?id(?:\s*của\s*bạn)?\s*[:：]?\s*)?(\d[\d\s .-]{6,16}\d)$/i;

/** Mã thoát của lệnh đọc cửa sổ: 3 chưa chạy, 5 cần quyền quản trị, 6 cửa sổ đang ẩn. */
export const DUMP_NOT_RUNNING = 3;
export const DUMP_NEEDS_ADMIN = 5;
export const DUMP_HIDDEN = 6;

export const UI_ELEMENT_SCRIPT = [
  '      try {',
  '        if ($e.Current.IsPassword -eq $true) { continue }',
  '        $id = $e.Current.AutomationId',
  '        $name = $e.Current.Name',
  "        if ($id -match 'pass|pwd|mật khẩu' -or $name -match 'pass|pwd|mật khẩu') { continue }",
  '      } catch { continue }',
  '      $v = $null',
  '      $pat = $null',
  '      try { if ($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$pat)) { $v = $pat.Current.Value } } catch {}',
  '      [void]$out.Add([pscustomobject]@{ type = $e.Current.ControlType.ProgrammaticName; id = $id; name = $name; value = $v })',
].join('\n');

/**
 * Lệnh PowerShell đọc cửa sổ bằng UI Automation, bỏ qua các trường mật khẩu.
 * Đọc mọi tiến trình có tên bắt đầu bằng tên tệp chạy (trừ dịch vụ), vì UltraViewer có thể
 * chạy giao diện ở tiến trình khác. Chỉ đọc, không bấm hay gõ gì vào UltraViewer.
 */
export function uiDumpScript(): string {
  return [
    '$ErrorActionPreference = "Stop"',
    '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8',
    'Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes',
    "$procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { ($_.ProcessName -eq $env:ZDESK_PROCESS_NAME -or $_.ProcessName -like $env:ZDESK_PROCESS_PATTERN) -and $_.ProcessName -notlike '*Service*' })",
    `if ($procs.Count -eq 0) { exit ${DUMP_NOT_RUNNING} }`,
    '$A = [System.Windows.Automation.AutomationElement]',
    '$out = New-Object System.Collections.ArrayList',
    '$windows = 0',
    '$denied = $false',
    'foreach ($p in $procs) {',
    '  try { $null = $p.Handle } catch { $denied = $true }',
    '  $cond = New-Object System.Windows.Automation.PropertyCondition($A::ProcessIdProperty, $p.Id)',
    '  foreach ($w in $A::RootElement.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)) {',
    '    $windows++',
    '    foreach ($e in @($w) + @($w.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition))) {',
    UI_ELEMENT_SCRIPT,
    '    }',
    '  }',
    '}',
    `if ($out.Count -le $windows -and $denied) { exit ${DUMP_NEEDS_ADMIN} }`,
    `if ($windows -eq 0) { exit ${DUMP_HIDDEN} }`,
    'ConvertTo-Json -InputObject @($out) -Compress',
  ].join('\n');
}

export function encodePowerShell(script: string): string {
  return Buffer.from(script, 'utf16le').toString('base64');
}

function safeElement(e: UiElement): boolean {
  return !e.isPassword && !/pass|pwd|mật khẩu/i.test(e.id ?? '') && !/pass|pwd|mật khẩu/i.test(e.name ?? '');
}

function idOf(text: string): string | undefined {
  if (text.length > 40) return undefined;
  const m = ID_IN_TEXT.exec(text);
  if (!m) return undefined;
  const digits = m[1]!.replace(/\D/g, '');
  if (digits.length < 8 || digits.length > 12) return undefined;
  return m[1]!.replace(/[\s .-]+/g, ' ').trim();
}

/**
 * Tìm ID trong danh sách phần tử. Chỉ đọc ID: Owner tắt mật khẩu ngẫu nhiên của UltraViewer
 * và dùng mật khẩu tự đặt, nên Z Desk không đọc mật khẩu.
 */
export function pickUltraViewerId(elements: UiElement[]): string | undefined {
  for (const e of elements) {
    if (!safeElement(e)) continue;
    // Mỗi phần tử có thể có cả tên và giá trị; xét cả hai.
    for (const text of [e.value, e.name]) {
      const id = idOf((text ?? '').trim());
      if (id) return id;
    }
  }
  return undefined;
}

/** Hình dạng của chữ (9 cho số, a cho chữ) để Owner gửi khi cần dò lỗi mà không lộ chữ thật. */
export function shapeOf(text: string): string {
  return text.replace(/[0-9]/g, '9').replace(/[A-Za-z]/g, 'a').slice(0, 40);
}

export class RemoteAccess {
  private readonly platform: NodeJS.Platform;
  private readonly exists: (file: string) => Promise<boolean>;
  private readonly wait: (ms: number) => Promise<void>;

  constructor(private readonly options: RemoteAccessOptions) {
    this.platform = options.platform ?? process.platform;
    this.exists = options.exists ?? fileExists;
    this.wait = options.wait ?? ((ms) => new Promise((r) => setTimeout(r, ms)));
  }

  /** Mở phần mềm điều khiển từ xa và lấy ID (RustDesk thêm mật khẩu mới). Mật khẩu không được ghi ra log. */
  async open(): Promise<RemoteCredentials> {
    if (this.platform !== 'win32') throw new RemoteError('UNSUPPORTED_OS', 'Mở UltraViewer hoặc RustDesk hiện chỉ chạy trên Windows.', 501);
    const { provider } = this.options;
    if (provider === 'ultraviewer') return this.openUltraViewer(await this.requireExe('ultraviewer'));
    if (provider === 'rustdesk') return this.openRustDesk(await this.requireExe('rustdesk'));
    const ultra = await this.findExe('ultraviewer');
    if (ultra) {
      try {
        return await this.openUltraViewer(ultra);
      } catch (error) {
        const rust = await this.findExe('rustdesk');
        if (!rust) throw error;
        return this.openRustDesk(rust);
      }
    }
    const rust = await this.findExe('rustdesk');
    if (rust) return this.openRustDesk(rust);
    throw new RemoteError('NOT_INSTALLED', 'Không thấy UltraViewer hay RustDesk trên máy. Nếu đã cài UltraViewer ở chỗ khác, mở cửa sổ Z Desk, mục Điều khiển từ xa, bấm Chọn thư mục ở thẻ UltraViewer.', 404);
  }

  /** Đọc giao diện UltraViewer đang mở, dùng cho lệnh zdesk remote-check. */
  async readUltraViewer(exe: string): Promise<{ elements: UiElement[]; hidden?: boolean; id?: string }> {
    const name = processNameOf(exe).replace(/[^A-Za-z0-9_.-]/g, '');
    const prefix = name.replace(/_.*$/, '') || name;
    const result = await this.options.runner(
      WINDOWS_POWERSHELL,
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encodePowerShell(uiDumpScript())],
      { timeoutMs: 15_000, env: { ZDESK_PROCESS_NAME: name, ZDESK_PROCESS_PATTERN: `${prefix}*` } },
    );
    if (result.code === DUMP_NOT_RUNNING) return { elements: [] };
    if (result.code === DUMP_HIDDEN) return { elements: [], hidden: true };
    if (result.code === DUMP_NEEDS_ADMIN) {
      throw new RemoteError(
        'NEEDS_ADMIN',
        'UltraViewer đang chạy bằng quyền quản trị nên Z Desk không đọc được cửa sổ. Chạy Z Desk bằng quyền quản trị (chuột phải, Run as administrator) rồi thử lại.',
        403,
      );
    }
    if (result.code !== 0) throw new RemoteError('READ_FAILED', `Không đọc được cửa sổ UltraViewer: ${firstLine(result.stderr)}`, 500);
    let elements: UiElement[] = [];
    try {
      const parsed = JSON.parse(result.stdout.trim() || '[]') as unknown;
      elements = (Array.isArray(parsed) ? (parsed as UiElement[]) : [parsed as UiElement]).filter(safeElement);
    } catch {
      throw new RemoteError('READ_FAILED', 'PowerShell trả về dữ liệu lạ khi đọc UltraViewer.', 500);
    }
    const id = pickUltraViewerId(elements);
    return id ? { elements, id } : { elements };
  }

  async findExe(kind: 'ultraviewer' | 'rustdesk'): Promise<string | undefined> {
    if (kind === 'rustdesk') {
      const configured = this.options.rustdeskPath;
      for (const file of configured ? [configured] : DEFAULT_RUSTDESK_PATHS) if (await this.exists(file)) return file;
      return undefined;
    }
    const files = this.options.files ?? realFiles;
    const configured = this.options.ultraviewerPath;
    if (configured) {
      // Owner đã chọn: có thể là tệp .exe hoặc thư mục cài.
      if ((await this.exists(configured)) && (await files.kind(configured)) !== 'dir') return configured;
      return resolveUltraViewerExe(configured, files);
    }
    const defaults = this.options.env ? defaultUltraViewerPaths(this.options.env) : DEFAULT_ULTRAVIEWER_PATHS;
    for (const file of defaults) if (await this.exists(file)) return file;
    if (this.platform !== 'win32') return undefined;
    for (const place of await registryUltraViewerPaths(this.options.runner)) {
      const found = await resolveUltraViewerExe(place, files);
      if (found) return found;
    }
    return undefined;
  }

  private async requireExe(kind: 'ultraviewer' | 'rustdesk'): Promise<string> {
    const exe = await this.findExe(kind);
    if (!exe) {
      const name = kind === 'ultraviewer' ? 'UltraViewer' : 'RustDesk';
      const hint = kind === 'ultraviewer'
        ? (this.options.ultraviewerPath
          ? `Thư mục đã chọn (${this.options.ultraviewerPath}) không có UltraViewer_Desktop.exe. Chọn lại thư mục ở thẻ UltraViewer trong cửa sổ Z Desk.`
          : 'Nếu đã cài ở chỗ khác, chọn thư mục cài ở thẻ UltraViewer trong cửa sổ Z Desk.')
        : 'Nếu đã cài ở chỗ khác, ghi đường dẫn vào remote.rustdeskPath.';
      throw new RemoteError('NOT_INSTALLED', `Không thấy ${name} trên máy. ${hint}`, 404);
    }
    return exe;
  }

  private async openUltraViewer(exe: string): Promise<RemoteCredentials> {
    const attempts = this.options.readAttempts ?? 10;
    let first = await this.readUltraViewer(exe);
    if (first.id) return { provider: 'ultraviewer', id: first.id };
    const started = await this.options.runner(exe, [], { detached: true });
    if (started.code !== 0) throw new RemoteError('COMMAND_FAILED', `Không mở được UltraViewer: ${firstLine(started.stderr)}`, 500);
    for (let i = 0; i < attempts; i++) {
      await this.wait(1500);
      first = await this.readUltraViewer(exe);
      if (first.id) return { provider: 'ultraviewer', id: first.id };
    }
    throw new RemoteError('READ_FAILED', 'UltraViewer đã mở nhưng Z Desk chưa đọc được ID. Bấm Kiểm tra ở thẻ UltraViewer trong cửa sổ Z Desk (hoặc chạy zdesk remote-check) trên máy tính để xem lý do.', 500);
  }

  private async openRustDesk(exe: string): Promise<RemoteCredentials> {
    const idResult = await this.options.runner(exe, ['--get-id']);
    const id = idResult.stdout.trim().split(/\r?\n/).pop()?.trim() ?? '';
    if (idResult.code !== 0 || !/^\d{6,12}$/.test(id)) {
      throw new RemoteError('READ_FAILED', 'RustDesk không trả về ID. Kiểm tra RustDesk đã cài bản đầy đủ (có dịch vụ) chưa.', 500);
    }
    const password = newPassword();
    const set = await this.options.runner(exe, ['--password', password]);
    if (set.code !== 0) {
      throw new RemoteError('NEEDS_ADMIN', 'RustDesk chỉ cho đặt mật khẩu khi Z Desk chạy bằng quyền quản trị (Run as administrator).', 403);
    }
    return { provider: 'rustdesk', id, password };
  }
}

/** Mật khẩu mới mỗi lần, bỏ các ký tự dễ nhầm như 0/O, 1/l. */
export function newPassword(length = 10): string {
  const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
  let out = '';
  for (let i = 0; i < length; i++) out += alphabet[randomInt(alphabet.length)];
  return out;
}

export function processNameOf(exe: string): string {
  return path.win32.basename(exe).replace(/\.exe$/i, '');
}

async function fileExists(file: string): Promise<boolean> {
  try {
    await access(file);
    return true;
  } catch {
    return false;
  }
}

function firstLine(text: string): string {
  return (text.trim().split(/\r?\n/)[0] ?? '').slice(0, 200) || 'không rõ lý do';
}
