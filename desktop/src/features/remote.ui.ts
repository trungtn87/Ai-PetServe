import { readFile } from 'node:fs/promises';
import path from 'node:path';
import type { RemoteConfig } from '../config.js';
import { createPairing, ping, remoteCheck, resolveListenHost, RemoteSetupError } from '../remote/commands.js';
import { readControl, requestStop } from '../remote/control.js';
import { StateStore } from '../remote/state.js';
import { qrMatrix } from '../ui/qr.js';
import { spawnBackground } from '../ui/window.js';
import { launcherOf } from './launcher.js';
import { UsageError, type FeatureUi, type UiContext } from './types.js';

async function remoteOf(ctx: UiContext): Promise<{ remote: RemoteConfig; file: string }> {
  const config = await ctx.config();
  if (!config.remote) {
    throw new UsageError('Tệp cấu hình chưa có mục "remote". Thêm "remote": {} vào tệp cấu hình để bật điều khiển từ xa.');
  }
  return { remote: config.remote, file: config.file };
}

async function waitFor(check: () => Promise<boolean>, ms: number): Promise<boolean> {
  const until = Date.now() + ms;
  while (Date.now() < until) {
    if (await check()) return true;
    await new Promise((r) => setTimeout(r, 300));
  }
  return check();
}

async function lastLogLines(file: string, count: number): Promise<string> {
  try {
    const lines = (await readFile(file, 'utf8')).trim().split(/\r?\n/);
    return lines.slice(-count).join('\n');
  } catch {
    return '';
  }
}

export const remoteUi: FeatureUi = {
  label: 'Điều khiển từ xa',
  actions: (ctx) => {
    const remoteIo = ctx.io;
    return {
      status: async () => {
        const { remote } = await remoteOf(ctx);
        let host: string | undefined;
        let listenError: string | undefined;
        try {
          host = resolveListenHost(remote, remoteIo);
        } catch (error) {
          if (!(error instanceof RemoteSetupError)) throw error;
          listenError = error.message;
        }
        const state = await new StateStore(remote.stateFile).load();
        return {
          host: host ?? null,
          port: remote.port,
          listenError: listenError ?? null,
          listening: host ? await ping(host, remote.port) : false,
          background: Boolean(await readControl(remote.stateFile)),
          deskName: state.deskName,
          devices: state.devices.map((d) => ({ id: d.id, name: d.name, pairedAt: d.pairedAt })),
        };
      },
      start: async () => {
        const { remote, file } = await remoteOf(ctx);
        const host = resolveListenHost(remote, remoteIo);
        if (await ping(host, remote.port)) return { listening: true };
        const log = path.join(path.dirname(file), 'zdesk.log');
        const args = ['serve', '--config', file];
        if (ctx.io.spawnBackground) ctx.io.spawnBackground(args, log);
        else spawnBackground(launcherOf(ctx.io), args, log);
        if (await waitFor(() => ping(host, remote.port), 10_000)) return { listening: true };
        const tail = await lastLogLines(log, 3);
        throw new RemoteSetupError(`Chưa bật được việc nhận lệnh.${tail ? `\n${tail}` : ''}`);
      },
      stop: async () => {
        const { remote } = await remoteOf(ctx);
        if (!(await requestStop(remote.stateFile))) {
          throw new RemoteSetupError('Không tìm thấy việc nhận lệnh nào đang chạy nền để tắt.');
        }
        const host = resolveListenHost(remote, remoteIo);
        await waitFor(async () => !(await ping(host, remote.port)), 5000);
        return { listening: false };
      },
      pair: async () => {
        const { remote } = await remoteOf(ctx);
        const p = await createPairing(remote, remoteIo);
        return {
          qr: qrMatrix(JSON.stringify(p.code)),
          expiresAt: p.expiresAt,
          host: p.code.host,
          port: p.code.port,
          reachable: p.reachable,
          wake: p.wake ? { name: p.wake.interfaceName, mac: p.wake.mac } : null,
        };
      },
      unpair: async (body) => {
        const { remote } = await remoteOf(ctx);
        if (typeof body.id !== 'string') throw new UsageError('Thiếu mã điện thoại.');
        return { removed: await new StateStore(remote.stateFile).removeDevice(body.id) };
      },
      viewer: async () => {
        const { remote } = await remoteOf(ctx);
        const lines: string[] = [];
        const ok = await remoteCheck(remote, { ...remoteIo, out: (l) => lines.push(l), err: (l) => lines.push(l) });
        return { ok, lines };
      },
    };
  },
  script: String.raw`
ZDesk.panel('remote', async function (el, kit) {
  const s = await kit.call('status');

  const listen = kit.card('Nhận lệnh từ điện thoại');
  listen.head.append(kit.badge(s.listening ? 'Đang nhận lệnh' : 'Đang tắt', s.listening ? 'good' : ''));
  if (s.listenError) listen.body.append(kit.message(s.listenError, 'warn'));
  else listen.body.append(kit.h('dl', { class: 'facts' },
    kit.h('dt', null, 'Tên máy'), kit.h('dd', null, s.deskName),
    kit.h('dt', null, 'Địa chỉ'), kit.h('dd', { class: 'mono' }, s.host + ':' + s.port)));
  const la = kit.h('div', { class: 'actions' });
  if (!s.listening && !s.listenError) la.append(kit.button('Bật nhận lệnh', async function () { await kit.call('start'); kit.toast('Z Desk đang nhận lệnh.', 'good'); await kit.refresh(); }, 'primary'));
  if (s.listening && s.background) la.append(kit.button('Tắt nhận lệnh', async function () { await kit.call('stop'); kit.toast('Đã tắt nhận lệnh.'); await kit.refresh(); }));
  listen.body.append(kit.message('Việc nhận lệnh chạy nền, vẫn tiếp tục khi bạn đóng cửa sổ này.'), la);
  el.append(listen.el);

  const pair = kit.card('Ghép cặp điện thoại');
  const pairBox = kit.h('div');
  pair.body.append(kit.message('Mở PetServe Z trên điện thoại, chọn Ghép cặp máy tính rồi quét mã. Mã dùng một lần, hết hạn sau 5 phút.'), pairBox);
  if (!s.listenError) pair.body.append(kit.h('div', { class: 'actions' }, kit.button('Tạo mã QR', async function () {
    const p = await kit.call('pair');
    const info = kit.h('div', null,
      kit.h('p', null, 'Hết hạn lúc ' + kit.when(new Date(p.expiresAt).toISOString())),
      p.wake ? kit.h('p', { class: 'sub' }, 'Bật máy từ xa gửi tới card ' + p.wake.name + ' (' + p.wake.mac + ').') : kit.message('Không thấy card mạng dây để bật máy từ xa.', 'warn'),
      p.reachable ? null : kit.message('Z Desk chưa nhận lệnh. Bấm Bật nhận lệnh ở trên trước khi quét.', 'warn'));
    pairBox.replaceChildren(kit.h('div', { class: 'qr-box' }, kit.qr(p.qr), info));
  }, 'primary')));
  el.append(pair.el);

  const devices = kit.card('Điện thoại đã ghép');
  if (s.devices.length === 0) devices.body.append(kit.message('Chưa có điện thoại nào.'));
  else devices.body.append(kit.h('ul', { class: 'list' }, s.devices.map(function (d) {
    return kit.h('li', null,
      kit.h('div', null, kit.h('strong', null, d.name), kit.h('div', { class: 'sub' }, 'Ghép lúc ' + kit.when(d.pairedAt))),
      kit.button('Gỡ', async function () {
        if (!confirm('Gỡ ' + d.name + '? Điện thoại này sẽ không gửi lệnh tới máy được nữa.')) return;
        await kit.call('unpair', { id: d.id });
        await kit.refresh();
      }, 'danger'));
  })));
  el.append(devices.el);

  const viewer = kit.card('UltraViewer');
  const vbox = kit.h('div');
  viewer.body.append(kit.message('Thử đọc ID và mật khẩu UltraViewer trên máy này. Mật khẩu không hiện ra, chỉ hiện số ký tự.'), vbox,
    kit.h('div', { class: 'actions' }, kit.button('Kiểm tra', async function () {
      const r = await kit.call('viewer');
      vbox.replaceChildren(kit.message(r.lines.join('\n'), r.ok ? 'good' : 'warn'));
    })));
  el.append(viewer.el);
});
`,
};
