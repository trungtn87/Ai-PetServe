import { WINDOWS_POWERSHELL } from '../src/windowsPowerShell.js';
import assert from 'node:assert/strict';
import type { ChildProcess } from 'node:child_process';
import { EventEmitter } from 'node:events';
import { PassThrough } from 'node:stream';
import { test } from 'node:test';
import { attachTray, wantsTray } from '../src/features/tray.js';
import type { CommandContext } from '../src/features/types.js';
import { StateStore } from '../src/remote/state.js';
import { oneLine, startTray, trayArgs, trayScript, type Tray, type TrayOptions } from '../src/ui/tray.js';
import { fakeRunner, tempStateFile, ULTRA_ELEMENTS } from './fakes.js';

function fakeChild(): { child: ChildProcess; written: string[]; stdout: PassThrough } {
  const emitter = new EventEmitter() as ChildProcess;
  const stdin = new PassThrough();
  const stdout = new PassThrough();
  const written: string[] = [];
  stdin.setEncoding('utf8');
  stdin.on('data', (chunk: string) => {
    for (const line of chunk.split('\n')) if (line) written.push(line);
    if (chunk.includes('exit')) setImmediate(() => emitter.emit('exit', 0));
  });
  Object.assign(emitter, { stdin, stdout, exitCode: null, kill: () => emitter.emit('exit', 1) });
  return { child: emitter, written, stdout };
}

test('khay: menu có mở cửa sổ, đọc ID UltraViewer và thoát', () => {
  const script = trayScript();
  assert.match(script, /Mở cửa sổ Z Desk/);
  assert.match(script, /Mở UltraViewer và đọc ID/);
  assert.match(script, /Tắt nhận lệnh và thoát/);
  assert.ok(trayArgs().includes('-STA'));
  assert.equal(oneLine('a\tb\r\nc'), 'a b c');
});

test('khay: đường dẫn biểu tượng và chữ khi rê chuột chỉ đi qua biến môi trường', async () => {
  for (const quote of ["'", '‘', '’', '‚', '‛']) {
    const payload = quote + '; Write-Output PWNED #';
    const iconFile = 'C:\\Apps' + payload + '\\Z Desk.exe';
    const tip = 'Z Desk' + payload;
    const tray = startTray({
      iconFile,
      tip: tip.padEnd(80, 'x'),
      onCommand: () => {},
      spawnProcess: (file, args, { env }) => {
        assert.equal(file, 'powershell.exe');
        assert.deepEqual(args, trayArgs());
        assert.equal(env?.ZDESK_TRAY_ICON, iconFile);
        assert.equal(env?.ZDESK_TRAY_TIP, tip.padEnd(63, 'x'));
        const script = Buffer.from(args.at(-1)!, 'base64').toString('utf16le');
        assert.equal(script, trayScript());
        assert.ok(!script.includes(iconFile) && !script.includes(tip));
        assert.doesNotMatch(script, /PWNED/);
        assert.match(script, /ExtractAssociatedIcon\(\$env:ZDESK_TRAY_ICON\)/);
        assert.match(script, /\$icon\.Text = \$env:ZDESK_TRAY_TIP/);
        return fakeChild().child;
      },
    });
    await tray.close();
  }
});

test('khay: nhận lệnh từ menu, gửi thông báo một dòng, đóng thì khay thoát', async () => {
  const fake = fakeChild();
  const got: string[] = [];
  const tray = startTray({ iconFile: 'z.exe', tip: 'Z', onCommand: (c) => got.push(c), spawnProcess: () => fake.child });
  fake.stdout.write('viewer\r\nla\nop');
  fake.stdout.write('en\nquit\n');
  await new Promise((r) => setImmediate(r));
  assert.deepEqual(got, ['viewer', 'open', 'quit']);
  tray.notify('ID UltraViewer: 123', 'dòng 1\ndòng 2\tcó tab');
  tray.setTip('Z Desk');
  await new Promise((r) => setImmediate(r));
  assert.deepEqual(fake.written, ['notify\tinfo\tID UltraViewer: 123\tdòng 1 dòng 2 có tab', 'tip\tZ Desk']);
  await tray.close();
  assert.equal(fake.written.at(-1), 'exit');
});

function fakeTray(): { start: (o: TrayOptions) => Tray; notes: string[][]; options: () => TrayOptions; closed: () => boolean } {
  let opts: TrayOptions | undefined;
  const notes: string[][] = [];
  let closed = false;
  return {
    start: (o) => {
      opts = o;
      return { setTip: () => {}, notify: (title, text, kind = 'info') => notes.push([kind, title, text]), close: async () => { closed = true; } };
    },
    notes,
    options: () => opts!,
    closed: () => closed,
  };
}

test('khay: mở UltraViewer, đọc và nhớ ID, mở cửa sổ, tắt nhận lệnh', async () => {
  const stateFile = await tempStateFile();
  const remote = { port: 1, stateFile, provider: 'ultraviewer' as const, powerDelaySeconds: 60, ultraviewerPath: process.execPath };
  const { runner } = fakeRunner((call) => (call.file === WINDOWS_POWERSHELL ? { stdout: JSON.stringify(ULTRA_ELEMENTS) } : {}));
  const tray = fakeTray();
  let opened = 0;
  let stopped = 0;
  const ctx = {
    io: { out: () => {}, err: () => {}, runner, platform: 'win32' as const, env: {}, launcher: { kind: 'exe' as const, path: 'C:\\Z\\Z Desk.exe' } },
    configPath: 'C:\\Z\\zdesk.config.json',
  } as unknown as CommandContext;
  assert.equal(wantsTray(ctx), true);
  assert.equal(wantsTray({ ...ctx, io: { ...ctx.io, env: { ZDESK_NO_TRAY: '1' } } } as CommandContext), false);
  assert.equal(wantsTray({ ...ctx, io: { ...ctx.io, platform: 'linux' } } as CommandContext), false);

  const detach = attachTray(ctx, remote, { url: 'x', deskName: 'May', deviceCount: 1, close: async () => {} }, () => stopped++, {
    startTray: tray.start,
    openWindow: () => opened++,
  });
  assert.equal(tray.options().iconFile, 'C:\\Z\\Z Desk.exe');
  tray.options().onCommand('viewer');
  for (let i = 0; i < 50 && tray.notes.length === 0; i++) await new Promise((r) => setTimeout(r, 20));
  assert.deepEqual(tray.notes[0]?.slice(0, 2), ['info', 'ID UltraViewer: 123 456 789']);
  assert.ok(!tray.notes.flat().join(' ').includes('k7p2'), 'không hiện mật khẩu');
  const last = (await new StateStore(stateFile).load()).lastRemote;
  assert.equal(last?.id, '123 456 789');

  tray.options().onCommand('open');
  tray.options().onCommand('quit');
  assert.equal(opened, 1);
  assert.equal(stopped, 1);
  await detach();
  assert.equal(tray.closed(), true);
});

test('khay: không đọc được ID thì báo kèm ID lần trước', async () => {
  const stateFile = await tempStateFile();
  await new StateStore(stateFile).rememberRemote('ultraviewer', '555 666 777');
  const remote = { port: 1, stateFile, provider: 'ultraviewer' as const, powerDelaySeconds: 60, ultraviewerPath: process.execPath };
  const { runner } = fakeRunner((call) => (call.file === WINDOWS_POWERSHELL ? { code: 5 } : {}));
  const tray = fakeTray();
  const ctx = {
    io: { out: () => {}, err: () => {}, runner, platform: 'win32' as const, env: {}, launcher: { kind: 'exe' as const, path: 'z.exe' } },
    configPath: 'c.json',
  } as unknown as CommandContext;
  attachTray(ctx, remote, { url: 'x', deskName: 'May', deviceCount: 0, close: async () => {} }, () => {}, { startTray: tray.start });
  tray.options().onCommand('viewer');
  for (let i = 0; i < 50 && tray.notes.length === 0; i++) await new Promise((r) => setTimeout(r, 20));
  assert.equal(tray.notes[0]?.[0], 'warn');
  assert.match(tray.notes[0]![2]!, /quyền quản trị.*ID lần trước: 555 666 777/);
});

test('khay: PowerShell đọc được câu lệnh (chỉ kiểm tra cú pháp, không chạy)', { skip: process.platform !== 'win32' }, async () => {
  const { execFile } = await import('node:child_process');
  const script = trayScript();
  const check = [
    `$code = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('${Buffer.from(script, 'utf8').toString('base64')}'))`,
    '$errors = $null',
    '[void][System.Management.Automation.Language.Parser]::ParseInput($code, [ref]$null, [ref]$errors)',
    'if ($errors.Count -gt 0) { $errors | ForEach-Object { Write-Output $_.Message }; exit 1 }',
  ].join('\n');
  const encoded = Buffer.from(check, 'utf16le').toString('base64');
  const result = await new Promise<{ code: number; out: string }>((resolve) => {
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-EncodedCommand', encoded], (error, stdout) => {
      resolve({ code: error ? 1 : 0, out: stdout });
    });
  });
  assert.equal(result.code, 0, result.out);
});
