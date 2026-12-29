import path from 'node:path';
import { OfficeError } from '../office/model.js';
import { officeFile, OfficeStore } from '../office/store.js';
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
    actions({ configPath }) {
      const store = () => new OfficeStore(officeFile(configPath), undefined,
        path.join(path.dirname(configPath), 'zdesk.office-names.json'));
      return {
        view: body => local(() => store().view(body.projectId)),
        save: body => local(() => store().save(body)),
      };
    },
  },
};
