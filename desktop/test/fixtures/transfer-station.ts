// Local-only companion for integration_test/desk_transfer_test.dart on an Android emulator.
import { mkdtemp, writeFile, readFile } from 'node:fs/promises';
import path from 'node:path';
import { tmpdir } from 'node:os';
import { RemoteAgent } from '../../src/remote/agent.js';
import { startServer } from '../../src/remote/server.js';
import { StateStore } from '../../src/remote/state.js';
import { Transfers } from '../../src/remote/transfers.js';
import type { RemoteAccess } from '../../src/remote/remoteAccess.js';
import type { PowerController } from '../../src/remote/power.js';

const root = await mkdtemp(path.join(tmpdir(), 'desk-android-fixture-'));
const store = new StateStore(path.join(root, 'state'));
const { state, pending } = await store.openPairing();
const transfers = new Transfers(
  path.join(root, 'jobs'),
  async (_exe, args) => {
    const audio = Buffer.alloc(44 + 32000);
    audio.write('RIFF');
    audio.writeUInt32LE(audio.length - 8, 4);
    audio.write('WAVEfmt ', 8);
    audio.writeUInt32LE(16, 16);
    audio.writeUInt16LE(1, 20);
    audio.writeUInt16LE(1, 22);
    audio.writeUInt32LE(8000, 24);
    audio.writeUInt32LE(16000, 28);
    audio.writeUInt16LE(2, 32);
    audio.writeUInt16LE(16, 34);
    audio.write('data', 36);
    audio.writeUInt32LE(32000, 40);
    await writeFile(args[args.indexOf('-o') + 1]!.replace('%(ext)s', 'wav'), audio);
    return { stdout: 'Fixture audio', stderr: '', code: 0 };
  },
  path.join(root, 'received'),
);
const agent = new RemoteAgent({ store, transfers, power: {} as PowerController, access: {} as RemoteAccess });
const { url } = await startServer(agent, '127.0.0.1', 0);
const port = Number(new URL(url).port);
await writeFile(
  process.argv[2]!,
  JSON.stringify({
    deskTest: JSON.stringify({
      v: 1,
      t: 'petserve-zdesk',
      name: 'Fixture',
      host: '127.0.0.1',
      port,
      token: pending.token,
      deskKey: state.desk.publicKey,
    }),
  }),
);
console.log('port=' + port);
const timer = setInterval(async () => {
  const device = (await store.load()).devices[0];
  if (!device) return;
  clearInterval(timer);
  const file = path.join(root, 'fixture.bin');
  await writeFile(file, Buffer.alloc(1024 * 1024 + 17, 41));
  await transfers.offer(device.id, file);
}, 200);
