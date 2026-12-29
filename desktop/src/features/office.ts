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
