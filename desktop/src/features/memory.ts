import { callJobs, ControlUnavailable } from '../remote/control.js';
import { memoryScript } from './memory.ui.js';
import { UsageError, type Feature } from './types.js';

/** Điều Z nhớ: cửa sổ chỉ xem và gửi yêu cầu, tiến trình nhận lệnh nền giữ và ghép kho. */
export const memoryFeature: Feature = {
  id: 'memory',
  title: 'Điều Z nhớ',
  commands: [],
  ui: {
    label: 'Điều Z nhớ',
    script: memoryScript,
    actions: ({ config }) => ({
      run: async (body) => {
        const current = await config();
        if (!current.remote) return { offline: 'Bật nhận lệnh ở trang Điều khiển từ xa để dùng Điều Z nhớ.' };
        try {
          return await callJobs(current.remote.stateFile, 'memory', body);
        } catch (error) {
          if (!(error instanceof ControlUnavailable)) throw error;
          const reason = error.message === 'Chưa bật nhận lệnh.' ? 'Bật nhận lệnh ở trang Điều khiển từ xa để dùng Điều Z nhớ.' : error.message;
          if (body.op === 'list') return { offline: reason };
          throw new UsageError(reason);
        }
      },
    }),
  },
};
