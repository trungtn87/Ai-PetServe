import { callJobs, ControlUnavailable } from '../remote/control.js';
import { talkScript } from './talk.ui.js';
import { UsageError, type Feature } from './types.js';

const OFF = 'Bật nhận lệnh ở trang Điều khiển từ xa để trò chuyện với Z.';

/** Trò chuyện: hỏi AI trên PC và nói tiếp chuyện với điện thoại. Tiến trình nền giữ nội dung trong RAM. */
export const talkFeature: Feature = {
  id: 'talk',
  title: 'Trò chuyện với Z',
  commands: [],
  ui: {
    label: 'Trò chuyện',
    script: talkScript,
    actions: ({ config }) => ({
      run: async (body) => {
        const op = String(body.op);
        if (!op.startsWith('talk.')) throw new UsageError('Thao tác không hỗ trợ.');
        const current = await config();
        if (!current.remote) return { offline: OFF };
        try {
          return await callJobs(current.remote.stateFile, 'assistants', body);
        } catch (error) {
          if (!(error instanceof ControlUnavailable)) throw error;
          const reason = error.message === 'Chưa bật nhận lệnh.' ? OFF : error.message;
          if (op === 'talk.view') return { offline: reason };
          throw new UsageError(reason);
        }
      },
    }),
  },
};
