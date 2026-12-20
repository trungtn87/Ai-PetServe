import assert from 'node:assert/strict';
import { mkdtemp, readFile, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { ConfigError, loadConfig, setRemoteSetting } from '../src/config.js';
import { runPowerShellWithInput } from '../src/agent/secrets.js';
import { RemoteAccess, pickUltraViewerId, UI_ELEMENT_SCRIPT, uiDumpScript } from '../src/remote/remoteAccess.js';
import {
  defaultUltraViewerPaths,
  folderPickerScript,
  parseRegistryOutput,
  pickFolder,
  resolveUltraViewerExe,
  type FileLookup,
} from '../src/remote/ultraviewerPath.js';
import { fakeRunner } from './fakes.js';

/** Ổ đĩa giả: thư mục là mảng tên con, tệp là chuỗi rỗng. */
function fakeFiles(tree: Record<string, string[] | ''>): FileLookup {
  return {
    kind: async (f) => (f in tree ? (Array.isArray(tree[f]) ? 'dir' : 'file') : undefined),
    list: async (d) => (Array.isArray(tree[d]) ? (tree[d] as string[]) : []),
  };
}

const J = path.join;

test('UltraViewer loại ô IsPassword và tên mật khẩu cả khi giá trị trông như ID', async () => {
  const hidden = [
    { isPassword: true, name: '123456789' },
    { id: 'txtPass', value: '123456789' },
    { id: 'PWD', value: '123456789' },
    { name: 'Nhập MẬT KHẨU', value: '123456789' },
  ];
  const visible = { name: 'ID', value: '987654321' };
  assert.equal(pickUltraViewerId(hidden), undefined);
  const { runner } = fakeRunner(() => ({ stdout: JSON.stringify([...hidden, visible]) }));
  const access = new RemoteAccess({ runner, provider: 'ultraviewer' });
  assert.deepEqual(await access.readUltraViewer('UltraViewer.exe'), { elements: [visible], id: visible.value });
  const script = uiDumpScript();
  assert.match(script, /\$e\.Current\.IsPassword -eq \$true.*continue/);
  assert.ok(script.indexOf('IsPassword') < script.indexOf('TryGetCurrentPattern'));
});

test('PowerShell không xuất trường mật khẩu ra stdout', { skip: process.platform !== 'win32' }, async () => {
  const simulated = [
    '$ErrorActionPreference = "Stop"',
    'Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes',
    '$out = New-Object System.Collections.ArrayList',
    '$elements = @(',
    '  @{ IsPassword = $true; Name = "111111111" }',
    '  @{ AutomationId = "txtPass"; Name = "222222222" }',
    '  @{ AutomationId = "PWD"; Name = "333333333" }',
    '  @{ Name = "Mật khẩu 444444444" }',
    '  @{ Name = "555555555" }',
    ')',
    'foreach ($item in $elements) {',
    '  $e = @{ Current = $item }',
    UI_ELEMENT_SCRIPT,
    '}',
    'ConvertTo-Json -InputObject @($out) -Compress',
  ].join('\n');
  const stdout = await runPowerShellWithInput(simulated, '');
  assert.deepEqual(JSON.parse(stdout).map((e: { name: string }) => e.name), ['555555555']);
});

test('tìm UltraViewer từ thư mục Owner chọn', async () => {
  const files = fakeFiles({
    [J('/d', 'Apps')]: ['UltraViewer', 'Khac'],
    [J('/d', 'Apps', 'UltraViewer')]: ['unins000.exe', 'UltraViewer_Service.exe', 'ultraviewer_desktop.exe'],
    [J('/d', 'Apps', 'UltraViewer', 'unins000.exe')]: '',
    [J('/d', 'Apps', 'UltraViewer', 'ultraviewer_desktop.exe')]: '',
    [J('/d', 'Apps', 'Khac')]: ['notepad.exe'],
    [J('/d', 'Moi')]: ['UltraViewer.exe', 'unins000.exe'],
    [J('/d', 'Trong')]: [],
  });
  const exe = J('/d', 'Apps', 'UltraViewer', 'ultraviewer_desktop.exe');
  assert.equal(await resolveUltraViewerExe(J('/d', 'Apps', 'UltraViewer'), files), exe, 'thư mục cài');
  assert.equal(await resolveUltraViewerExe(`"${J('/d', 'Apps')}"`, files), exe, 'thư mục cha, có ngoặc kép');
  assert.equal(await resolveUltraViewerExe(exe, files), exe, 'chính tệp chạy');
  assert.equal(await resolveUltraViewerExe(J('/d', 'Moi'), files), J('/d', 'Moi', 'UltraViewer.exe'), 'bản đổi tên, bỏ tệp gỡ cài');
  assert.equal(await resolveUltraViewerExe(J('/d', 'Apps', 'Khac'), files), undefined);
  assert.equal(await resolveUltraViewerExe(J('/d', 'Trong'), files), undefined);
  assert.equal(await resolveUltraViewerExe(J('/d', 'khong-co'), files), undefined);
  assert.equal(await resolveUltraViewerExe('   ', files), undefined);
});

test('chỗ cài mặc định theo biến môi trường, đọc được registry', () => {
  const paths = defaultUltraViewerPaths({ 'ProgramFiles(x86)': 'D:\\Program Files (x86)', ProgramFiles: 'D:\\Program Files', LOCALAPPDATA: 'D:\\Users\\a\\AppData\\Local' });
  assert.equal(paths[0], 'D:\\Program Files (x86)\\UltraViewer\\UltraViewer_Desktop.exe');
  assert.ok(paths.includes('C:\\Program Files\\UltraViewer\\UltraViewer_Desktop.exe'));
  assert.ok(paths.includes('D:\\Users\\a\\AppData\\Local\\Programs\\UltraViewer\\UltraViewer_Desktop.exe'));
  assert.equal(new Set(paths.map((p) => p.toLowerCase())).size, paths.length, 'không trùng');
  assert.deepEqual(parseRegistryOutput('E:\\UV\\\r\n"E:\\UV\\UltraViewer_Desktop.exe",0\r\n\r\n'), ['E:\\UV\\', 'E:\\UV\\UltraViewer_Desktop.exe']);
});

test('hộp chọn thư mục: đường dẫn và tiêu đề chỉ đi qua biến môi trường', async () => {
  const { runner, calls } = fakeRunner(() => ({ code: 4 }));
  const title = 'Chọn thư mục "PetServe Z" trong Google Drive';
  await pickFolder(runner, title);
  assert.equal(calls[0]!.env?.ZDESK_PICK_START, '');
  for (const quote of ["'", '‘', '’', '‚', '‛']) {
    const start = 'C:\\Apps' + quote + '; Write-Output PWNED #';
    await pickFolder(runner, title, start);
    const { args, env } = calls.at(-1)!;
    assert.deepEqual(args, calls[0]!.args);
    assert.equal(env?.ZDESK_PICK_START, start);
    assert.equal(env?.ZDESK_PICK_TITLE, title);
    const script = Buffer.from(args.at(-1)!, 'base64').toString('utf16le');
    assert.equal(script, folderPickerScript());
    assert.ok(!script.includes(start) && !script.includes(title));
    assert.doesNotMatch(script, /PWNED/);
    assert.match(script, /\$start = \$env:ZDESK_PICK_START/);
    assert.match(script, /\$dlg\.Description = \$env:ZDESK_PICK_TITLE/);
  }
});

test('hộp chọn thư mục: Hủy, chọn được, lỗi', async () => {
  let answer = { code: 4, stdout: '' };
  const { runner, calls } = fakeRunner(() => answer);
  assert.equal(await pickFolder(runner, 'Chọn thư mục'), undefined);
  assert.ok(calls[0]!.args.includes('-STA'), 'hộp chọn cần chế độ STA');
  answer = { code: 0, stdout: 'D:\\Apps\\UltraViewer\r\n' };
  assert.equal(await pickFolder(runner, 'Chọn thư mục', 'D:\\Apps'), 'D:\\Apps\\UltraViewer');
  answer = { code: 1, stdout: '' };
  await assert.rejects(pickFolder(runner, 'Chọn thư mục'), /Không mở được hộp chọn thư mục/);
});

test('RemoteAccess dùng thư mục Owner chọn, rồi tới registry khi không thấy ở chỗ mặc định', async () => {
  const uv = J('/e', 'UV');
  const files = fakeFiles({ [uv]: ['UltraViewer_Desktop.exe'], [J(uv, 'UltraViewer_Desktop.exe')]: '' });
  const exists = async (f: string) => (await files.kind(f)) !== undefined;
  const { runner, calls } = fakeRunner(() => ({ stdout: `${uv}\r\n` }));
  const chosen = new RemoteAccess({ runner, provider: 'ultraviewer', platform: 'win32', ultraviewerPath: uv, files, exists, env: {} });
  assert.equal(await chosen.findExe('ultraviewer'), J(uv, 'UltraViewer_Desktop.exe'));
  assert.equal(calls.length, 0, 'đã chọn thì không đọc registry');

  const wrong = new RemoteAccess({ runner, provider: 'ultraviewer', platform: 'win32', ultraviewerPath: J('/e', 'sai'), files, exists, env: {} });
  assert.equal(await wrong.findExe('ultraviewer'), undefined);
  await assert.rejects(wrong.open(), /Thư mục đã chọn .* không có UltraViewer_Desktop.exe/);

  const auto = new RemoteAccess({ runner, provider: 'ultraviewer', platform: 'win32', files, exists, env: {} });
  assert.equal(await auto.findExe('ultraviewer'), J(uv, 'UltraViewer_Desktop.exe'), 'tìm qua registry');
  const linux = new RemoteAccess({ runner, provider: 'ultraviewer', platform: 'linux', files, exists, env: {} });
  const before = calls.length;
  assert.equal(await linux.findExe('ultraviewer'), undefined);
  assert.equal(calls.length, before, 'không gọi PowerShell ngoài Windows');
});

test('lưu và bỏ đường dẫn UltraViewer trong tệp cấu hình, giữ nguyên phần khác', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-cfg-'));
  const file = J(dir, 'zdesk.config.json');
  await writeFile(file, `\uFEFF${JSON.stringify({ servers: {}, remote: { port: 47231 } })}`);
  const saved = await setRemoteSetting(file, 'ultraviewerPath', 'D:\\Apps\\UltraViewer\\UltraViewer_Desktop.exe');
  assert.equal(saved.remote?.ultraviewerPath, 'D:\\Apps\\UltraViewer\\UltraViewer_Desktop.exe');
  const raw = JSON.parse(await readFile(file, 'utf8'));
  assert.deepEqual(raw, { servers: {}, remote: { port: 47231, ultraviewerPath: 'D:\\Apps\\UltraViewer\\UltraViewer_Desktop.exe' } });
  assert.equal((await loadConfig(file)).remote?.ultraviewerPath, 'D:\\Apps\\UltraViewer\\UltraViewer_Desktop.exe');
  await setRemoteSetting(file, 'ultraviewerPath', undefined);
  assert.equal((await loadConfig(file)).remote?.ultraviewerPath, undefined);
  await assert.rejects(setRemoteSetting(file, 'ultraviewerPath', '  '), ConfigError);
  assert.equal((await loadConfig(file)).remote?.ultraviewerPath, undefined, 'giá trị sai thì không ghi');

  const noRemote = J(dir, 'khong-remote.json');
  await writeFile(noRemote, JSON.stringify({ servers: {} }));
  await assert.rejects(setRemoteSetting(noRemote, 'ultraviewerPath', 'D:\\UV'), /chưa có mục "remote"/);
});
