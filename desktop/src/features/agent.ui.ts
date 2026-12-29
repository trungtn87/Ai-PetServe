import { assistantScript } from './assistants.ui.js';
import { setAgentSettings, setMemorySetting, setServerPrivate, type ZDeskConfig } from '../config.js';
import { DriveFolderError, loadDeskRules, MAX_RULE_CHARS, resolveDriveFolder } from '../agent/driveMemory.js';
import { runProcess } from '../remote/runner.js';
import { pickFolder } from '../remote/ultraviewerPath.js';
import { PAUSED } from '../agent/service.js';
import { SecretStore, type SecretName } from '../agent/secrets.js';
import { callJobs, ControlUnavailable, JobControlError } from '../remote/control.js';
import { UsageError, type FeatureUi, type UiContext } from './types.js';

const NOT_LISTENING = 'Việc chạy trong phần nhận lệnh nền. Bật nhận lệnh ở trang Điều khiển từ xa trước.';

function secretName(value: unknown): SecretName {
  if (value === 'gemini' || value === 'claude') return value;
  throw new UsageError('Chỉ có khóa Gemini hoặc Claude.');
}

async function jobsOf(config: ZDeskConfig, name: string, body: Record<string, unknown> = {}): Promise<unknown> {
  if (!config.remote) throw new UsageError('Tệp cấu hình chưa có mục "remote". Giao việc chạy cùng phần nhận lệnh, nên cần bật điều khiển từ xa trước.');
  try {
    return await callJobs(config.remote.stateFile, name, body);
  } catch (error) {
    if (error instanceof ControlUnavailable) throw new UsageError(error.message === 'Chưa bật nhận lệnh.' ? NOT_LISTENING : error.message);
    throw error;
  }
}

export const agentUi: FeatureUi = {
  label: 'Việc',
  actions: (ctx: UiContext) => {
    let store: SecretStore | undefined;
    function secretsFor(config: ZDeskConfig): SecretStore {
      const file = config.agent.secretsFile;
      if (store?.file !== file) store = new SecretStore(file);
      return store;
    }
    const platform = ctx.io.platform ?? process.platform;
    const runner = ctx.io.runner ?? runProcess;
    async function memoryState(config: ZDeskConfig) {
      const folder = config.memory?.driveFolder ?? null;
      const base = { folder, canBrowse: platform === 'win32', maxChars: MAX_RULE_CHARS };
      if (!folder) return { ...base, rules: null, problem: null };
      try {
        const rules = await loadDeskRules(await resolveDriveFolder(folder));
        return { ...base, rules: { chars: rules.text.length, truncated: rules.truncated, files: rules.files, updatedAt: rules.updatedAt, preview: rules.text }, problem: null };
      } catch (error) {
        return { ...base, rules: null, problem: (error as Error).message };
      }
    }
    return {
      info: async () => {
        const config = await ctx.config();
        const secrets = secretsFor(config);
        let listening = false;
        let claudeUsed: number | null = null;
        let listenNote: string | null = null;
        if (config.remote) {
          try {
            claudeUsed = ((await callJobs(config.remote.stateFile, 'list')) as { claudeUsed: number }).claudeUsed;
            listening = true;
          } catch (error) {
            if (!(error instanceof ControlUnavailable || error instanceof JobControlError)) throw error;
            listenNote = error.message === 'Chưa bật nhận lệnh.' ? NOT_LISTENING : error.message;
          }
        } else {
          listenNote = 'Tệp cấu hình chưa có mục "remote". Giao việc chạy cùng phần nhận lệnh, nên cần bật điều khiển từ xa trước.';
        }
        const a = config.agent;
        return {
          listening,
          listenNote,
          keys: await secrets.status(),
          protection: secrets.protection,
          models: { primaryModel: a.primaryModel, fallbackModel: a.fallbackModel, claudeModel: a.claudeModel },
          claudeDailyLimit: a.claudeDailyLimit,
          claudeUsed,
          limits: { maxSteps: a.maxSteps, maxMinutes: a.maxMinutes, approvalMinutes: a.approvalMinutes },
          servers: [...config.servers.values()].map((s) => ({ name: s.name, private: s.private, writeTools: s.allowWriteTools })),
        };
      },
      setKey: async (body) => {
        const value = typeof body.value === 'string' ? body.value : '';
        await secretsFor(await ctx.config()).set(secretName(body.name), value);
        return { saved: true };
      },
      removeKey: async (body) => {
        await secretsFor(await ctx.config()).remove(secretName(body.name));
        return { removed: true };
      },
      models: async () => { throw new UsageError(PAUSED); },
      saveModels: async (body) => {
        const pick = (key: string) => (typeof body[key] === 'string' && body[key] ? (body[key] as string) : undefined);
        const limit = typeof body.claudeDailyLimit === 'number' ? body.claudeDailyLimit : undefined;
        await setAgentSettings((await ctx.config()).file, {
          primaryModel: pick('primaryModel'),
          fallbackModel: pick('fallbackModel'),
          claudeModel: pick('claudeModel'),
          claudeDailyLimit: limit,
        });
        return { saved: true };
      },
      setPrivate: async (body) => {
        if (typeof body.server !== 'string' || typeof body.private !== 'boolean') throw new UsageError('Thiếu tên server.');
        await setServerPrivate((await ctx.config()).file, body.server, body.private);
        return { saved: true };
      },
      assistants: async body => jobsOf(await ctx.config(), 'assistants', body),
      list: async () => jobsOf(await ctx.config(), 'list'),
      get: async (body) => jobsOf(await ctx.config(), 'get', { jobId: body.jobId }),
      submit: async () => { throw new UsageError(PAUSED); },
      decide: async () => { throw new UsageError(PAUSED); },
      cancel: async (body) => jobsOf(await ctx.config(), 'cancel', { jobId: body.jobId }),
      remove: async (body) => jobsOf(await ctx.config(), 'remove', { jobId: body.jobId }),
      memoryInfo: async () => memoryState(await ctx.config()),
      memoryBrowse: async (body) => {
        if (platform !== 'win32') throw new UsageError('Hộp chọn thư mục chỉ có trên Windows. Gõ đường dẫn vào ô bên dưới.');
        const start = typeof body.start === 'string' && body.start ? body.start : undefined;
        return { folder: (await pickFolder(runner, 'Chọn thư mục "PetServe Z" trong Google Drive', start)) ?? null };
      },
      memorySet: async (body) => {
        const chosen = typeof body.path === 'string' ? body.path.trim() : '';
        if (!chosen) throw new UsageError('Chọn hoặc gõ thư mục "PetServe Z" trong Google Drive trên máy này.');
        let folder: string;
        try {
          folder = await resolveDriveFolder(chosen);
        } catch (error) {
          if (error instanceof DriveFolderError) throw new UsageError(error.message);
          throw error;
        }
        const next = await setMemorySetting((await ctx.config()).file, 'driveFolder', folder);
        return memoryState(next);
      },
      memoryClear: async () => memoryState(await setMemorySetting((await ctx.config()).file, 'driveFolder', undefined)),
    };
  },
  script: assistantScript + String.raw`
ZDesk.panel('agent', async function (el, kit, route={}) {
  const s = await kit.call('info');
  const STATE = { queued: ['Đang chờ', ''], running: ['Đang làm', 'good'], waiting: ['Chờ bạn duyệt', 'warn'], done: ['Xong', 'good'], failed: ['Không xong', 'bad'], cancelled: ['Đã dừng', ''], interrupted: ['Bị dừng', 'warn'] };

  // Only legacy tool jobs are paused. Confirmed assistant reports still run.
  const history = { ...STATE, queued: ['Đang chờ · tạm dừng', 'warn'], running: ['Đang làm dở · tạm dừng', 'warn'], waiting: ['Chờ duyệt · tạm dừng', 'warn'] };
  const work = kit.card('Lịch sử việc AI có công cụ');
  work.head.append(kit.badge('Tạm tắt', 'warn'));
  work.body.append(kit.message('Z Desk giữ việc cũ, không tự chạy lại. Bạn vẫn có thể điều khiển máy, chuyển tệp và chủ động giao báo cáo trong Trợ lý.'));
  if (!s.listening) work.body.append(kit.message(s.listenNote, 'warn'));
  el.append(work.el);

  const jobsCard = kit.card('Việc gần đây');
  const jobsBox = kit.h('div');
  jobsCard.body.append(jobsBox);
  el.append(jobsCard.el);

  function jobItem(j) {
    const st = history[j.state] || [j.state, ''];
    const li = kit.h('li', { class: 'job-item' });
    li.append(kit.h('div', { class: 'job-heading' },
      kit.h('div', null, kit.h('strong', null, j.text.length > 120 ? j.text.slice(0, 120) + '…' : j.text),
        kit.h('div', { class: 'sub' }, (j.source === 'phone' ? 'Từ ' + (j.deviceName || 'điện thoại') : 'Từ cửa sổ này') + ' · ' + kit.when(new Date(j.createdAt).toISOString()) + (j.model ? ' · ' + j.model : '') + (j.private ? ' · riêng tư' : ''))),
      kit.badge(st[0], st[1])));
    if (j.approval) {
      li.append(kit.message('Bước chờ duyệt đã tạm dừng. ' + j.approval.title + '\n' + j.approval.detail, 'warn'));
    }
    j.ownerNotes.forEach(function (n) { li.append(kit.message(n, 'good')); });
    if (j.result) li.append(kit.message(j.result, 'good'));
    if (j.error && j.state !== 'done') li.append(kit.message(j.error, j.state === 'failed' ? 'bad' : 'warn'));
    const steps = kit.h('details', null, kit.h('summary', { class: 'sub' }, 'Các bước (' + j.steps.length + ')'),
      kit.h('ol', { class: 'sub' }, j.steps.map(function (st2) { return kit.h('li', null, st2.text); })));
    li.append(steps);
    if (['queued', 'running', 'waiting'].indexOf(j.state) >= 0) {
      li.append(kit.h('div', { class: 'actions' }, kit.button('Dừng việc', async function () { await kit.call('cancel', { jobId: j.id }); await drawJobs(); }, 'ghost')));
    } else {
      li.append(kit.h('div', { class: 'actions' }, kit.button('Xóa việc', async function () {
        if (!confirm('Xóa việc này khỏi Z Desk và khỏi nhật ký trên Drive?')) return;
        const r = await kit.call('remove', { jobId: j.id });
        if (r.driveError) kit.toast(r.driveError, 'warn');
        else kit.toast(r.driveLines ? 'Đã xóa việc, cả dòng nhật ký trên Drive.' : 'Đã xóa việc.', 'good');
        lastShape = '';
        await drawJobs();
      }, 'ghost')));
    }
    return li;
  }

  let lastShape = '';
  async function drawJobs() {
    if (!s.listening) { jobsBox.replaceChildren(kit.message('Bật nhận lệnh để xem lịch sử.')); return; }
    let r;
    try { r = await kit.call('list'); } catch (e) { jobsBox.replaceChildren(kit.message(e.message, 'warn')); return; }
    const shape = JSON.stringify(r.jobs.map(function (j) { return [j.id, j.updatedAt]; }));
    if (shape === lastShape) return;
    lastShape = shape;
    usage.textContent = 'Đã dùng ' + r.claudeUsed + '/' + s.claudeDailyLimit + ' lượt Claude hôm nay.';
    if (r.jobs.length === 0) { jobsBox.replaceChildren(kit.message('Chưa có việc nào.')); return; }
    jobsBox.replaceChildren(kit.h('ul', { class: 'list' }, r.jobs.map(jobItem)));
  }

  // ---- Khóa và model ----
  const keys = kit.card('Khóa AI');
  keys.head.append(kit.badge(s.protection === 'dpapi' ? 'Mã hóa bằng tài khoản Windows' : 'Chưa mã hóa', s.protection === 'dpapi' ? 'good' : 'warn'));
  if (s.protection !== 'dpapi') keys.body.append(kit.message('Máy này không phải Windows nên khóa chỉ được chặn người khác đọc tệp, không được mã hóa.', 'warn'));
  ['gemini', 'claude'].forEach(function (name) {
    const label = name === 'gemini' ? 'Gemini' : 'Claude';
    const input = kit.h('input', { type: 'password', class: 'field mono', autocomplete: 'off', spellcheck: 'false', placeholder: s.keys[name] ? 'Đã lưu. Dán khóa mới để thay.' : 'Dán khóa ' + label });
    keys.body.append(kit.h('label', { class: 'field-label' }, 'Khóa ' + label + (s.keys[name] ? ' (đã lưu)' : '')), input,
      kit.h('div', { class: 'actions' },
        kit.button('Lưu khóa ' + label, async function () {
          await kit.call('setKey', { name: name, value: input.value });
          input.value = '';
          kit.toast('Đã lưu khóa ' + label + '.', 'good');
          await kit.refresh();
        }),
        s.keys[name] ? kit.button('Xóa khóa', async function () {
          if (!confirm('Xóa khóa ' + label + ' khỏi máy này?')) return;
          await kit.call('removeKey', { name: name });
          await kit.refresh();
        }, 'ghost') : null));
  });
  keys.body.append(kit.message('Khóa chỉ nằm trên máy này, không gửi về điện thoại, không ghi vào nhật ký.'));
  el.append(keys.el);

  const models = kit.card('Model');
  const usage = kit.h('p', { class: 'sub' }, s.claudeUsed === null ? '' : 'Đã dùng ' + s.claudeUsed + '/' + s.claudeDailyLimit + ' lượt Claude hôm nay.');
  function picker(key, current) {
    const sel = kit.h('select', { class: 'field mono' }, kit.h('option', { value: current }, current));
    return sel;
  }
  const primary = picker('primaryModel', s.models.primaryModel);
  const fallback = picker('fallbackModel', s.models.fallbackModel);
  const claude = picker('claudeModel', s.models.claudeModel);
  const limit = kit.h('input', { type: 'number', class: 'field', min: '0', max: '1000', value: String(s.claudeDailyLimit) });
  models.body.append(
    kit.h('label', { class: 'field-label' }, 'Gemini chính'), primary,
    kit.h('label', { class: 'field-label' }, 'Gemini dự phòng'), fallback,
    kit.h('label', { class: 'field-label' }, 'Claude dự phòng (tạm tắt)'), claude,
    kit.h('label', { class: 'field-label' }, 'Số lượt Claude tối đa mỗi ngày'), limit, usage,
    kit.h('div', { class: 'actions' },
      kit.button('Lưu model', async function () {
        await kit.call('saveModels', { primaryModel: primary.value, fallbackModel: fallback.value, claudeModel: claude.value, claudeDailyLimit: Number(limit.value) });
        kit.toast('Đã lưu cấu hình. AI có công cụ vẫn tạm tắt.', 'good');
      }, 'primary')),
    kit.message('Giữ cấu hình trên máy. Lấy danh sách model trực tuyến đang tạm tắt.'));
  el.append(models.el);

  // ---- Bộ nhớ trên Drive (M1 + M2) ----
  const mem = kit.card('Bộ nhớ trên Google Drive');
  const m = await kit.call('memoryInfo');
  mem.head.append(kit.badge(m.folder ? (m.problem ? 'Lỗi thư mục' : 'Đã chọn') : 'Chưa chọn', m.folder ? (m.problem ? 'warn' : 'good') : ''));
  const memField = kit.h('input', { type: 'text', class: 'field mono', spellcheck: 'false', placeholder: 'Ví dụ G:\\My Drive\\PetServe Z', value: m.folder || '' });
  async function saveMem(p) {
    const r = await kit.call('memorySet', { path: p });
    kit.toast('Đã chọn thư mục ' + r.folder + '. AI có công cụ vẫn tạm tắt.', 'good');
    await kit.refresh();
  }
  mem.body.append(kit.message('Cài Google Drive cho máy tính và đăng nhập cùng tài khoản với app điện thoại. Chọn thư mục "PetServe Z" trong ổ Google Drive. Mỗi việc, Z Desk đọc rules/core.md và rules/desk.md, và ghi một dòng vào chats/<tháng>/desk-<ngày>.jsonl.'));
  if (m.problem) mem.body.append(kit.message(m.problem, 'warn'));
  if (m.rules) {
    const r = m.rules;
    let note;
    if (r.files.length === 0) note = 'Chưa thấy tệp quy tắc trong rules/. Mở app điện thoại và bấm "Đồng bộ từ Drive" để tạo tệp mẫu.';
    else if (r.chars === 0) note = 'Tệp quy tắc đang trống. Viết quy tắc vào rules/core.md hoặc rules/desk.md.';
    else note = 'Bộ quy tắc: ' + r.chars + ' ký tự' + (r.updatedAt ? ', sửa lần cuối ' + kit.when(new Date(r.updatedAt).toISOString()) : '') + '.';
    mem.body.append(kit.message(note, r.truncated ? 'warn' : ''));
    if (r.truncated) mem.body.append(kit.message('Quy tắc dài quá ' + m.maxChars + ' ký tự nên phần cuối bị bỏ. Rút gọn để Z đọc đủ.', 'warn'));
    if (r.preview) mem.body.append(kit.h('details', null, kit.h('summary', { class: 'sub' }, 'Xem quy tắc'), kit.h('pre', { class: 'mono rules-preview' }, r.preview)));
  }
  mem.body.append(
    kit.h('label', { class: 'field-label' }, 'Thư mục PetServe Z'), memField,
    kit.h('div', { class: 'actions' },
      m.canBrowse ? kit.button('Chọn thư mục…', async function () {
        const r = await kit.call('memoryBrowse', { start: memField.value });
        if (!r.folder) return;
        memField.value = r.folder;
        await saveMem(r.folder);
      }, 'primary') : null,
      kit.button('Lưu đường dẫn', function () { return saveMem(memField.value); }),
      m.folder ? kit.button('Thôi dùng Drive', async function () {
        if (!confirm('Thôi đọc quy tắc và ghi nhật ký việc trên Drive? Tệp đã có trên Drive vẫn giữ nguyên.')) return;
        await kit.call('memoryClear');
        await kit.refresh();
      }, 'ghost') : null),
    kit.message('Nhật ký chỉ có nội dung việc, một dòng cho mỗi bước và kết quả. Không ghi kết quả gốc của công cụ, khóa, mật khẩu hay ID UltraViewer. Z không sửa thư mục rules/.'));
  el.append(mem.el);

  const priv = kit.card('Server riêng tư');
  priv.body.append(kit.message('Giữ lựa chọn riêng tư của từng server. Z Desk không chuyển dữ liệu MCP sang Gemini hoặc Claude khi AI tạm tắt.'));
  if (s.servers.length === 0) priv.body.append(kit.message('Chưa có MCP server nào trong tệp cấu hình.'));
  else priv.body.append(kit.h('ul', { class: 'list' }, s.servers.map(function (sv) {
    return kit.h('li', null,
      kit.h('div', null, kit.h('strong', null, sv.name), kit.h('div', { class: 'sub' }, sv.writeTools.length ? 'Công cụ ghi (cần duyệt): ' + sv.writeTools.join(', ') : 'Chỉ công cụ đọc')),
      kit.button(sv.private ? 'Bỏ riêng tư' : 'Đánh dấu riêng tư', async function () {
        await kit.call('setPrivate', { server: sv.name, private: !sv.private });
        await kit.refresh();
      }, sv.private ? 'ghost' : ''));
  })));
  el.append(priv.el);

  if (!s.listening) el.prepend(kit.message('Để chọn AI cho Trợ lý, bật nhận lệnh ở Điều khiển từ xa rồi mở Việc → Kết nối.'));
  if (s.listening) {
    try { await mountAssistants(el, kit, STATE, route.connections); }
    catch (e) { el.prepend(kit.message(e.message,'warn')); }
  }
  await drawJobs();
  const timer = setInterval(function () {
    if (!document.body.contains(jobsBox)) { clearInterval(timer); return; }
    drawJobs().catch(function () {});
  }, 2000);
});
`,
};
