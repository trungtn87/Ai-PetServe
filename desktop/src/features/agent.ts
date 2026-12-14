import { callJobs, ControlUnavailable } from '../remote/control.js';
import type { JobView } from '../agent/service.js';
import { agentUi } from './agent.ui.js';
import { EXIT_FAILED, EXIT_OK, expectArgs, UsageError, type Feature } from './types.js';

/** Chức năng D2: giao việc cho AI chạy trên máy tính, có duyệt bước ghi và lệnh nguồn. */
export const agentFeature: Feature = {
  id: 'agent',
  title: 'Giao việc cho AI (chạy cùng phần nhận lệnh)',
  ui: agentUi,
  commands: [
    {
      name: 'jobs',
      usage: 'jobs',
      summary: 'Xem các việc AI gần đây',
      run: async (ctx) => {
        expectArgs(ctx, 0, 'jobs');
        const config = await ctx.config();
        if (!config.remote) throw new UsageError('Giao việc chạy cùng phần nhận lệnh: thêm "remote": {} vào cấu hình rồi chạy zdesk serve.');
        let data: { jobs: JobView[]; claudeUsed: number };
        try {
          data = (await callJobs(config.remote.stateFile, 'list')) as typeof data;
        } catch (error) {
          if (error instanceof ControlUnavailable) {
            ctx.io.err(`${error.message} Chạy zdesk serve trước.`);
            return EXIT_FAILED;
          }
          throw error;
        }
        if (ctx.json) ctx.io.out(JSON.stringify(data, null, 2));
        else {
          if (data.jobs.length === 0) ctx.io.out('(chưa có việc nào)');
          for (const j of data.jobs) ctx.io.out(`${new Date(j.createdAt).toLocaleString('vi-VN')}\t${j.state}\t${j.text.replace(/\s+/g, ' ').slice(0, 80)}`);
          ctx.io.out(`Đã dùng ${data.claudeUsed} lượt Claude hôm nay.`);
        }
        return EXIT_OK;
      },
    },
  ],
};
