import { randomInt } from 'node:crypto';
import { access } from 'node:fs/promises';
import path from 'node:path';
import type { RemoteProvider } from '../config.js';
import { RemoteError } from './errors.js';
import type { Runner } from './runner.js';

export const DEFAULT_ULTRAVIEWER_PATHS = [
  'C:\\Program Files (x86)\\UltraViewer\\UltraViewer_Desktop.exe',
  'C:\\Program Files\\UltraViewer\\UltraViewer_Desktop.exe',
];
export const DEFAULT_RUSTDESK_PATHS = ['C:\\Program Files\\RustDesk\\rustdesk.exe'];

export interface RemoteCredentials {
  provider: 'ultraviewer' | 'rustdesk';
  id: string;
  password: string;
}

/** Một phần tử giao diện UltraViewer, đọc qua UI Automation của Windows. */
export interface UiElement {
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
  wait?: (ms: number) => Promise<void>;
  /** Số lần đọc lại giao diện UltraViewer trong lúc app đang mở. */
  readAttempts?: number;
}

const ID_PATTERN = /^\d{3}\s?\d{3}\s?\d{3,4}$/;
const SECRET_PATTERN = /^[A-Za-z0-9]{4,12}$/;
const PASSWORD_LABEL = /m[aậ]t\s*kh[aẩ]u|password/i;

/**
 * Lệnh PowerShell đọc mọi chữ trong cửa sổ của một tiến trình bằng UI Automation.
 * Chỉ đọc, không bấm hay gõ gì vào UltraViewer.
 */
export function uiDumpScript(processName: string): string {
  const safe = processName.replace(/[^A-Za-z0-9_.-]/g, '');
  return [
    '$ErrorActionPreference = "Stop"',
    'Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes',
    `$p = Get-Process -Name '${safe}' -ErrorAction SilentlyContinue | Select-Object -First 1`,
    'if (-not $p) { exit 3 }',
    '$A = [System.Windows.Automation.AutomationElement]',
    '$cond = New-Object System.Windows.Automation.PropertyCondition($A::ProcessIdProperty, $p.Id)',
    '$out = New-Object System.Collections.ArrayList',
    'foreach ($w in $A::RootElement.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)) {',
    '  foreach ($e in $w.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)) {',
    '    $v = $null',
    '    $pat = $null',
    '    if ($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$pat)) { $v = $pat.Current.Value }',
    '    [void]$out.Add([pscustomobject]@{ type = $e.Current.ControlType.ProgrammaticName; id = $e.Current.AutomationId; name = $e.Current.Name; value = $v })',
    '  }',
    '}',
    '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8',
    'ConvertTo-Json -InputObject @($out) -Compress',
  ].join('\n');
}

export function encodePowerShell(script: string): string {
  return Buffer.from(script, 'utf16le').toString('base64');
}

/** Tìm ID và mật khẩu trong danh sách phần tử. Trả về undefined nếu chưa chắc chắn. */
export function pickUltraViewerCredentials(elements: UiElement[]): { id: string; password: string } | undefined {
  const texts = elements.map((e) => (e.value ?? e.name ?? '').trim());
  const idIndex = texts.findIndex((t) => ID_PATTERN.test(t));
  if (idIndex < 0) return undefined;
  const id = texts[idIndex]!.replace(/\s+/g, ' ');
  const labelIndex = texts.findIndex((t) => PASSWORD_LABEL.test(t));
  const start = labelIndex >= 0 ? labelIndex + 1 : idIndex + 1;
  for (let i = start; i < texts.length; i++) {
    const t = texts[i]!;
    if (i === idIndex || !SECRET_PATTERN.test(t) || ID_PATTERN.test(t)) continue;
    // Không thấy nhãn "Mật khẩu" thì chỉ nhận chuỗi có chữ số, để không nhầm với chữ trên nút bấm.
    if (labelIndex < 0 && !/\d/.test(t)) continue;
    return { id, password: t };
  }
  return undefined;
}

/** Hình dạng của chữ (9 cho số, a cho chữ) để Owner gửi khi cần dò lỗi mà không lộ mật khẩu. */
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

  /** Mở phần mềm điều khiển từ xa và lấy ID, mật khẩu. Mật khẩu không được ghi ra log. */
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
    throw new RemoteError('NOT_INSTALLED', 'Máy chưa cài UltraViewer hay RustDesk ở thư mục mặc định. Ghi đường dẫn vào remote.ultraviewerPath hoặc remote.rustdeskPath.', 404);
  }

  /** Đọc giao diện UltraViewer đang mở, dùng cho lệnh zdesk remote-check. */
  async readUltraViewer(exe: string): Promise<{ elements: UiElement[]; picked?: { id: string; password: string } }> {
    const result = await this.options.runner(
      'powershell.exe',
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encodePowerShell(uiDumpScript(processNameOf(exe)))],
      { timeoutMs: 15_000 },
    );
    if (result.code === 3) return { elements: [] };
    if (result.code !== 0) throw new RemoteError('READ_FAILED', `Không đọc được cửa sổ UltraViewer: ${firstLine(result.stderr)}`, 500);
    let elements: UiElement[] = [];
    try {
      const parsed = JSON.parse(result.stdout.trim() || '[]') as unknown;
      elements = Array.isArray(parsed) ? (parsed as UiElement[]) : [parsed as UiElement];
    } catch {
      throw new RemoteError('READ_FAILED', 'PowerShell trả về dữ liệu lạ khi đọc UltraViewer.', 500);
    }
    const picked = pickUltraViewerCredentials(elements);
    return picked ? { elements, picked } : { elements };
  }

  async findExe(kind: 'ultraviewer' | 'rustdesk'): Promise<string | undefined> {
    const configured = kind === 'ultraviewer' ? this.options.ultraviewerPath : this.options.rustdeskPath;
    const candidates = configured ? [configured] : kind === 'ultraviewer' ? DEFAULT_ULTRAVIEWER_PATHS : DEFAULT_RUSTDESK_PATHS;
    for (const file of candidates) if (await this.exists(file)) return file;
    return undefined;
  }

  private async requireExe(kind: 'ultraviewer' | 'rustdesk'): Promise<string> {
    const exe = await this.findExe(kind);
    if (!exe) {
      const name = kind === 'ultraviewer' ? 'UltraViewer' : 'RustDesk';
      throw new RemoteError('NOT_INSTALLED', `Không thấy ${name} trên máy. Ghi đường dẫn vào remote.${kind}Path nếu đã cài ở chỗ khác.`, 404);
    }
    return exe;
  }

  private async openUltraViewer(exe: string): Promise<RemoteCredentials> {
    const attempts = this.options.readAttempts ?? 10;
    let first = await this.readUltraViewer(exe);
    if (first.picked) return { provider: 'ultraviewer', ...first.picked };
    const started = await this.options.runner(exe, [], { detached: true });
    if (started.code !== 0) throw new RemoteError('COMMAND_FAILED', `Không mở được UltraViewer: ${firstLine(started.stderr)}`, 500);
    for (let i = 0; i < attempts; i++) {
      await this.wait(1500);
      first = await this.readUltraViewer(exe);
      if (first.picked) return { provider: 'ultraviewer', ...first.picked };
    }
    throw new RemoteError('READ_FAILED', 'UltraViewer đã mở nhưng Z Desk chưa đọc được ID và mật khẩu. Chạy zdesk remote-check trên máy tính để xem lý do.', 500);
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
