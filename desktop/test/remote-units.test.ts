import assert from 'node:assert/strict';
import { test } from 'node:test';
import { parseConfig } from '../src/config.js';
import { generateAgreementPair, generateSigningPair, open, seal, signBytes, verifyBytes } from '../src/remote/crypto.js';
import { broadcastOf, findTailscaleAddress, guessWakeTarget } from '../src/remote/network.js';
import { pickUltraViewerCredentials, processNameOf, RemoteAccess, shapeOf, uiDumpScript } from '../src/remote/remoteAccess.js';
import { remoteCheck } from '../src/remote/commands.js';
import { fakeRunner } from './fakes.js';
import { ULTRA_ELEMENTS } from './fakes.js';

test('chữ ký Ed25519 khớp, sửa một byte là hỏng', () => {
  const pair = generateSigningPair();
  const data = Buffer.from('lệnh mẫu');
  const sig = signBytes(pair, data);
  assert.equal(verifyBytes(pair.publicKey, data, sig), true);
  assert.equal(verifyBytes(pair.publicKey, Buffer.from('lệnh mẫx'), sig), false);
  assert.equal(verifyBytes(generateSigningPair().publicKey, data, sig), false);
  assert.equal(verifyBytes('khong-phai-khoa', data, sig), false);
});

test('gói kín chỉ người giữ khóa mở được, sửa bản mã là hỏng', () => {
  const phone = generateAgreementPair();
  const sealed = seal(phone.publicKey, Buffer.from('bí mật'));
  assert.equal(open(phone, sealed).toString('utf8'), 'bí mật');
  assert.throws(() => open(generateAgreementPair(), sealed));
  const tampered = { ...sealed, ct: Buffer.from(Buffer.from(sealed.ct, 'base64url').map((b, i) => (i === 0 ? b ^ 1 : b))).toString('base64url') };
  assert.throws(() => open(phone, tampered));
});

test('nhận ra ID và mật khẩu UltraViewer, không nhầm chữ trên nút', () => {
  assert.deepEqual(pickUltraViewerCredentials(ULTRA_ELEMENTS), { id: '123 456 789', password: 'k7p2' });
  const english = [
    { name: 'Your ID' }, { value: '987654321' }, { name: 'Password' }, { value: 'ab12' }, { name: 'Connect' },
  ];
  assert.deepEqual(pickUltraViewerCredentials(english), { id: '987654321', password: 'ab12' });
  const noLabel = [{ value: '111 222 333' }, { name: 'Connect' }, { value: 'x9y8' }];
  assert.deepEqual(pickUltraViewerCredentials(noLabel), { id: '111 222 333', password: 'x9y8' });
  assert.equal(pickUltraViewerCredentials([{ name: 'Đang tải' }]), undefined);
  assert.equal(pickUltraViewerCredentials([{ value: '111 222 333' }, { name: 'Connect' }]), undefined);
});

test('nhận ra ID và mật khẩu khi UltraViewer xếp chữ theo cách khác', () => {
  // ID nằm chung nhãn, mật khẩu đứng trước nhãn, khoảng trắng không ngắt dòng.
  const labelAfter = [{ name: 'ID: 123\u00a0456\u00a0789' }, { value: 'q7w8' }, { name: 'Mật khẩu' }, { name: 'Kết nối' }];
  assert.deepEqual(pickUltraViewerCredentials(labelAfter), { id: '123 456 789', password: 'q7w8' });
  // Mật khẩu ghi chung nhãn, ID 10 số không có dấu cách.
  const inline = [{ name: 'Your ID' }, { name: '1234567890' }, { name: 'Password: zx91' }];
  assert.deepEqual(pickUltraViewerCredentials(inline), { id: '1234567890', password: 'zx91' });
  // Giá trị nằm ở value, tên ở name: xét cả hai.
  const both = [{ name: 'ID', value: '222 333 444' }, { name: 'Mật khẩu', value: '' }, { id: 'txtPass', name: 'mk', value: 'r5t6' }];
  assert.deepEqual(pickUltraViewerCredentials(both), { id: '222 333 444', password: 'r5t6' });
  assert.equal(pickUltraViewerCredentials([{ name: 'Phiên bản 6.6.12' }, { name: '2026' }]), undefined, 'không nhầm số phiên bản');
});

test('đọc cửa sổ: báo cửa sổ đang ẩn và trường hợp cần quyền quản trị', async () => {
  const script = uiDumpScript('UltraViewer_Desktop');
  assert.match(script, /-like 'UltraViewer\*'/);
  assert.match(script, /notlike '\*Service\*'/);
  let code = 6;
  const { runner } = fakeRunner(() => ({ code }));
  const access = new RemoteAccess({ runner, provider: 'ultraviewer', platform: 'win32', ultraviewerPath: process.execPath });
  assert.deepEqual(await access.readUltraViewer('UltraViewer_Desktop.exe'), { elements: [], hidden: true });
  code = 5;
  await assert.rejects(access.readUltraViewer('UltraViewer_Desktop.exe'), /quyền quản trị/);
  const lines: string[] = [];
  const io = { out: (l: string) => lines.push(l), err: (l: string) => lines.push(l), runner, platform: 'win32' as const };
  const remote = { port: 1, stateFile: 'x', provider: 'ultraviewer' as const, powerDelaySeconds: 60, ultraviewerPath: process.execPath };
  assert.equal(await remoteCheck(remote, io), false);
  assert.match(lines.join('\n'), /Run as administrator/);
  code = 6;
  lines.length = 0;
  assert.equal(await remoteCheck(remote, io), false);
  assert.match(lines.join('\n'), /cửa sổ đang ẩn/);
});

test('hình dạng chữ giấu số và chữ cái', () => {
  assert.equal(shapeOf('k7p2'), 'a9a9');
  assert.equal(processNameOf('C:\\Program Files (x86)\\UltraViewer\\UltraViewer_Desktop.exe'), 'UltraViewer_Desktop');
});

const IFACES = {
  Ethernet: [{ address: '192.168.1.20', netmask: '255.255.255.0', family: 'IPv4', mac: 'aa:bb:cc:dd:ee:01', internal: false, cidr: null }],
  'Wi-Fi': [{ address: '192.168.1.30', netmask: '255.255.255.0', family: 'IPv4', mac: 'aa:bb:cc:dd:ee:02', internal: false, cidr: null }],
  Tailscale: [{ address: '100.101.102.103', netmask: '255.255.255.255', family: 'IPv4', mac: '00:00:00:00:00:00', internal: false, cidr: null }],
  'vEthernet (WSL)': [{ address: '172.20.0.1', netmask: '255.255.240.0', family: 'IPv4', mac: 'aa:bb:cc:dd:ee:03', internal: false, cidr: null }],
} as unknown as NodeJS.Dict<import('node:os').NetworkInterfaceInfo[]>;

test('tìm địa chỉ Tailscale và card mạng dây để bật máy', () => {
  assert.equal(findTailscaleAddress(IFACES), '100.101.102.103');
  assert.equal(findTailscaleAddress({}), undefined);
  assert.deepEqual(guessWakeTarget(IFACES), { mac: 'AA:BB:CC:DD:EE:01', broadcast: '192.168.1.255', interfaceName: 'Ethernet' });
  assert.equal(guessWakeTarget(IFACES, 'AA:BB:CC:DD:EE:09')?.mac, 'AA:BB:CC:DD:EE:09');
  assert.equal(broadcastOf('10.0.5.7', '255.255.0.0'), '10.0.255.255');
});

test('cấu hình remote: mặc định hợp lý, giá trị sai báo đúng chỗ, không cần servers', () => {
  const config = parseConfig({ remote: {} }, '/cfg/z.json');
  assert.equal(config.servers.size, 0);
  assert.equal(config.remote?.port, 47231);
  assert.equal(config.remote?.powerDelaySeconds, 60);
  assert.equal(config.remote?.provider, 'auto');
  assert.equal(config.remote?.stateFile.endsWith('zdesk.remote-state.json'), true);
  const mac = parseConfig({ remote: { wakeMac: 'aa-bb-cc-dd-ee-ff' } }).remote?.wakeMac;
  assert.equal(mac, 'AA:BB:CC:DD:EE:FF');
  try {
    parseConfig({ remote: { port: 80, provider: 'teamviewer', wakeMac: 'x', powerDelaySeconds: 1, extra: 1 }, oops: 1 });
    assert.fail('phải báo lỗi');
  } catch (error) {
    const problems = (error as { problems: string[] }).problems;
    for (const key of ['remote.port', 'remote.provider', 'remote.wakeMac', 'remote.powerDelaySeconds', 'remote.extra', 'oops']) {
      assert.ok(problems.some((p) => p.startsWith(`${key}:`)), key);
    }
  }
});
