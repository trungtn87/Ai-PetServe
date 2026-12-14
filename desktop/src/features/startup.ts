import { access } from 'node:fs/promises';
import { autostartStatus, disableAutostart, enableAutostart } from '../autostart.js';
import { launcherOf } from './launcher.js';
import { startupUi } from './startup.ui.js';
import { EXIT_OK, expectArgs, UsageError, type Feature } from './types.js';


/** Chức năng tự chạy "zdesk serve" khi đăng nhập Windows. */
export const startupFeature: Feature = {
  id: 'startup',
  title: 'Tự chạy khi mở máy (Windows)',
  ui: startupUi,
  commands: [
    {
      name: 'autostart',
      usage: 'autostart on|off|status',
      summary: 'Bật, tắt hoặc xem việc tự chạy zdesk serve khi đăng nhập',
      run: async (ctx) => {
        const [mode] = expectArgs(ctx, 1, 'autostart on|off|status');
        const io = { platform: ctx.io.platform, env: ctx.io.env };
        switch (mode) {
          case 'on': {
            const config = await ctx.config();
            if (!config.remote) {
              throw new UsageError(`Cấu hình ${config.file} chưa có mục "remote", nên zdesk serve chưa chạy được.`);
            }
            await access(config.file);
            const file = await enableAutostart(launcherOf(ctx.io), config.file, io);
            ctx.io.out(`Đã bật. Lần đăng nhập Windows tới, Z Desk tự chạy "zdesk serve" và ghi nhật ký vào zdesk.log cạnh tệp cấu hình.`);
            ctx.io.out(`Tệp khởi động: ${file}`);
            return EXIT_OK;
          }
          case 'off':
            ctx.io.out((await disableAutostart(io)) ? 'Đã tắt tự chạy.' : 'Tự chạy vốn đang tắt.');
            return EXIT_OK;
          case 'status': {
            const content = await autostartStatus(io);
            ctx.io.out(content ? 'Tự chạy đang bật.' : 'Tự chạy đang tắt.');
            return EXIT_OK;
          }
          default:
            throw new UsageError('Cách dùng: zdesk autostart on|off|status');
        }
      },
    },
  ],
};
