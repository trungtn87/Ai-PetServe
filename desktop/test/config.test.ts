import assert from 'node:assert/strict';
import { mkdtemp, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { ConfigError, DEFAULT_TIMEOUT_MS, loadConfig, parseConfig, resolveConfigPath } from '../src/config.js';

function problemsOf(raw: unknown): string[] {
  try {
    parseConfig(raw, 'x.json');
  } catch (error) {
    assert.ok(error instanceof ConfigError);
    return error.problems;
  }
  assert.fail('mong có ConfigError');
}

test('cấu hình hợp lệ được đọc với giá trị mặc định', () => {
  const config = parseConfig({ servers: { notes: { command: ' node ', args: ['a.js'] } } }, '/cfg/z.json');
  const server = config.servers.get('notes');
  assert.ok(server);
  assert.equal(server.command, 'node');
  assert.deepEqual(server.args, ['a.js']);
  assert.deepEqual(server.allowWriteTools, []);
  assert.equal(server.timeoutMs, DEFAULT_TIMEOUT_MS);
});

test('cwd tương đối được tính từ thư mục chứa tệp cấu hình', () => {
  const config = parseConfig({ servers: { a: { command: 'node', cwd: 'mcp' } } }, '/cfg/z.json');
  assert.equal(config.servers.get('a')?.cwd, path.resolve('/cfg', 'mcp'));
});

test('thiếu servers hoặc servers trống báo lỗi rõ', () => {
  assert.match(problemsOf({})[0]!, /thiếu "servers"/);
  assert.match(problemsOf({ servers: {} })[0]!, /đang trống/);
  assert.match(problemsOf([])[0]!, /đối tượng JSON/);
});

test('gom mọi lỗi của từng server, chỉ ra đúng khóa', () => {
  const problems = problemsOf({
    servers: {
      'tên có dấu': { command: 'node' },
      a: { args: 'x', env: { K: 1 }, timeoutMs: 5, oops: true },
    },
  });
  assert.ok(problems.some((p) => p.startsWith('servers.tên có dấu:')));
  assert.ok(problems.some((p) => p.startsWith('servers.a.command:')));
  assert.ok(problems.some((p) => p.startsWith('servers.a.args:')));
  assert.ok(problems.some((p) => p.startsWith('servers.a.env.K:')));
  assert.ok(problems.some((p) => p.startsWith('servers.a.timeoutMs:')));
  assert.ok(problems.some((p) => p.startsWith('servers.a.oops:')));
});

test('tệp không tồn tại và JSON hỏng báo lỗi rõ', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-cfg-'));
  await assert.rejects(loadConfig(path.join(dir, 'none.json')), /không tìm thấy tệp/);
  const broken = path.join(dir, 'broken.json');
  await writeFile(broken, '{ "servers": ');
  await assert.rejects(loadConfig(broken), /không phải JSON hợp lệ/);
});

test('tệp có BOM (Notepad trên Windows) vẫn đọc được', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-cfg-'));
  const file = path.join(dir, 'bom.json');
  await writeFile(file, '﻿{"servers":{"a":{"command":"node"}}}');
  const config = await loadConfig(file);
  assert.ok(config.servers.has('a'));
});

test('thứ tự chọn đường dẫn cấu hình: --config, ZDESK_CONFIG, mặc định', () => {
  assert.equal(resolveConfigPath('a.json', { ZDESK_CONFIG: 'b.json' }, '/w'), path.resolve('/w', 'a.json'));
  assert.equal(resolveConfigPath(undefined, { ZDESK_CONFIG: 'b.json' }, '/w'), path.resolve('/w', 'b.json'));
  assert.equal(resolveConfigPath(undefined, {}, '/w'), path.resolve('/w', 'zdesk.config.json'));
});
