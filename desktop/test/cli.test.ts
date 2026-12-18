import assert from 'node:assert/strict';
import { writeFile } from 'node:fs/promises';
import path from 'node:path';
import { test } from 'node:test';
import { EXIT_FAILED, EXIT_OK, EXIT_USAGE, parseToolArgs } from '../src/app.js';
import { fakeServer, run, writeConfig } from './helpers.js';

test('gọi được công cụ chỉ đọc và nhận kết quả', async () => {
  const config = await writeConfig({ notes: fakeServer() });
  const listed = await run(['call', 'notes', 'list_notes', '--config', config]);
  assert.equal(listed.code, EXIT_OK, listed.err);
  assert.equal(listed.out, 'ghi chú mẫu 1\nghi chú mẫu 2');

  const echoed = await run(['call', 'notes', 'echo', '{"text":"xin chào"}', '--config', config]);
  assert.equal(echoed.code, EXIT_OK, echoed.err);
  assert.equal(echoed.out, 'echo: xin chào');
});

test('tham số đọc được từ tệp và in JSON gốc khi có --json', async () => {
  const config = await writeConfig({ notes: fakeServer() });
  const argsFile = path.join(path.dirname(config), 'args.json');
  await writeFile(argsFile, '{"text":"từ tệp"}');
  const result = await run(['call', 'notes', 'echo', '--args-file', argsFile, '--json', '--config', config]);
  assert.equal(result.code, EXIT_OK, result.err);
  const raw = JSON.parse(result.out) as { content: { text: string }[] };
  assert.equal(raw.content[0]?.text, 'echo: từ tệp');
});

test('liệt kê công cụ kèm mức quyền', async () => {
  const config = await writeConfig({ notes: fakeServer({ allowWriteTools: [] }) });
  const result = await run(['tools', 'notes', '--config', config]);
  assert.equal(result.code, EXIT_OK, result.err);
  assert.match(result.out, /^list_notes\t\[chỉ đọc\]/m);
  assert.match(result.out, /^add_note\t\[ghi, chưa cho phép\]/m);
});

test('công cụ ghi bị chặn cho tới khi Owner thêm vào allowWriteTools', async () => {
  const blockedConfig = await writeConfig({ notes: fakeServer() });
  const blocked = await run(['call', 'notes', 'add_note', '{"text":"x"}', '--config', blockedConfig]);
  assert.equal(blocked.code, EXIT_FAILED);
  assert.match(blocked.err, /\[TOOL_NOT_ALLOWED\].*allowWriteTools/);

  const allowedConfig = await writeConfig({ notes: fakeServer({ allowWriteTools: ['add_note'] }) });
  const allowed = await run(['call', 'notes', 'add_note', '{"text":"x"}', '--config', allowedConfig]);
  assert.equal(allowed.code, EXIT_OK, allowed.err);
  assert.equal(allowed.out, 'đã thêm: x');
});

test('công cụ không có và tham số sai báo lỗi rõ', async () => {
  const config = await writeConfig({ notes: fakeServer() });
  const missing = await run(['call', 'notes', 'nope', '--config', config]);
  assert.equal(missing.code, EXIT_FAILED);
  assert.match(missing.err, /\[TOOL_NOT_FOUND\].*list_notes/);

  const badArgs = await run(['call', 'notes', 'echo', '{"text":5}', '--config', config]);
  assert.equal(badArgs.code, EXIT_FAILED);
  assert.match(badArgs.err, /echo|text/);
});

test('công cụ trả isError thì mã thoát 1 và in lời báo của server', async () => {
  const config = await writeConfig({ notes: fakeServer() });
  const result = await run(['call', 'notes', 'fail', '--config', config]);
  assert.equal(result.code, EXIT_FAILED);
  assert.match(result.err, /không tìm thấy dữ liệu giả/);
});

test('server sập giữa lần gọi: Z Desk báo lỗi, kèm dòng stderr cuối, không sập theo', async () => {
  const config = await writeConfig({ notes: fakeServer() });
  const result = await run(['call', 'notes', 'crash', '--config', config]);
  assert.equal(result.code, EXIT_FAILED);
  assert.match(result.err, /\[SERVER_CRASHED\]/);
  assert.match(result.err, /sập theo yêu cầu/);
  // Vẫn gọi tiếp được ngay sau đó.
  const after = await run(['call', 'notes', 'list_notes', '--config', config]);
  assert.equal(after.code, EXIT_OK, after.err);
});

test('server dừng ngay khi khởi động và lệnh không tồn tại đều báo lỗi rõ', async () => {
  const config = await writeConfig({
    dead: fakeServer({ env: { FAKE_MODE: 'exit-on-start' } }),
    ghost: { command: 'zdesk-lenh-khong-co-that', timeoutMs: 5_000 },
  });
  const dead = await run(['tools', 'dead', '--config', config]);
  assert.equal(dead.code, EXIT_FAILED);
  assert.match(dead.err, /\[(SERVER_START_FAILED|SERVER_CRASHED)\]/);
  assert.match(dead.err, /cấu hình giả bị thiếu/);

  const ghost = await run(['tools', 'ghost', '--config', config]);
  assert.equal(ghost.code, EXIT_FAILED);
  assert.match(ghost.err, /\[SERVER_START_FAILED\].*Không tìm thấy lệnh/);
});

test('server treo khi khởi động hoặc công cụ treo thì dừng theo timeoutMs', async () => {
  const config = await writeConfig({
    silent: fakeServer({ env: { FAKE_MODE: 'silent' }, timeoutMs: 500 }),
    // Cho server khởi động xong để kiểm tra timeout của công cụ hang.
    notes: fakeServer(),
  });
  const silent = await run(['tools', 'silent', '--config', config]);
  assert.equal(silent.code, EXIT_FAILED);
  assert.match(silent.err, /\[SERVER_TIMEOUT\]/);

  const hang = await run(['call', 'notes', 'hang', '--config', config]);
  assert.equal(hang.code, EXIT_FAILED);
  assert.match(hang.err, /\[TOOL_TIMEOUT\]/);
});

test('check báo từng server, server hỏng không chặn server tốt', async () => {
  const config = await writeConfig({
    dead: fakeServer({ env: { FAKE_MODE: 'exit-on-start' } }),
    notes: fakeServer(),
  });
  const result = await run(['check', '--config', config]);
  assert.equal(result.code, EXIT_FAILED);
  assert.match(result.out, /^LỖI {2}dead:/m);
  assert.match(result.out, /^OK {3}notes: 7 công cụ, 6 chỉ đọc$/m);
});

test('lệnh, cấu hình và tham số sai trả mã 2 với hướng dẫn', async () => {
  const config = await writeConfig({ notes: fakeServer() });
  assert.equal((await run([])).code, EXIT_USAGE);
  assert.equal((await run(['--help'])).code, EXIT_OK);
  const unknown = await run(['xoa', '--config', config]);
  assert.equal(unknown.code, EXIT_USAGE);
  assert.match(unknown.err, /Không có lệnh "xoa"/);
  const noServer = await run(['tools', 'khac', '--config', config]);
  assert.equal(noServer.code, EXIT_USAGE);
  assert.match(noServer.err, /Có: notes/);
  const badJson = await run(['call', 'notes', 'echo', '{text}', '--config', config]);
  assert.equal(badJson.code, EXIT_USAGE);
  const missingConfig = await run(['servers', '--config', path.join(path.dirname(config), 'khong-co.json')]);
  assert.equal(missingConfig.code, EXIT_USAGE);
  assert.match(missingConfig.err, /không tìm thấy tệp/);
});

test('parseToolArgs chỉ nhận đối tượng JSON', () => {
  assert.deepEqual(parseToolArgs(undefined), {});
  assert.deepEqual(parseToolArgs('  '), {});
  assert.deepEqual(parseToolArgs('{"a":1}'), { a: 1 });
  assert.throws(() => parseToolArgs('[1]'), /đối tượng JSON/);
});
