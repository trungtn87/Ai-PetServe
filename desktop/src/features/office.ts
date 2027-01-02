import { spawn } from 'node:child_process';
import path from 'node:path';
import { runProcess } from '../remote/runner.js';
import { pickFolder } from '../remote/ultraviewerPath.js';
import { callJobs, ControlUnavailable } from '../remote/control.js';
import { OfficeError } from '../office/model.js';
import { officeFor } from '../office/store.js';
import { officeScript } from './office.ui.js';
import { UsageError, type Feature } from './types.js';

const OFF = 'Bật nhận lệnh ở trang Điều khiển từ xa để giao việc cho trợ lý.';

async function local<T>(run: () => Promise<T>) {
  try { return await run(); }
  catch (error) {
    // Không gửi dữ liệu sổ, đường dẫn hay lỗi phân tích JSON vào log UI.
    throw new UsageError(error instanceof OfficeError ? error.message :
      'Không thể đọc hoặc lưu văn phòng. Kiểm tra tài khoản, quyền ghi và tệp dữ liệu trên máy.');
  }
}

export const officeFeature: Feature = {
  id: 'office', title: 'Văn phòng AI', commands: [],
  ui: {
    label: 'Văn phòng AI',
    script: officeScript,
    actions({ configPath, config, io }) {
      const windows = () => {
        if ((io.platform ?? process.platform) !== 'win32') throw new UsageError('Việc này chỉ làm được trên Windows.');
      };
      const team = async (body: Record<string, unknown>) => {
        const op = String(body.op);
        if (!op.startsWith('team.')) throw new UsageError('Thao tác không hỗ trợ.');
        const remote = (await config()).remote;
        if (!remote) return { offline: OFF };
        try {
          return await callJobs(remote.stateFile, 'assistants', body);
        } catch (error) {
          if (!(error instanceof ControlUnavailable)) throw error;
          const reason = error.message === 'Chưa bật nhận lệnh.' ? OFF : error.message;
          if (op === 'team.view' || op === 'team.open') return { offline: reason };
          throw new UsageError(reason);
        }
      };
      const store = () => officeFor(configPath);
      return {
        view: body => local(() => store().view(body.projectId)),
        save: body => local(() => store().save(body)),
        team,
        pick: async ({ start }) => {
          windows();
          return { folder: (await pickFolder(io.runner ?? runProcess, 'Chọn thư mục dự án', typeof start === 'string' && start ? start : undefined, true)) ?? null };
        },
        /** Chỉ mở thư mục và tô sáng tệp, không chạy tệp do trợ lý tạo. */
        reveal: async ({ id, path: rel }) => {
          windows();
          const found = (await team({ op: 'team.where', id, path: rel })) as { path: string };
          const args = rel === undefined ? [`"${found.path}"`] : [`/select,"${found.path}"`];
          const child = spawn(path.join(process.env.SystemRoot ?? 'C:\\Windows', 'explorer.exe'), args, { detached: true, stdio: 'ignore', windowsVerbatimArguments: true });
          child.on('error', () => {});
          child.unref();
          return {};
        },
        group: async ({ action, projectId, id, chat }) => {
          if (typeof action !== 'string' || !['status','begin','confirm','unlink'].includes(action))
            throw new UsageError('Thao tác nhóm không hợp lệ.');
          const remote = (await config()).remote;
          if (!remote) return { offline: true };
          try {
            return await callJobs(remote.stateFile, 'assistants', { op: 'group.' + action, projectId, id, chat });
          } catch (error) {
            if (error instanceof ControlUnavailable && action === 'status')
              return { offline: true, reason: error.message };
            throw error;
          }
        },
      };
    },
  },
};
