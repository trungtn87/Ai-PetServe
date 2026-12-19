import { loadConfig, type ZDeskConfig } from '../config.js';
import { listDevices, pair, remoteCheck, serve, unpair } from '../remote/commands.js';
import { remoteUi } from './remote.ui.js';
import { attachTray, wantsTray } from './tray.js';
import { EXIT_FAILED, EXIT_OK, expectArgs, UsageError, type CommandContext, type Feature } from './types.js';

async function requireRemote(ctx: CommandContext): Promise<NonNullable<ZDeskConfig['remote']>> {
  const config = await ctx.config();
  if (!config.remote) {
    throw new UsageError(`Cấu hình ${config.file} chưa có mục "remote". Thêm "remote": {} để bật điều khiển từ xa.`);
  }
  return config.remote;
}

/** Chức năng R1: nhận lệnh có chữ ký từ điện thoại qua Tailscale. */
export const remoteFeature: Feature = {
  id: 'remote',
  title: 'Điều khiển từ xa (cần mục "remote" trong cấu hình và Tailscale)',
  ui: remoteUi,
  commands: [
    {
      name: 'serve',
      usage: 'serve',
      summary: 'Nghe lệnh từ điện thoại đã ghép cặp',
      run: async (ctx) => {
        expectArgs(ctx, 0, 'serve');
        const remote = await requireRemote(ctx);
        await serve(remote, ctx.io, {
          extras: { config: () => loadConfig(ctx.configPath) },
          attach: async (running, stop) => (wantsTray(ctx) ? attachTray(ctx, remote, running, stop, ctx.io.tray) : undefined),
        });
        return EXIT_OK;
      },
    },
    {
      name: 'pair',
      usage: 'pair',
      summary: 'Hiện mã QR để ghép cặp điện thoại',
      run: async (ctx) => {
        expectArgs(ctx, 0, 'pair');
        await pair(await requireRemote(ctx), ctx.io);
        return EXIT_OK;
      },
    },
    {
      name: 'devices',
      usage: 'devices',
      summary: 'Liệt kê điện thoại đã ghép cặp',
      run: async (ctx) => {
        expectArgs(ctx, 0, 'devices');
        await listDevices(await requireRemote(ctx), ctx.io);
        return EXIT_OK;
      },
    },
    {
      name: 'unpair',
      usage: 'unpair <id>',
      summary: 'Gỡ một điện thoại',
      run: async (ctx) => {
        const [id] = expectArgs(ctx, 1, 'unpair <id>');
        return (await unpair(await requireRemote(ctx), id!, ctx.io)) ? EXIT_OK : EXIT_FAILED;
      },
    },
    {
      name: 'remote-check',
      usage: 'remote-check',
      summary: 'Thử đọc ID UltraViewer',
      run: async (ctx) => {
        expectArgs(ctx, 0, 'remote-check');
        return (await remoteCheck(await requireRemote(ctx), ctx.io)) ? EXIT_OK : EXIT_FAILED;
      },
    },
  ],
};
