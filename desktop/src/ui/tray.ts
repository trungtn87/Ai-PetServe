import { spawn, type ChildProcess } from 'node:child_process';

/** Việc Owner chọn trong menu của biểu tượng ở khay hệ thống. */
export type TrayCommand = 'open' | 'viewer' | 'quit';

const COMMANDS: readonly TrayCommand[] = ['open', 'viewer', 'quit'];

export interface Tray {
  /** Chữ hiện khi rê chuột lên biểu tượng (Windows giới hạn 63 ký tự). */
  setTip: (text: string) => void;
  /** Thông báo nhỏ bật lên cạnh khay. */
  notify: (title: string, text: string, kind?: 'info' | 'warn') => void;
  close: () => Promise<void>;
}

export interface TrayOptions {
  /** Tệp có biểu tượng (thường là chính Z Desk.exe). */
  iconFile: string;
  tip: string;
  onCommand: (command: TrayCommand) => void;
  /** Test thay bằng tiến trình giả. */
  spawnProcess?: (file: string, args: string[]) => ChildProcess;
}

/** Bỏ ký tự ngắt dòng, tab và ký tự điều khiển để một dòng lệnh gửi sang khay không bị tách. */
export function oneLine(text: string, max = 240): string {
  return text.replace(/[\u0000-\u001f\u007f]+/g, ' ').trim().slice(0, max);
}

/**
 * PowerShell vẽ biểu tượng ở khay và menu chuột phải. Nói chuyện với Z Desk bằng từng dòng:
 * in ra "open", "viewer", "quit" khi Owner chọn trong menu; đọc vào "tip<TAB>chữ",
 * "notify<TAB>loại<TAB>tiêu đề<TAB>chữ" và "exit". Z Desk thoát (đóng đầu vào) thì khay tự tắt.
 */
export function trayScript(iconFile: string, tip: string): string {
  const quote = (s: string) => `'${s.replace(/'/g, "''")}'`;
  return [
    '$ErrorActionPreference = "Stop"',
    'try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}',
    'Add-Type -AssemblyName System.Windows.Forms, System.Drawing',
    '[System.Windows.Forms.Application]::EnableVisualStyles()',
    // Cửa sổ trong suốt mở trước, để cờ "ẩn cửa sổ" của tiến trình con chỉ rơi vào nó.
    '$owner = New-Object System.Windows.Forms.Form',
    '$owner.ShowInTaskbar = $false',
    '$owner.Opacity = 0',
    "$owner.StartPosition = 'Manual'",
    '$owner.Location = New-Object System.Drawing.Point(-32000, -32000)',
    '$owner.Size = New-Object System.Drawing.Size(1, 1)',
    '$owner.Show()',
    '$owner.Hide()',
    'function Send($s) { [Console]::Out.WriteLine($s); [Console]::Out.Flush() }',
    '$icon = New-Object System.Windows.Forms.NotifyIcon',
    `try { $icon.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon(${quote(iconFile)}) } catch { $icon.Icon = [System.Drawing.SystemIcons]::Application }`,
    `$icon.Text = ${quote(oneLine(tip, 63))}`,
    '$menu = New-Object System.Windows.Forms.ContextMenuStrip',
    "$open = $menu.Items.Add('Mở cửa sổ Z Desk')",
    '$open.Font = New-Object System.Drawing.Font($open.Font, [System.Drawing.FontStyle]::Bold)',
    "$open.add_Click({ Send 'open' })",
    "$viewer = $menu.Items.Add('Mở UltraViewer và đọc ID')",
    "$viewer.add_Click({ Send 'viewer' })",
    '[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))',
    "$quit = $menu.Items.Add('Tắt nhận lệnh và thoát')",
    "$quit.add_Click({ Send 'quit' })",
    '$icon.ContextMenuStrip = $menu',
    "$icon.add_MouseDoubleClick({ Send 'open' })",
    '$icon.Visible = $true',
    'function Stop-Tray { $icon.Visible = $false; $icon.Dispose(); [System.Windows.Forms.Application]::Exit() }',
    // Đọc đầu vào bằng StreamReader riêng: [Console]::In đọc đồng bộ, sẽ làm treo menu.
    '$script:reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), (New-Object System.Text.UTF8Encoding($false)))',
    '$script:pending = $script:reader.ReadLineAsync()',
    '$timer = New-Object System.Windows.Forms.Timer',
    '$timer.Interval = 200',
    '$timer.add_Tick({',
    '  while ($script:pending.IsCompleted) {',
    '    $line = $null',
    '    try { $line = $script:pending.Result } catch {}',
    '    if ($null -eq $line -or $line -eq "exit") { $timer.Stop(); Stop-Tray; return }',
    '    $parts = $line.Split("`t")',
    '    if ($parts[0] -eq "tip" -and $parts.Count -ge 2) {',
    '      $t = $parts[1]; if ($t.Length -gt 63) { $t = $t.Substring(0, 63) }; $icon.Text = $t',
    '    } elseif ($parts[0] -eq "notify" -and $parts.Count -ge 4) {',
    '      $kind = if ($parts[1] -eq "warn") { [System.Windows.Forms.ToolTipIcon]::Warning } else { [System.Windows.Forms.ToolTipIcon]::Info }',
    '      $icon.ShowBalloonTip(8000, $parts[2], $parts[3], $kind)',
    '    }',
    '    $script:pending = $script:reader.ReadLineAsync()',
    '  }',
    '})',
    '$timer.Start()',
    '[System.Windows.Forms.Application]::Run()',
  ].join('\n');
}

export function trayArgs(iconFile: string, tip: string): string[] {
  const encoded = Buffer.from(trayScript(iconFile, tip), 'utf16le').toString('base64');
  return ['-NoProfile', '-NonInteractive', '-STA', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encoded];
}

/** Hiện biểu tượng Z Desk ở khay hệ thống (chỉ Windows). Lỗi của khay không làm dừng Z Desk. */
export function startTray(options: TrayOptions): Tray {
  const run = options.spawnProcess ?? ((file, args) => spawn(file, args, { stdio: ['pipe', 'pipe', 'ignore'], windowsHide: true }));
  const child = run('powershell.exe', trayArgs(options.iconFile, options.tip));
  child.on('error', () => {});
  child.stdin?.on('error', () => {});
  let buffer = '';
  child.stdout?.setEncoding('utf8');
  child.stdout?.on('data', (chunk: string) => {
    buffer += chunk;
    let at: number;
    while ((at = buffer.indexOf('\n')) >= 0) {
      const line = buffer.slice(0, at).trim();
      buffer = buffer.slice(at + 1);
      if ((COMMANDS as readonly string[]).includes(line)) options.onCommand(line as TrayCommand);
    }
  });
  const exited = new Promise<void>((resolve) => {
    if (child.exitCode !== null) resolve();
    child.once('exit', () => resolve());
    child.once('error', () => resolve());
  });
  const send = (line: string) => {
    if (child.stdin && !child.stdin.destroyed) child.stdin.write(`${line}\n`);
  };
  return {
    setTip: (text) => send(`tip\t${oneLine(text, 63)}`),
    notify: (title, text, kind = 'info') => send(`notify\t${kind}\t${oneLine(title, 60)}\t${oneLine(text)}`),
    close: async () => {
      send('exit');
      child.stdin?.end();
      const timer = setTimeout(() => child.kill(), 3000);
      await exited;
      clearTimeout(timer);
    },
  };
}
