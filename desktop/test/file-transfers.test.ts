import { test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import path from 'node:path';
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { randomUUID } from 'node:crypto';
import { CHUNK, shaBytes, Transfers, youtubeLink } from '../src/remote/transfers.js';
import { startServer } from '../src/remote/server.js';
import type { Envelope } from '../src/remote/protocol.js';
import { RemoteAgent } from '../src/remote/agent.js';
import { PowerController } from '../src/remote/power.js';
import { RemoteAccess } from '../src/remote/remoteAccess.js';
import { makeRig } from './fakes.js';
import { FakePhone, readReply } from './phone.js';

test('/v1/file từ chối lệnh khác, chữ ký sai và quá giới hạn trước khi đọc 1 MiB', async (t) => {
  const rig = await makeRig();
  const { state, pending } = await rig.store.openPairing(rig.clock.now);
  const phone = new FakePhone();
  const other = new FakePhone();
  assert.equal((await rig.agent.pair(phone.pairEnvelope(pending.token))).status, 200);
  const { server, url } = await startServer(rig.agent, '127.0.0.1', 0);
  t.after(() => { server.closeAllConnections(); server.close(); });

  function headerOnly(packet: unknown) {
    return new Promise<number>((resolve, reject) => {
      const req = http.request(url + '/v1/file', {
        method: 'POST',
        headers: {
          expect: '100-continue',
          'content-length': CHUNK,
          'x-zdesk-command': Buffer.from(JSON.stringify(packet)).toString('base64url'),
        },
        signal: AbortSignal.timeout(3000),
      }, res => {
        let body = '';
        res.on('data', chunk => { body += chunk; });
        res.on('end', () => {
          assert.equal(readReply(JSON.parse(body), state.desk.publicKey).ok, false);
          resolve(res.statusCode!);
        });
      });
      req.on('error', reject);
      req.on('continue', () => req.destroy(new Error('Máy chủ đòi đọc dữ liệu trước khi từ chối')));
      req.flushHeaders();
    });
  }

  for (const action of ['power.shutdown', 'file.create', 'file.unknown']) {
    assert.equal(await headerOnly(phone.command(action)), 400);
  }
  assert.equal(rig.calls.length, 0);
  for (let i = 0; i < 10; i++) {
    assert.equal(await headerOnly(phone.command('file.write', {}, other.sign)), 401);
  }
  assert.equal(await headerOnly(phone.command('file.write')), 429);
});

test('authenticated file transport resumes after restart, rejects wrong bytes and isolates each phone', async (t) => {
  const root = await mkdtemp(path.join(tmpdir(), 'zdesk-wire-'));
  t.after(() => rm(root, { recursive: true, force: true }));
  const rig = await makeRig(),
    transfers = new Transfers(path.join(root, 'jobs'), undefined, path.join(root, 'received'));
  const agent = new RemoteAgent({
    store: rig.store,
    transfers,
    power: {} as PowerController,
    access: {} as RemoteAccess,
  });
  const { server, url } = await startServer(agent, '127.0.0.1', 0);
  t.after(() => {
    server.closeAllConnections();
    server.close();
  });
  const phone = new FakePhone(),
    other = new FakePhone();
  for (const who of [phone, other]) {
    const { pending } = await rig.store.openPairing(Date.now());
    assert.equal((await agent.pair(who.pairEnvelope(pending.token))).status, 200);
  }
  const key = (await rig.store.load()).desk.publicKey;
  async function cmd(action: string, params: Record<string, unknown>, who = phone) {
    const res = await agent.command(who.command(action, { params }));
    const data = readReply(res.body, key);
    assert.equal(data.ok, true, JSON.stringify(data.error));
    return data.result as Record<string, unknown>;
  }
  async function block(action: string, params: Record<string, unknown>, bytes = Buffer.alloc(0)) {
    const packet = phone.command(action, { params });
    return fetch(url + '/v1/file', {
      method: 'POST',
      headers: { 'x-zdesk-command': Buffer.from(JSON.stringify(packet)).toString('base64url') },
      body: new Uint8Array(bytes),
    });
  }
  const invalid = await block('file.list', {});
  assert.equal(invalid.status, 400);
  assert.equal(readReply(await invalid.json() as Envelope, key).error?.code, 'UNKNOWN_ACTION');
  const data = Buffer.alloc(CHUNK + 733, 21),
    id = randomUUID(),
    name = 'thử nghiệm.wav';
  const meta = { id, name, size: data.length, sha: shaBytes(data) };
  assert.equal((await cmd('file.create', meta)).offset, 0);
  const first = data.subarray(0, CHUNK),
    remainder = data.subarray(CHUNK);
  assert.equal((await block('file.write', { id, offset: 0, sha: 'bad' }, first)).status, 400);
  assert.equal((await block('file.write', { id, offset: 0, sha: shaBytes(first) }, first)).status, 200);
  const reopened = new Transfers(path.join(root, 'jobs'), undefined, path.join(root, 'received'));
  assert.equal(((await reopened.run(phone.deviceId, 'file.create', meta)) as { offset: number }).offset, CHUNK);
  assert.equal((await block('file.write', { id, offset: CHUNK, sha: shaBytes(remainder) }, remainder)).status, 200);
  assert.equal((await cmd('file.finish', { id })).state, 'done');
  const received = path.join(root, 'received', phone.deviceId, id, name);
  assert.deepEqual(await readFile(received), data);
  assert.equal((await cmd('file.create', meta)).state, 'done');
  const offer = await transfers.offer(phone.deviceId, received);
  assert.deepEqual((await cmd('file.list', {}, other)).entries, []);
  assert.equal((await agent.command(other.command('file.read', { params: { id: offer, offset: 0 } }))).status, 400);
  const download = await block('file.read', { id: offer, offset: CHUNK });
  const signed = JSON.parse(Buffer.from(download.headers.get('x-zdesk-result')!, 'base64url').toString());
  assert.deepEqual(readReply(signed, key).result, { sha: shaBytes(remainder) });
  assert.deepEqual(Buffer.from(await download.arrayBuffer()), remainder);
  await cmd('file.ack', { id: offer, sha: meta.sha });
  assert.deepEqual((await cmd('file.list', {})).entries, []);
});

test('music uses the same delivery queue; offline fixture, failure, retry and cancellation', async (t) => {
  const root = await mkdtemp(path.join(tmpdir(), 'zdesk-audio-'));
  t.after(() => rm(root, { recursive: true, force: true }));
  let calls = 0;
  const transfers = new Transfers(root, async (_exe, args) => {
    if (++calls === 1) return { code: 127, stdout: '', stderr: '' };
    await writeFile(args[args.indexOf('-o') + 1]!.replace('%(ext)s', 'm4a'), Buffer.from('sample'));
    // Giống yt-dlp.exe trên Windows: stdout hỏng dấu, tệp in ra vẫn là UTF-8.
    await writeFile(args[args.indexOf('--print-to-file') + 2]!, 'Không phải bài thật ft. Ca sĩ giả\n', 'utf8');
    return { code: 0, stdout: 'Kh\ufffdng ph\ufffdi b\ufffdi th\ufffdt', stderr: '' };
  });
  const device = 'phone-test',
    id = randomUUID(),
    url = 'https://youtu.be/abcdefghijk';
  assert.equal(youtubeLink(url), 'https://www.youtube.com/watch?v=abcdefghijk');
  assert.throws(() => youtubeLink('https://example.com/watch?v=abcdefghijk'));
  async function wait(state: string) {
    for (let i = 0; i < 100; i++) {
      const list = (await transfers.run(device, 'file.list', {})) as { entries: { state: string; sha: string }[] };
      if (list.entries[0]?.state === state) return list.entries[0];
      await new Promise((r) => setTimeout(r, 10));
    }
    throw Error(state);
  }
  await transfers.run(device, 'file.music', { id, url });
  await wait('failed');
  await transfers.run(device, 'file.music', { id, url });
  const ready = (await wait('ready')) as { sha: string; name?: string };
  assert.equal(ready.sha, shaBytes(Buffer.from('sample')));
  assert.equal(ready.name, 'YT - Không phải bài thật ft. Ca sĩ giả.m4a');
  assert.deepEqual(await transfers.run(device, 'file.read', { id, offset: 0 }), Buffer.from('sample'));
  await transfers.run(device, 'file.cancel', { id });
  assert.deepEqual(await transfers.run(device, 'file.list', {}), { entries: [] });
});
