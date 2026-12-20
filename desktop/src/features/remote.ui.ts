import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { setRemoteSetting, type RemoteConfig } from '../config.js';
import { buildAccess, createPairing, ping, remoteCheck, resolveListenHost, RemoteSetupError } from '../remote/commands.js';
import { readControl, requestStop } from '../remote/control.js';
import { runProcess } from '../remote/runner.js';
import { pickFolder, resolveUltraViewerExe } from '../remote/ultraviewerPath.js';
import { StateStore } from '../remote/state.js';
import { Transfers } from '../remote/transfers.js';
import { installMusicTools, musicToolPaths } from '../remote/music-tools.js';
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
    const platform = ctx.io.platform ?? process.platform;
    const runner = ctx.io.runner ?? runProcess;

    async function startListening(remote: RemoteConfig, file: string): Promise<{ listening: boolean }> {
      const host = resolveListenHost(remote, remoteIo);
      if (await ping(host, remote.port)) return { listening: true };
      const log = path.join(path.dirname(file), 'zdesk.log');
      const args = ['serve', '--config', file];
      if (ctx.io.spawnBackground) ctx.io.spawnBackground(args, log);
      else spawnBackground(launcherOf(ctx.io), args, log);
      if (await waitFor(() => ping(host, remote.port), 10_000)) return { listening: true };
      const tail = await lastLogLines(log, 3);
      throw new RemoteSetupError(`Chưa bật được việc nhận lệnh.${tail ? `\n${tail}` : ''}`);
    }

    async function stopListening(remote: RemoteConfig): Promise<{ listening: boolean }> {
      if (!(await requestStop(remote.stateFile))) {
        throw new RemoteSetupError('Không tìm thấy việc nhận lệnh nào đang chạy nền để tắt.');
      }
      const host = resolveListenHost(remote, remoteIo);
      await waitFor(async () => !(await ping(host, remote.port)), 5000);
      return { listening: false };
    }

    /** Việc nhận lệnh chạy nền đọc cấu hình lúc bật, nên bật lại để dùng đường dẫn mới. */
    async function restartIfRunning(before: RemoteConfig, file: string): Promise<boolean> {
      if (!(await readControl(before.stateFile))) return false;
      await stopListening(before);
      const { remote } = await remoteOf(ctx);
      await startListening(remote, file);
      return true;
    }

    async function viewerState(remote: RemoteConfig) {
      const access = buildAccess(remote, { ...remoteIo, runner, platform });
      const last = (await new StateStore(remote.stateFile).load()).lastRemote;
      return {
        configured: remote.ultraviewerPath ?? null,
        found: (await access.findExe('ultraviewer')) ?? null,
        canBrowse: platform === 'win32',
        last: last ? { provider: last.provider, id: last.id, at: new Date(last.at).toISOString() } : null,
      };
    }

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
        return startListening(remote, file);
      },
      stop: async () => {
        const { remote } = await remoteOf(ctx);
        return stopListening(remote);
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
      musicReady: async () => Boolean(await musicToolPaths((await remoteOf(ctx)).remote.stateFile+'.files')),
      musicSetup: async () => { await installMusicTools((await remoteOf(ctx)).remote.stateFile+'.files'); return true; },
      inboxFolder: async () => new Transfers((await remoteOf(ctx)).remote.stateFile+'.files').inboxFolder(),
      chooseInbox: async () => {
        const transfer = new Transfers((await remoteOf(ctx)).remote.stateFile+'.files');
        const chosen = await pickFolder(runner, 'Chọn thư mục nhận tệp trên PC', await transfer.inboxFolder());
        if (chosen) await transfer.setInbox(chosen);
        return transfer.inboxFolder();
      },
      viewerInfo: async () => viewerState((await remoteOf(ctx)).remote),
      viewerBrowse: async (body) => {
        if (platform !== 'win32') throw new UsageError('Hộp chọn thư mục chỉ có trên Windows. Gõ đường dẫn vào ô bên dưới.');
        const start = typeof body.start === 'string' ? body.start : undefined;
        return { folder: (await pickFolder(runner, 'Chọn thư mục cài UltraViewer (thư mục có UltraViewer_Desktop.exe)', start)) ?? null };
      },
      viewerSet: async (body) => {
        const { remote, file } = await remoteOf(ctx);
        const chosen = typeof body.path === 'string' ? body.path.trim() : '';
        if (!chosen) throw new UsageError('Chọn hoặc gõ thư mục cài UltraViewer.');
        const exe = await resolveUltraViewerExe(chosen);
        if (!exe) {
          throw new UsageError(`Không thấy UltraViewer_Desktop.exe trong ${chosen}. Chọn thư mục có tệp đó (thường là thư mục UltraViewer trong Program Files).`);
        }
        await setRemoteSetting(file, 'ultraviewerPath', exe);
        const restarted = await restartIfRunning(remote, file);
        return { exe, restarted };
      },
      viewerClear: async () => {
        const { remote, file } = await remoteOf(ctx);
        const next = await setRemoteSetting(file, 'ultraviewerPath', undefined);
        const restarted = await restartIfRunning(remote, file);
        return { ...(await viewerState(next.remote!)), restarted };
      },
      viewerOpen: async () => {
        const { remote } = await remoteOf(ctx);
        const opened = await buildAccess(remote, { ...remoteIo, runner, platform }).open();
        const last = await new StateStore(remote.stateFile).rememberRemote(opened.provider, opened.id);
        return { provider: last.provider, id: last.id, at: new Date(last.at).toISOString() };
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

  const music = kit.card('Tải nhạc YouTube');
  const musicReady = await kit.call('musicReady');
  music.head.append(kit.badge(musicReady ? 'Đã cài bộ tải' : 'Chưa cài bộ tải', musicReady ? 'good' : ''));
  if (!musicReady) {
    music.body.append(kit.button('Cài bộ tải nhạc YouTube trên PC', async function () {
      if (!confirm('Tải yt-dlp và Deno từ GitHub chính thức (khoảng 68 MB) vào thư mục riêng của Z Desk?')) return;
      await kit.call('musicSetup');
      kit.toast('Đã cài bộ tải nhạc.', 'good');
      await kit.refresh();
    }, 'primary'));
  }
  music.body.append(kit.message(s.devices.length
    ? 'Trên điện thoại, chia sẻ video YouTube tới PetServe Z để tải nhạc.'
    : 'Ghép cặp điện thoại để gửi yêu cầu tải nhạc tới PC.'));
  el.append(music.el);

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
  if (s.devices.length) {
    const panel = kit.card('Chuyển tệp sang điện thoại');
    const select = kit.h('select', {class:'field','aria-label':'Điện thoại nhận'}, s.devices.map(d=>kit.h('option',{value:d.id},d.name)));
    const picker = kit.h('input',{type:'file', multiple:'multiple','aria-label':'Chọn tệp gửi'});
    const info = kit.h('p',{},'Chọn tệp hoặc kéo tệp vào đây. Mở Chuyển tệp trên điện thoại để nhận.');
    let busy = false;
    async function send(files) {
      if (busy) return;
      busy = true; picker.disabled = true; select.disabled = true;
      try {
        for (const f of files) {
          info.textContent = 'Đang chuẩn bị ' + f.name;
          const query = new URLSearchParams({device:select.value,name:f.name});
          const res = await fetch('/api/remote/offer?'+query,{method:'POST',headers:{'x-zdesk':'1'},body:f});
          const result = await res.json();
          if (!result.ok) throw new Error(result.error);
          info.textContent = 'Chờ điện thoại nhận ' + f.name;
        }
      } catch (e) {info.textContent = 'Gửi tệp thất bại: ' + e.message;}
      finally {busy=false; picker.disabled=false; select.disabled=false; picker.value='';}
    }
    picker.onchange=()=>send(Array.from(picker.files));
    panel.el.ondragover=e=>e.preventDefault();
    panel.el.ondrop=e=>{e.preventDefault();send(Array.from(e.dataTransfer.files));};
    const inbox = kit.h('p',{},'Thư mục nhận: ' + await kit.call('inboxFolder'));
    panel.body.append(select,picker,info,inbox);
    if (s.devices.length) panel.body.append(kit.button('Chọn thư mục nhận trên PC…',async function(){
      inbox.textContent='Thư mục nhận: '+await kit.call('chooseInbox');
    }));
    el.append(panel.el);
  }

  const viewer = kit.card('UltraViewer');
  const v = await kit.call('viewerInfo');
  viewer.head.append(kit.badge(v.found ? (v.configured ? 'Bạn đã chọn' : 'Tự tìm thấy') : 'Chưa thấy', v.found ? 'good' : 'warn'));
  const vbox = kit.h('div');
  const field = kit.h('input', { type: 'text', class: 'field mono', spellcheck: 'false', placeholder: 'Ví dụ D:\\Apps\\UltraViewer', value: (function (p) { return /\.exe$/i.test(p) ? p.replace(/[\\/][^\\/]*$/, '') : p; })(v.configured || v.found || '') });
  async function save(p) {
    const r = await kit.call('viewerSet', { path: p });
    kit.toast('Đã lưu: ' + r.exe + (r.restarted ? '. Đã bật lại việc nhận lệnh.' : ''), 'good');
    await kit.refresh();
  }
  viewer.body.append(
    v.found ? kit.h('dl', { class: 'facts' }, kit.h('dt', null, 'Tệp chạy'), kit.h('dd', { class: 'mono' }, v.found))
      : kit.message(v.configured ? 'Thư mục đã chọn không có UltraViewer_Desktop.exe. Chọn lại thư mục cài.' : 'Không thấy UltraViewer ở chỗ cài thường gặp. Chọn thư mục bạn đã cài UltraViewer.', 'warn'),
    kit.h('label', { class: 'field-label' }, 'Thư mục cài UltraViewer'),
    field,
    kit.h('div', { class: 'actions' },
      v.canBrowse ? kit.button('Chọn thư mục…', async function () {
        const r = await kit.call('viewerBrowse', { start: field.value });
        if (!r.folder) return;
        field.value = r.folder;
        await save(r.folder);
      }, 'primary') : null,
      kit.button('Lưu đường dẫn', function () { return save(field.value); }),
      v.configured ? kit.button('Tự tìm lại', async function () {
        await kit.call('viewerClear');
        kit.toast('Z Desk sẽ tự tìm UltraViewer ở chỗ cài thường gặp.');
        await kit.refresh();
      }, 'ghost') : null),
    v.last ? kit.h('dl', { class: 'facts' },
      kit.h('dt', null, 'ID lần trước'), kit.h('dd', { class: 'mono' }, v.last.id),
      kit.h('dt', null, 'Đọc lúc'), kit.h('dd', null, kit.when(v.last.at))) : null,
    kit.message('Z Desk chỉ đọc ID, không đọc mật khẩu. Trong UltraViewer, tắt mật khẩu ngẫu nhiên và đặt mật khẩu riêng.'), vbox,
    kit.h('div', { class: 'actions' },
      v.canBrowse ? kit.button('Mở UltraViewer và đọc ID', async function () {
        const r = await kit.call('viewerOpen');
        kit.toast('ID ' + r.id + '. Z Desk đã nhớ ID này.', 'good');
        await kit.refresh();
      }, 'primary') : null,
      kit.button('Kiểm tra', async function () {
        const r = await kit.call('viewer');
        vbox.replaceChildren(kit.message(r.lines.join('\n'), r.ok ? 'good' : 'warn'));
      })));
  el.append(viewer.el);
});
`,
};
