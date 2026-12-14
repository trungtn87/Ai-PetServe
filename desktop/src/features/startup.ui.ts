import { access } from 'node:fs/promises';
import { autostartStatus, disableAutostart, enableAutostart } from '../autostart.js';
import { launcherOf } from './launcher.js';
import { UsageError, type FeatureUi } from './types.js';

export const startupUi: FeatureUi = {
  label: 'Tự chạy',
  actions: (ctx) => {
    const io = () => ({ platform: ctx.io.platform, env: ctx.io.env });
    const supported = () => (ctx.io.platform ?? process.platform) === 'win32';
    return {
      status: async () => ({ supported: supported(), enabled: supported() ? Boolean(await autostartStatus(io())) : false }),
      on: async () => {
        const config = await ctx.config();
        if (!config.remote) throw new UsageError('Tệp cấu hình chưa có mục "remote", nên chưa có gì để tự chạy.');
        await access(config.file);
        await enableAutostart(launcherOf(ctx.io), config.file, io());
        return { enabled: true };
      },
      off: async () => ({ removed: await disableAutostart(io()) }),
    };
  },
  script: String.raw`
ZDesk.panel('startup', async function (el, kit) {
  const s = await kit.call('status');
  const c = kit.card('Tự nhận lệnh mỗi lần mở máy');
  c.head.append(s.supported ? kit.badge(s.enabled ? 'Đang bật' : 'Đang tắt', s.enabled ? 'good' : '') : kit.badge('Chỉ có trên Windows', 'warn'));
  c.body.append(kit.message('Khi bật, mỗi lần đăng nhập Windows Z Desk tự chạy nền và nhận lệnh từ điện thoại, không hiện cửa sổ. Nhật ký ghi vào zdesk.log cạnh tệp cấu hình.'));
  c.body.append(kit.message('Việc này chỉ bắt đầu sau khi đăng nhập Windows. Bật máy từ xa xong mà máy còn ở màn hình đăng nhập thì điện thoại chưa ra lệnh được.', 'warn'));
  if (s.supported) {
    const actions = kit.h('div', { class: 'actions' });
    if (s.enabled) actions.append(kit.button('Tắt tự chạy', async function () { await kit.call('off'); kit.toast('Đã tắt tự chạy.'); await kit.refresh(); }));
    else actions.append(kit.button('Bật tự chạy', async function () { await kit.call('on'); kit.toast('Đã bật tự chạy.', 'good'); await kit.refresh(); }, 'primary'));
    c.body.append(actions);
  }
  el.append(c.el);
});
`,
};
