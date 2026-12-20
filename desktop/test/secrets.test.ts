import assert from 'node:assert/strict';
import { mkdtemp, utimes } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { plainProtector, runPowerShellWithInput, SecretStore } from '../src/agent/secrets.js';
import { agentRig, answer, finished, GEMINI_KEY, CLAUDE_KEY, waitJob } from './agent-fakes.js';

test('SecretStore tuần tự hóa set/remove song song giữa các cửa sổ cùng tiến trình', async () => {
  const file = path.join(await mkdtemp(path.join(os.tmpdir(), 'zdesk-keys-')), 'keys.json');
  const a = new SecretStore(file, plainProtector);
  const b = new SecretStore(file, plainProtector);
  await Promise.all([a.set('gemini', GEMINI_KEY), b.set('claude', CLAUDE_KEY)]);
  assert.equal(await a.get('gemini'), GEMINI_KEY);
  assert.equal(await a.get('claude'), CLAUDE_KEY);
  await Promise.all([a.remove('claude'), a.set('gemini', 'new-gemini-test'), b.set('claude', 'new-claude-test'), b.remove('gemini')]);
  assert.equal(await a.get('gemini'), undefined);
  assert.equal(await a.get('claude'), 'new-claude-test');
});

test('một lần mã hóa lỗi không chặn lượt ghi tiếp theo', async () => {
  const file = path.join(await mkdtemp(path.join(os.tmpdir(), 'zdesk-keys-')), 'keys.json');
  const store = new SecretStore(file, {
    ...plainProtector,
    protect: async key => {
      if (key === GEMINI_KEY) throw new Error('lỗi thử');
      return plainProtector.protect(key);
    },
  });
  await Promise.all([
    assert.rejects(store.set('gemini', GEMINI_KEY), /Không mã hóa được khóa/),
    store.set('claude', CLAUDE_KEY),
  ]);
  assert.deepEqual(await store.status(), { gemini: false, claude: true });
});

test('việc kế tiếp dùng lại khóa đã giải mã, làm mới khi mtime đổi', async () => {
  let reads = 0;
  const rig = await agentRig({
    gemini: [answer('Một'), answer('Hai'), answer('Ba')],
    protector: { ...plainProtector, unprotect: async stored => {
      reads++;
      return plainProtector.unprotect(stored);
    } },
  });
  async function run() {
    const job = await rig.service.submit({ source: 'desk', text: 'Thử' });
    assert.equal((await waitJob(rig, job.id, finished)).state, 'done');
  }
  await run();
  assert.equal(reads, 2);
  await run();
  assert.equal(reads, 2);
  await utimes(rig.agent.secretsFile, new Date(0), new Date(0));
  await run();
  assert.equal(reads, 4);
});

test('PowerShell đóng stdin sớm không làm Z Desk thoát', { skip: process.platform !== 'win32' }, async () => {
  await assert.rejects(runPowerShellWithInput('exit 7', 'x'.repeat(4 * 1024 * 1024)), /PowerShell thoát mã 7/);
});
