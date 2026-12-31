import assert from 'node:assert/strict';
import { mkdtemp, readFile, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { EXIT_FAILED, EXIT_OK, EXIT_USAGE, helpText, main } from '../src/app.js';
import {
  AutostartError,
  autostartStatus,
  disableAutostart,
  enableAutostart,
  launcherScript,
  serveCommand,
  STARTUP_FILE,
} from '../src/autostart.js';
import { assertUniqueCommands, FEATURES, findCommand } from '../src/features/index.js';

const EXE = { kind: 'exe', path: 'C:\\Tools\\Z Desk\\zdesk.exe' } as const;
const CONFIG = 'C:\\Tools\\Z Desk\\zdesk.config.json';

test('lệnh tự chạy gọi zdesk serve và ghi nhật ký cạnh cấu hình', () => {
  assert.equal(
    serveCommand(EXE, CONFIG),
    '"C:\\Tools\\Z Desk\\zdesk.exe" serve --config "C:\\Tools\\Z Desk\\zdesk.config.json" >> "C:\\Tools\\Z Desk\\zdesk.log" 2>&1',
  );
  const node = serveCommand({ kind: 'node', node: 'C:\\node\\node.exe', script: 'C:\\zdesk\\dist\\src\\cli.js' }, CONFIG);
  assert.match(node, /^"C:\\node\\node\.exe" "C:\\zdesk\\dist\\src\\cli\.js" serve --config /);
});

test('tệp VBScript chạy ẩn cửa sổ và nhân đôi dấu ngoặc kép', () => {
  const script = launcherScript(EXE, CONFIG);
  const line = script.split('\r\n')[1]!;
  assert.match(line, /^CreateObject\("WScript\.Shell"\)\.Run "cmd \/c """"C:\\Tools/);
  assert.match(line, /", 0, False$/);
  // Bỏ dấu ngoặc ngoài cùng và gộp "" lại thì ra đúng lệnh cmd.
  const inner = line.slice(line.indexOf('Run "') + 5, line.lastIndexOf('", 0, False')).replaceAll('""', '"');
  assert.equal(inner, `cmd /c "${serveCommand(EXE, CONFIG)}"`);
});

test('từ chối đường dẫn có " hoặc % vì làm hỏng dòng lệnh', () => {
  assert.throws(() => serveCommand({ kind: 'exe', path: 'C:\\%TEMP%\\zdesk.exe' }, CONFIG), AutostartError);
  assert.throws(() => serveCommand(EXE, 'C:\\a"b\\zdesk.config.json'), AutostartError);
});

test('ngoài Windows thì báo rõ là chưa hỗ trợ', async () => {
  await assert.rejects(enableAutostart(EXE, CONFIG, { platform: 'linux', env: {} }), /chỉ làm cho Windows/);
});

test('bật, xem và tắt tự chạy trong thư mục Startup', async () => {
  const appData = await mkdtemp(path.join(os.tmpdir(), 'zdesk-appdata-'));
  const io = { platform: 'win32' as const, env: { APPDATA: appData } };
  assert.equal(await autostartStatus(io), undefined);
  const file = await enableAutostart(EXE, CONFIG, io);
  assert.equal(path.basename(file), STARTUP_FILE);
  assert.equal(await readFile(file, 'utf8'), launcherScript(EXE, CONFIG));
  assert.ok(await autostartStatus(io));
  assert.equal(await disableAutostart(io), true);
  assert.equal(await disableAutostart(io), false);
  assert.equal(await autostartStatus(io), undefined);
});

async function runWith(argv: string[], extra: Record<string, unknown>) {
  const out: string[] = [];
  const err: string[] = [];
  const code = await main(argv, { out: (l) => out.push(l), err: (l) => err.push(l), ...extra });
  return { code, out: out.join('\n'), err: err.join('\n') };
}

test('zdesk autostart on cần cấu hình có mục remote', async () => {
  const appData = await mkdtemp(path.join(os.tmpdir(), 'zdesk-appdata-'));
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-cfg-'));
  const config = path.join(dir, 'zdesk.config.json');
  const io = { env: { APPDATA: appData }, platform: 'win32', launcher: EXE };

  await writeFile(config, JSON.stringify({ servers: { notes: { command: 'node', args: ['x.js'] } } }));
  const missing = await runWith(['autostart', 'on', '--config', config], io);
  assert.equal(missing.code, EXIT_USAGE);
  assert.match(missing.err, /chưa có mục "remote"/);

  await writeFile(config, JSON.stringify({ remote: {} }));
  const on = await runWith(['autostart', 'on', '--config', config], io);
  assert.equal(on.code, EXIT_OK, on.err);
  assert.match(on.out, /Đã bật/);
  const status = await runWith(['autostart', 'status'], io);
  assert.equal(status.out, 'Tự chạy đang bật.');
  const off = await runWith(['autostart', 'off'], io);
  assert.equal(off.out, 'Đã tắt tự chạy.');

  const linux = await runWith(['autostart', 'status'], { ...io, platform: 'linux' });
  assert.equal(linux.code, EXIT_FAILED);
  const wrong = await runWith(['autostart', 'bat'], io);
  assert.equal(wrong.code, EXIT_USAGE);
});

test('mỗi chức năng tự khai báo lệnh, không trùng tên, có trong hướng dẫn', () => {
  assert.doesNotThrow(() => assertUniqueCommands());
  assert.deepEqual(FEATURES.map((f) => f.id), ['ui', 'mcp', 'remote', 'notices', 'agent', 'talk', 'memory', 'startup', 'office']);
  const help = helpText();
  for (const feature of FEATURES) {
    assert.ok(help.includes(`${feature.title}:`));
    for (const command of feature.commands) assert.ok(help.includes(`zdesk ${command.usage}`), command.name);
  }
  assert.equal(findCommand('autostart')?.name, 'autostart');
  assert.equal(findCommand('xoa'), undefined);
  assert.throws(
    () => assertUniqueCommands([...FEATURES, { id: 'trung', title: 'x', commands: [FEATURES[1]!.commands[0]!] }]),
    /bị khai báo ở cả mcp và trung/,
  );
});
