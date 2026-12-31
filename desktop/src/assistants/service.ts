import { createHash } from 'node:crypto';
import type { AgentService } from '../agent/service.js';
import type { Selection } from '../memory/select.js';
import { RemoteError } from '../remote/errors.js';
import { BookStore, uid, type Book, type Draft, type Profile, type Provider, type Settings } from './book.js';
import { geminiName, type Writer } from './cli.js';
import type { SharedMemory } from '../memory/service.js';
import { PhoneChat } from './chat.js';
import { Conversation } from './conversation.js';
import { fail, promptOf, validateReport } from './report.js';
import { type Found, type Unlocker, windowsCli } from './verify.js';

type Params = Record<string, unknown>;
export const defaultFormat = 'Đã xong|Còn vướng|Tiếp theo|Phụ trách';
const running = (j: Draft) => j.state === 'queued' || j.state === 'running';
const current = (b: Book, id: unknown) => [...b.profiles].reverse().find((p) => p.id === id);
const stale = () => fail('Thông tin đã đổi. Mở lại để kiểm tra trước khi xác nhận.');
const channel = (owner: string) => (owner === 'pc' ? 'PC' : owner.startsWith('tg:') ? 'Telegram' : 'Máy tính');
const visible = (owner: string, other: string) => owner === 'pc' || owner === other;
const allowed = (p: Profile, owner: string) => owner === 'pc' || (owner.startsWith('tg:') ? p.telegram : p.phone);
const resolve = (s: Settings, p: Profile) => (p.provider === 'default' ? s.provider : p.provider);
const modelFor = (s: Settings, provider: Provider) => (provider === 'codex' ? 'ChatGPT' : s.model);
const providerOf = (x: unknown): Provider => (x === 'codex' || x === 'antigravity' ? x : fail('AI không hợp lệ.'));
const field = (value: unknown, max = 2000) =>
  typeof value === 'string' && value.trim() && value.length <= max ? value.trim() : fail('Nhập từ 1 đến ' + max + ' ký tự.');
const keyOf = (owner: string, requestId: string) =>
  createHash('sha256')
    .update(JSON.stringify([owner, requestId]))
    .digest('hex');
const sameName = (a: string, b: string) => a.normalize('NFC').toLowerCase() === b.normalize('NFC').toLowerCase();

function assertActor(b: Book, owner: string) {
  if (owner === 'pc') return;
  if (!b.settings.enabled || (!owner.startsWith('phone:') && owner !== b.bot.pair?.owner))
    fail('Kênh trợ lý đã tắt hoặc bị thu hồi.');
}
function find(b: Book, owner: string, id: unknown): Draft {
  const d = b.drafts.find((d) => d.id === id && visible(owner, d.owner));
  if (!d) throw new RemoteError('JOB_NOT_FOUND', 'Không tìm thấy bản này.', 404);
  return d;
}
function canRun(b: Book, d: Draft) {
  const p = current(b, d.agent.id);
  return (
    b.settings.enabled &&
    p?.active &&
    allowed(p, d.owner) &&
    (!d.owner.startsWith('tg:') || d.owner === b.bot.pair?.owner) &&
    b.settings.allowed.includes(d.provider) &&
    resolve(b.settings, p) === d.provider &&
    modelFor(b.settings, d.provider) === d.model &&
    d.revision === b.settings.revision
  );
}
function profileView(p: Profile, b: Book, owner: string) {
  const provider = resolve(b.settings, p);
  const base = {
    id: p.id,
    version: p.version,
    name: p.name,
    role: p.role,
    provider,
    model: modelFor(b.settings, provider),
    revision: b.settings.revision,
    available: b.settings.allowed.includes(provider),
  };
  if (owner === 'pc') return { ...base, ...p, effective: provider };
  return owner.startsWith('tg:') ? base : { ...base, instructions: p.instructions, format: p.format };
}
function summary(d: Draft) {
  return {
    id: d.id,
    root: d.root,
    version: d.version,
    state: d.state,
    review: d.review,
    name: d.agent.name,
    agentId: d.agent.id,
    agentVersion: d.agent.version,
    provider: d.provider,
    model: d.model,
    created: d.created,
    channel: channel(d.owner),
    delivery: d.delivery,
  };
}
function detail(d: Draft) {
  return { ...summary(d), source: d.source, feedback: d.feedback, result: d.result, error: d.error, parent: d.parent, recalled: d.recalled };
}
function trimBook(b: Book, now: number) {
  b.receipts = b.receipts.filter((r) => now - r.at < 48 * 3600_000);
  b.proposals = b.proposals.filter((p) => p.expires > now);
  const roots = [...new Set(b.drafts.map((d) => d.root))].reverse();
  const ended = roots.filter(
    (root) => !b.drafts.some((d) => d.root === root && (running(d) || d.review === 'pending' || d.delivery === 'pending')),
  );
  for (const root of ended.slice(50)) erase(b, root);
}
function erase(b: Book, root: string) {
  const ids = new Set(b.drafts.filter((d) => d.root === root).map((d) => d.id));
  b.drafts = b.drafts.filter((d) => !ids.has(d.id));
  b.bot.buttons = b.bot.buttons.filter((k) => !ids.has(String(k.params.id)));
  if (ids.has(String(b.bot.awaiting?.params.id))) delete b.bot.awaiting;
}

export interface Options {
  store: BookStore;
  jobs: Pick<AgentService, 'enqueueDraft' | 'stopDraft'> & { readonly busy?: boolean };
  privateMcp: () => Promise<boolean>;
  paired: (owner: string) => Promise<boolean>;
  notify?: () => Promise<void>;
  writer?: Writer;
  unlocker?: Unlocker;
  recall?: (query: string) => Promise<Selection>;
  /** Điều Z nhớ, để trang Trò chuyện tự nhớ và chuyển chuyện sang điện thoại. */
  shared?: SharedMemory;
  now?: () => number;
}
export class Assistants {
  readonly store: BookStore;
  readonly now: () => number;
  private readonly writer: Writer;
  private readonly unlocker: Unlocker;
  /** Câu hỏi từ Chat trên điện thoại. */
  private readonly chat: PhoneChat;
  /** Trang Trò chuyện trên PC. */
  readonly conversation?: Conversation;
  private closed = false;
  private test?: {
    id: string;
    kind: 'check' | 'unlock';
    provider: Provider;
    state: 'queued' | 'running' | 'done' | 'failed';
    step?: string;
    result?: { models: string[] } & Partial<Found>;
    error?: string;
  };
  private suggestion?: {
    id: string;
    state: 'queued' | 'running' | 'done' | 'failed';
    profile?: Pick<Profile, 'name' | 'role' | 'instructions' | 'format'>;
    error?: string;
  };
  constructor(private opts: Options) {
    this.store = opts.store;
    this.writer = opts.writer ?? windowsCli.writer;
    this.unlocker = opts.unlocker ?? windowsCli.unlocker;
    this.now = opts.now ?? Date.now;
    this.chat = new PhoneChat({
      store: this.store,
      jobs: opts.jobs,
      writer: this.writer,
      gate: (provider) => this.unlocker.view(provider),
      paired: opts.paired,
      recall: opts.recall,
      now: this.now,
    });
    if (opts.shared) this.conversation = new Conversation(this.chat, opts.shared, this.now);
  }
  async start() {
    if (await this.store.read((b) => b.drafts.some(running)))
      await this.store.update((b) => {
        for (const d of b.drafts.filter(running)) {
          d.state = 'interrupted';
          d.error = 'PC đã dừng giữa lượt. Giao lại khi cần.';
        }
      });
  }
  async close() {
    this.closed = true;
    this.stopSuggestion();
    this.stopTest();
    await this.chat.close();
    await this.revoke();
  }
  private async checkPrivacy() {
    if (await this.opts.privateMcp()) fail('Có MCP riêng tư. Z Desk đã chặn cả hai CLI.');
  }
  async revoke() {
    await this.chat.revoke();
    const pending = await this.store.read((b) => b.drafts.filter(running));
    if (!pending.length) return;
    const revoked = new Set<string>();
    for (const d of pending) if (d.owner.startsWith('phone:') && !(await this.opts.paired(d.owner))) revoked.add(d.owner);
    const ids = await this.store.read((b) =>
      b.drafts.filter((d) => running(d) && (this.closed || !canRun(b, d) || revoked.has(d.owner))).map((d) => d.id),
    );
    if (!ids.length) return;
    await this.store.update((b) => {
      for (const d of b.drafts) if (ids.includes(d.id) && running(d)) d.state = 'cancelled';
    });
    for (const id of ids) this.opts.jobs.stopDraft(id);
  }
  private stopSuggestion() {
    if (this.suggestion) this.opts.jobs.stopDraft(this.suggestion.id);
    this.suggestion = undefined;
  }

  private stopTest() {
    if (this.test) this.opts.jobs.stopDraft(this.test.id);
    this.test = undefined;
  }

  // Thử kết nối và mở khóa AI. Chỉ chạy khi bấm ở cửa sổ PC, xếp chung hàng với việc soạn để không chạy hai AI một lúc.
  private async startTest(kind: 'check' | 'unlock', p: Params) {
    const provider = providerOf(p.provider);
    const file = kind === 'unlock' ? field(p.file, 400) : '';
    if (this.test && ['queued', 'running'].includes(this.test.state)) return fail('Đang kiểm tra một AI. Chờ xong hoặc bấm Dừng.');
    await this.checkPrivacy();
    const test: NonNullable<Assistants['test']> = { id: uid(), kind, provider, state: 'queued' };
    this.test = test;
    this.opts.jobs.enqueueDraft(test.id, async (abort) => {
      const signal = AbortSignal.any([abort, AbortSignal.timeout(kind === 'unlock' ? 480_000 : 60_000)]);
      test.state = 'running';
      try {
        test.result =
          kind === 'unlock'
            ? await this.unlocker.unlock(provider, file, signal, (text) => (test.step = text))
            : { models: await this.writer.check(provider, signal) };
        test.state = 'done';
      } catch (e) {
        test.state = 'failed';
        test.error = e instanceof RemoteError ? e.message : 'Chưa kiểm tra xong. Thử lại sau.';
      }
    });
    return { id: test.id };
  }
  private async lock(provider: Provider) {
    if (this.test?.provider === provider) this.stopTest();
    await this.unlocker.lock(provider);
    // Đổi mã cài đặt để các lượt đang chờ hoặc đang chạy dừng lại.
    await this.store.update((b) => {
      b.settings.revision++;
    });
    this.stopSuggestion();
    await this.revoke();
    return { locked: true };
  }

  // Gợi ý chỉ ở RAM của cửa sổ PC. Không có quyền tự tạo hồ sơ hoặc chọn kênh.
  private async suggest(p: Params) {
    const description = field(p.description);
    const s = await this.store.read((b) => b.settings);
    if (!s.enabled || s.revision !== p.revision || s.provider !== p.provider) return stale();
    if (this.suggestion && ['queued', 'running'].includes(this.suggestion.state)) return fail('Đang soạn một hồ sơ.');
    const id = uid();
    this.suggestion = { id, state: 'queued' };
    this.opts.jobs.enqueueDraft(id, async (abort) => {
      const signal = AbortSignal.any([abort, AbortSignal.timeout(300000)]);
      const check = async () => {
        await this.checkPrivacy();
        if (this.closed || this.suggestion?.id !== id || (await this.store.read((b) => b.settings.revision !== s.revision)))
          return stale();
        signal.throwIfAborted();
      };
      try {
        await check();
        this.suggestion = { id, state: 'running' };
        const prompt =
          'Chỉ gợi ý một hồ sơ trợ lý soạn chữ tiếng Việt. Không dùng công cụ. Trả duy nhất JSON gồm name (tên ngắn), role (vai trò), instructions (lời dặn), format (tên các mục báo cáo phân cách bằng |). Không thêm quyền, thông tin đăng nhập hay kênh. Mô tả: ' +
          JSON.stringify(description);
        const raw = await this.writer.write(s.provider, modelFor(s, s.provider), prompt, signal, check);
        await check();
        const data = JSON.parse(raw);
        this.suggestion = {
          id,
          state: 'done',
          profile: {
            name: field(data.name, 40),
            role: field(data.role, 100),
            instructions: field(data.instructions),
            format: field(data.format, 240)
              .split('|')
              .map((t) => field(t, 60))
              .join('|'),
          },
        };
      } catch (e) {
        if (this.suggestion?.id === id)
          this.suggestion = {
            id,
            state: 'failed',
            error: e instanceof RemoteError ? e.message : 'Chưa soạn được hồ sơ. Hãy chọn mẫu hoặc nhập tay.',
          };
      }
    });
    return { id };
  }

  async request(owner: string, action: string, p: Params = {}): Promise<any> {
    try {
      if (this.closed) return fail('Dịch vụ đã dừng.');
      if (owner.startsWith('phone:') && !(await this.opts.paired(owner))) return fail('Cần ghép lại thiết bị.');
      if (action.startsWith('chat.')) return await this.chat.request(owner, action, p);
      if (action === 'assistant.capabilities') return this.store.read((b) => ({ enabled: b.settings.enabled, version: 1 }));
      if (owner === 'pc') {
        if (action === 'suggest') return await this.suggest(p);
        if (action === 'suggestion') {
          if (!this.suggestion || this.suggestion.id !== p.id) return stale();
          if (p.cancel === true) {
            this.stopSuggestion();
            return { cancelled: true };
          }
          const result = this.suggestion;
          if (['done', 'failed'].includes(result.state)) this.suggestion = undefined;
          return result;
        }
        if (action === 'settings')
          return this.store.read((b) => ({
            ...b.settings,
            protected: this.store.protected,
            bot: {
              name: b.bot.name,
              paired: b.bot.pair?.name,
              code: b.bot.code,
              expires: b.bot.expires,
              candidate: b.bot.candidate,
              saved: Boolean(b.bot.token),
            },
          }));
        if (action === 'configure') {
          const provider = providerOf(p.provider);
          const list = Array.isArray(p.allowed) ? [...new Set(p.allowed.map(providerOf))] : [];
          if (!list.includes(provider) || typeof p.enabled !== 'boolean') return fail('Chọn một AI đã cho phép.');
          const model = p.model ? field(p.model, 88) : '';
          if (model && !geminiName.test(model)) return fail('Chọn mã mô hình Gemini hợp lệ.');
          await this.store.update((b) => {
            if (p.revision !== b.settings.revision) return stale();
            b.settings = { provider, allowed: list, enabled: p.enabled === true, model, revision: b.settings.revision + 1 };
            if (!p.enabled) {
              b.bot = { token: b.bot.token, buttons: [] };
              b.proposals = [];
            }
          });
          this.stopSuggestion();
          await this.revoke();
          return { saved: true };
        }
        if (action === 'check') return await this.startTest('check', p);
        if (action === 'unlock.start') return await this.startTest('unlock', p);
        if (action === 'unlock.lock') return await this.lock(providerOf(p.provider));
        if (action === 'unlock.status') {
          const look = async (provider: Provider) => {
            const view = await this.unlocker.view(provider);
            return { provider, ...view, found: view.exe ?? (await this.unlocker.find(provider)) };
          };
          return { gates: await Promise.all([look('antigravity'), look('codex')]), test: this.test };
        }
        if (action === 'test') {
          if (!this.test || this.test.id !== p.id) return stale();
          if (p.cancel === true) {
            this.stopTest();
            return { cancelled: true };
          }
          return this.test;
        }
      }
      const read = ['assistant.list', 'draft.list', 'draft.get', 'assistant.history', 'draft.copy'].includes(action);
      if (read)
        return this.store.read((b) => {
          assertActor(b, owner);
          if (action === 'assistant.list') {
            const profiles = b.profiles.filter(
              (a) => current(b, a.id) === a && (owner === 'pc' || (a.active && allowed(a, owner))),
            );
            const proposals = b.proposals
              .filter((a) => (visible(owner, a.owner) || a.target === owner) && a.expires > this.now())
              .map((a) => ({ id: a.id, profile: a.profile, channel: channel(a.owner) }));
            return {
              profiles: profiles.map((a) => profileView(a, b, owner)),
              proposals: owner.startsWith('tg:') ? [] : proposals,
              revision: b.settings.revision,
              provider: b.settings.provider,
            };
          }
          if (action === 'assistant.history' && owner === 'pc') return { profiles: b.profiles.filter((a) => a.id === p.id) };
          if (action === 'draft.list')
            return {
              drafts: b.drafts
                .filter((d) => visible(owner, d.owner))
                .reverse()
                .map(summary),
            };
          if (action === 'draft.get') return { draft: detail(find(b, owner, p.id)) };
          if (action === 'draft.copy' && owner === 'pc') {
            const d = find(b, owner, p.id);
            return { prompt: promptOf(d, b.drafts.find((j) => j.id === d.parent)?.result) };
          }
          return fail('Thao tác chỉ có trên PC.');
        });
      const result = await this.store.update((b) => {
        assertActor(b, owner);
        trimBook(b, this.now());
        if (!b.settings.enabled) return fail('Bật Trợ lý trong Cài đặt Z Desk trước.');
        if (action.startsWith('assistant.')) return this.profile(b, owner, action, p);
        if (action === 'draft.submit' || action === 'draft.revise')
          return this.submit(b, owner, p, action === 'draft.revise');
        const d = find(b, owner, p.id);
        if (p.version !== d.version) return stale();
        if (action === 'draft.review') {
          if (
            d.review !== 'pending' ||
            (p.decision !== 'approved' && p.decision !== 'discarded') ||
            b.drafts.some((j) => j.parent === d.id && running(j))
          )
            return stale();
          d.review = p.decision === 'approved' ? 'approved' : 'discarded';
          if (d.review === 'approved')
            for (const j of b.drafts) {
              if (j.root === d.root && j !== d && j.review === 'approved') j.review = 'replaced';
            }
        } else if (action === 'draft.cancel' && running(d)) d.state = 'cancelled';
        else if (action === 'draft.delete' && owner === 'pc') {
          if (b.drafts.some((j) => j.root === d.root && running(j))) return fail('Dừng việc trước khi xóa.');
          erase(b, d.root);
          return { deleted: true };
        } else return stale();
        trimBook(b, this.now());
        return { draft: detail(d) };
      });
      if ('enqueue' in result && result.enqueue) {
        const id = result.enqueue;
        this.opts.jobs.enqueueDraft(id, (signal) => this.run(id, signal));
      }
      if (action === 'draft.cancel') this.opts.jobs.stopDraft(String(p.id));
      if (action.startsWith('assistant.')) await this.revoke();
      return result;
    } catch (e) {
      if (e instanceof RemoteError) throw e;
      return fail('Không thực hiện được. Kiểm tra sổ trợ lý và kết nối trên PC.');
    }
  }

  private profile(b: Book, owner: string, action: string, p: Params) {
    if (action === 'assistant.confirm') {
      if (typeof p.accept !== 'boolean') return fail('Cần xác nhận hồ sơ.');
      if (owner.startsWith('tg:')) return fail('Xác nhận hồ sơ trên PC.');
      const a = b.proposals.find((a) => a.id === p.id && (visible(owner, a.owner) || a.target === owner));
      if (!a) return stale();
      const next = a.profile;
      if (p.accept === true) {
        const before = current(b, next.id);
        if (
          (before?.version ?? 0) + 1 !== next.version ||
          (next.version > 1 && !before) ||
          (owner !== 'pc' && a.target !== owner && !allowed(next, owner)) ||
          (a.owner.startsWith('tg:') && a.owner !== b.bot.pair?.owner)
        )
          return stale();
        if (b.profiles.some((v) => v.id !== next.id && current(b, v.id) === v && sameName(v.name, next.name)))
          return fail('Tên này đã có. Hãy chọn tên khác.');
        b.profiles.push(next);
      }
      b.proposals = b.proposals.filter((x) => x.id !== a.id);
      return { saved: p.accept === true };
    }
    const before = current(b, p.id);
    if (p.id && (!before || !allowed(before, owner) || p.version !== before.version || (!before.active && owner !== 'pc')))
      return stale();
    if (action === 'assistant.delete' && before && owner === 'pc') {
      b.profiles = b.profiles.filter((x) => x.id !== before.id);
      b.proposals = b.proposals.filter((x) => x.profile.id !== before.id);
      for (const d of b.drafts) if (d.agent.id === before.id) d.agent.instructions = '';
      return { deleted: true };
    }
    if (action !== 'assistant.propose') return fail('Không hỗ trợ thao tác này.');
    const base: Profile = before ?? {
      id: uid(),
      version: 0,
      name: '',
      role: 'Thư ký',
      instructions: '',
      format: defaultFormat,
      active: true,
      phone: !owner.startsWith('tg:'),
      telegram: owner.startsWith('tg:'),
      provider: 'default',
    };
    const next = { ...base, version: base.version + 1 };
    if (p.teach && before) next.instructions = field(before.instructions + '\n' + field(p.teach, 1000));
    else {
      if (before && owner !== 'pc') return fail('Chỉ PC được đổi cấu hình hồ sơ.');
      next.name = field(p.name, 40);
      if (!/^[\p{L}\p{M}\d _-]+$/u.test(next.name)) return fail('Tên chỉ gồm chữ, số, dấu cách, gạch dưới hoặc gạch ngang.');
      next.role = field(p.role ?? base.role, 100);
      next.instructions = field(p.instructions);
      if (p.format)
        next.format = field(p.format, 240)
          .split('|')
          .map((t) => field(t, 60))
          .join('|');
      if (owner === 'pc') {
        next.phone = p.phone === true;
        next.telegram = p.telegram === true;
        next.active = p.active !== false;
        next.provider = !p.provider || p.provider === 'default' ? 'default' : providerOf(p.provider);
      }
    }
    const proposal = { id: uid(), owner, profile: next, expires: this.now() + 24 * 3600_000 };
    b.proposals.push(proposal);
    return owner.startsWith('tg:') ? { proposed: true } : { proposal };
  }

  private submit(b: Book, owner: string, p: Params, revise: boolean) {
    const key = keyOf(owner, field(p.requestId, 80));
    const receipt = b.receipts.find((r) => r.key === key);
    if (receipt) return { draft: detail(find(b, owner, receipt.id)) };
    const prev = revise ? find(b, owner, p.id) : undefined;
    if (
      prev &&
      (!prev.result ||
        prev.version !== p.version ||
        !['pending', 'approved'].includes(prev.review ?? '') ||
        b.drafts.some((j) => j.parent === prev.id && (running(j) || j.state === 'done')))
    )
      return stale();
    if (prev && prev.version >= 5) return fail('Đã đủ 5 bản. Xuất báo cáo hoặc giao việc mới.');
    const agent = prev?.agent ?? current(b, p.agentId);
    if (!agent || agent.version !== p.agentVersion || p.revision !== b.settings.revision) return stale();
    const provider = resolve(b.settings, agent);
    const model = modelFor(b.settings, provider);
    if (provider !== p.provider || (prev && (prev.provider !== provider || prev.model !== model))) return stale();
    if (b.drafts.filter(running).length >= 20) return fail('Hàng việc đang đầy. Thử lại sau.');
    const id = 'B' + ++b.seq;
    const d: Draft = {
      id,
      root: prev?.root ?? id,
      parent: prev?.id,
      version: (prev?.version ?? 0) + 1,
      owner: prev?.owner ?? owner,
      created: this.now(),
      agent: { ...agent },
      provider,
      model,
      revision: b.settings.revision,
      source: prev?.source ?? field(p.source),
      feedback: prev ? field(p.feedback) : undefined,
      state: 'queued',
    };
    if (!canRun(b, d)) return fail('Trợ lý hoặc AI đã tắt. Kiểm tra cài đặt trên PC.');
    b.drafts.push(d);
    b.receipts.push({ key, id, at: this.now() });
    return { draft: detail(d), enqueue: id };
  }

  private async run(id: string, abort: AbortSignal) {
    const limit = AbortSignal.timeout(300_000);
    const signal = AbortSignal.any([abort, limit]);
    const d = await this.store.update((b) => {
      const j = find(b, 'pc', id);
      if (!running(j) || !canRun(b, j) || this.closed) {
        j.state = 'cancelled';
        return;
      }
      j.state = 'running';
      return j;
    });
    if (!d) return;
    let result: string | undefined, error: string | undefined;
    try {
      if (d.owner.startsWith('phone:') && !(await this.opts.paired(d.owner))) fail('Thiết bị đã bị gỡ.');
      const previous = await this.store.read((b) => b.drafts.find((j) => j.id === d.parent)?.result);
      await this.checkPrivacy();
      if (d.provider === 'antigravity' && !d.model) fail('Chọn mô hình Gemini trong Kết nối trên PC.');
      signal.throwIfAborted();
      const beforeSend = async () => {
        await this.checkPrivacy();
        if (d.owner.startsWith('phone:') && !(await this.opts.paired(d.owner))) return stale();
        if (
          this.closed ||
          !(await this.store.read((b) => canRun(b, d) && b.drafts.some((j) => j.id === id && j.state === 'running')))
        )
          return stale();
        signal.throwIfAborted();
      };
      const recalled = (await this.opts.recall?.([d.source, d.feedback, d.agent.instructions].filter(Boolean).join('\n')))?.items.map((i) => i.text) ?? [];
      if (recalled.length)
        await this.store.update((b) => {
          const j = b.drafts.find((j) => j.id === id);
          if (j) j.recalled = recalled;
        });
      result = validateReport(await this.writer.write(d.provider, d.model, promptOf(d, previous, recalled), signal, beforeSend), d);
    } catch (e) {
      error = e instanceof RemoteError ? e.message : 'Không nhận được bản hoàn chỉnh. Kiểm tra kết nối rồi thử lại.';
    } finally {
      const paired = !d.owner.startsWith('phone:') || (await this.opts.paired(d.owner).catch(() => false));
      const send = await this.store.update((b) => {
        const j = b.drafts.find((j) => j.id === id);
        if (!j || j.state !== 'running') return false;
        if (this.closed || abort.aborted || !paired || !canRun(b, j)) {
          j.state = 'cancelled';
          return false;
        }
        if (result && !limit.aborted) {
          j.result = result;
          j.state = 'done';
          j.review = 'pending';
          const old = b.drafts.find((x) => x.id === j.parent);
          if (old?.review === 'pending') old.review = 'replaced';
        } else {
          j.state = 'failed';
          j.error = limit.aborted ? 'Đã quá 5 phút.' : error;
        }
        if (j.owner.startsWith('tg:')) j.delivery = 'pending';
        trimBook(b, this.now());
        return true;
      });
      if (send && d.owner.startsWith('phone:')) await this.opts.notify?.().catch(() => {});
    }
  }
}
