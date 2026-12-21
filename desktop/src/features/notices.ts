import { sendNotice } from '../notices/local.js';
import { NoticeError } from '../notices/store.js';
import { EXIT_FAILED, EXIT_OK, UsageError, type Feature } from './types.js';

const USAGE = 'notify --nguon <tên> --tieu-de "<≤60 ký tự>" [--noi-dung "<≤300 ký tự>"] [--gap]';

/** Chức năng Thông báo từ máy tính: chương trình trên máy này đẩy tin sang điện thoại. */
export const noticesFeature: Feature = {
  id: 'notices',
  title: 'Thông báo sang điện thoại (cần zdesk serve đang chạy)',
  commands: [
    {
      name: 'notify',
      usage: USAGE,
      summary: 'Gửi một thông báo sang điện thoại (điện thoại nhận trong tối đa 15 phút)',
      run: async (ctx) => {
        const opts = parseNotifyArgs(ctx.args);
        const config = await ctx.config();
        if (!config.remote) {
          throw new UsageError(`Cấu hình ${config.file} chưa có mục "remote". Thêm "remote": {} để bật thông báo.`);
        }
        try {
          const status = await sendNotice(config.remote, opts);
          ctx.io.out(
            status === 'gioi-han'
              ? 'Đã bỏ qua: nguồn này gửi quá 6 tin trong một giờ.'
              : status === 'gop'
                ? 'Đã gộp vào tin trùng gần đây.'
                : 'Đã xếp tin chờ điện thoại lấy.',
          );
          return EXIT_OK;
        } catch (error) {
          if (error instanceof NoticeError) {
            ctx.io.err(error.message);
            return EXIT_FAILED;
          }
          throw error;
        }
      },
    },
  ],
};

export function parseNotifyArgs(args: string[]): { nguon: string; muc: 'thuong' | 'gap'; tieuDe: string; noiDung: string } {
  let nguon: string | undefined;
  let tieuDe: string | undefined;
  let noiDung = '';
  let gap = false;
  for (let i = 0; i < args.length; i++) {
    const arg = args[i]!;
    if (arg === '--gap') gap = true;
    else if (arg === '--nguon' || arg === '--tieu-de' || arg === '--noi-dung') {
      const value = args[++i];
      if (value === undefined) throw new UsageError(`${arg} cần một giá trị.`);
      if (arg === '--nguon') nguon = value;
      else if (arg === '--tieu-de') tieuDe = value;
      else noiDung = value;
    } else throw new UsageError(`Cách dùng: zdesk ${USAGE}`);
  }
  if (!nguon || !tieuDe) throw new UsageError(`Cách dùng: zdesk ${USAGE}`);
  return { nguon, muc: gap ? 'gap' : 'thuong', tieuDe, noiDung };
}
