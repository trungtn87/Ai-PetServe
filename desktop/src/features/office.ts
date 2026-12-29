import { callJobs, ControlUnavailable } from '../remote/control.js';
import { OfficeError } from '../office/model.js';
import { officeFor } from '../office/store.js';
import { officeScript } from './office.ui.js';
import { UsageError, type Feature } from './types.js';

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
    actions({ configPath, config }) {
      const store = () => officeFor(configPath);
      return {
        view: body => local(() => store().view(body.projectId)),
        save: body => local(() => store().save(body)),
        ai: async ({ action, projectId, taskId, id, baseId, feedback, noteIds, signature }) => {
          if (typeof action !== 'string' || !['list','detail','preview','start','stop','approve'].includes(action))
            throw new UsageError('Thao tác soạn không hợp lệ.');
          const remote = (await config()).remote;
          if (!remote) throw new UsageError('Bật nhận lệnh trong Điều khiển từ xa để dùng AI.');
          return callJobs(remote.stateFile,'assistants',{
            op: 'ai.' + action, projectId, taskId, id, baseId, feedback, noteIds, signature,
          });
        },
        group: async ({ action, projectId, id, chat, enabled, revision, autoId }) => {
          if (typeof action !== 'string' || !['status','begin','confirm','unlink','auto'].includes(action))
            throw new UsageError('Thao tác nhóm không hợp lệ.');
          const remote = (await config()).remote;
          if (!remote) return { offline: true };
          try {
            return await callJobs(remote.stateFile, 'assistants', { op: 'group.' + action, projectId, id, chat, enabled, revision, autoId });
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
