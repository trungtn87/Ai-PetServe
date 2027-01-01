import { TelegramGroups } from './groups.js';
import type { OfficeStore } from '../office/store.js';
import { randomInt } from 'node:crypto';
import { setTimeout as sleep } from 'node:timers/promises';
import { uid, type Bot, type Button, type Pair } from './book.js';
import { fail } from './report.js';
import type { Assistants } from './service.js';
import { RemoteError } from '../remote/errors.js';

type Params = Record<string, unknown>;
type Api = (token: string, method: string, params: Params, signal: AbortSignal) => Promise<any>;
type Option = [string, Button['action'], Params];
const ttl = 10 * 60_000;
// Telegram báo 409 cả khi lượt hỏi cũ của chính Z chưa đóng hẳn, nên chỉ chờ rồi thử lại.
const BUSY = 'Bot đang được nơi khác dùng. Z vẫn tự thử lại. Nếu báo mãi, tắt nơi đang dùng bot này.';
const code = () => randomInt(100000, 1000000).toString();
const api: Api = async (token, method, params, signal) => {
  const response = await fetch('https://api.telegram.org/bot' + token + '/' + method, {
    method: 'POST',
    redirect: 'error',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(params),
    signal: AbortSignal.any([signal, AbortSignal.timeout(7500)]),
  });
  if (response.status === 409) return fail(BUSY);
  if (!response.ok) return fail('Không gọi được Telegram. Kiểm tra token và kết nối.');
  const json = (await response.json()) as { ok: boolean; result: unknown };
  if (!json.ok) return fail('Telegram từ chối yêu cầu.');
  return json.result;
};

export class Telegram {
  private abort = new AbortController();
  private loop?: Promise<void>;
  private setup = false;
  private readonly groups?: TelegramGroups;
  status = '';
  constructor(
    private desk: Assistants,
    private call: Api = api,
    office?: OfficeStore,
    private readonly wait = { retry: 5000, busy: 15_000 },
  ) {
    if (office) this.groups = new TelegramGroups(desk, office);
  }

  private async stop() {
    this.abort.abort();
    await this.loop;
    this.abort = new AbortController();
    this.loop = undefined;
  }
  async close() {
    await this.stop();
  }
  async start() {
    const active = await this.desk.store.read(
      (b) => b.settings.enabled && !!b.bot.token && !!(b.bot.pair || b.bot.code || b.bot.candidate),
    );
    if (!active) {
      await this.stop();
      return;
    }
    if (this.loop) return;
    this.loop = this.poll(this.abort.signal);
  }

  async control(action: string, p: Params) {
    if (this.setup) return fail('Đang kết nối bot.');
    if (action.startsWith('group.')) {
      if (!this.groups) return fail('Chưa có sổ văn phòng.');
      return this.groups.control(action, p);
    }
    this.setup = true;
    try {
      if (action === 'bot.disconnect') {
        await this.stop();
        await this.desk.store.update((b) => {
          b.bot = { buttons: [], token: p.remove === true ? undefined : b.bot.token };
          b.proposals = b.proposals.filter((a) => !a.owner.startsWith('tg:'));
        });
        await this.desk.revoke();
        this.status = '';
        return { disconnected: true };
      }
      if (action === 'bot.confirm') {
        const pair = await this.desk.store.update((b) => {
          const candidate = b.bot.candidate;
          if (!candidate || p.owner !== candidate.owner || (b.bot.expires ?? 0) <= this.desk.now())
            return fail('Mã ghép đã hết hạn.');
          b.bot.pair = candidate;
          b.bot.since = Math.floor(this.desk.now() / 1000);
          delete b.bot.candidate;
          delete b.bot.expires;
          return candidate;
        });
        await this.send(pair, 'Đã ghép Z Desk. Gõ /doi để xem trợ lý, /giao Tên: ghi chú để giao việc.').catch(() => {});
        return { paired: true };
      }
      if (action !== 'bot.connect' || !this.desk.store.protected) return fail('Telegram cần DPAPI trên Windows.');
      const saved = await this.desk.store.read((b) => ({
        enabled: b.settings.enabled,
        token: b.bot.token,
        paired: !!b.bot.pair,
      }));
      if (!saved.enabled || saved.paired) return fail('Bật Trợ lý và ngắt bot cũ trước khi ghép.');
      const token = String(p.token || saved.token || '').trim();
      if (!/^\d{4,20}:[\w-]{24,120}$/.test(token)) return fail('Token bot không đúng dạng.');
      const signal = this.abort.signal;
      const me = await this.call(token, 'getMe', {}, signal);
      const hook = await this.call(token, 'getWebhookInfo', {}, signal);
      if (!me?.is_bot || hook?.url !== '') return fail('Bot không hợp lệ hoặc đang gắn webhook.');
      await this.stop();
      const now = this.desk.now();
      await this.desk.store.update((b) => {
        if (!b.settings.enabled) return fail('Trợ lý đã tắt.');
        b.bot = {
          token,
          botId: me.id,
          canJoinGroups: me.can_join_groups,
          name: me.username,
          buttons: [],
          since: Math.floor(now / 1000),
          code: code(),
          expires: now + 300_000,
          attempts: 0,
        };
      });
      this.status = '';
      await this.start();
      return { active: true };
    } catch (e) {
      if (e instanceof RemoteError) throw e;
      return fail('Không kết nối được Telegram. Kiểm tra mạng và token bot.');
    } finally {
      this.setup = false;
    }
  }

  private async poll(signal: AbortSignal) {
    while (!signal.aborted) {
      try {
        const bot = await this.desk.store.read((b) => b.bot);
        if (!bot.token || (!bot.pair && (bot.expires ?? 0) <= this.desk.now())) return;
        if (bot.pair) await this.deliver(bot.pair);
        const updates = await this.call(
          bot.token,
          'getUpdates',
          { offset: bot.offset, timeout: 3, limit: 10, allowed_updates: ['message', 'callback_query', 'my_chat_member'] },
          signal,
        );
        for (const u of updates) {
          if (signal.aborted) return;
          await this.receive(u, bot.botId!);
        }
        this.status = '';
      } catch (e) {
        if (signal.aborted) return;
        this.status = e instanceof RemoteError ? e.message : 'Telegram mất kết nối. Đang thử lại.';
        await sleep(this.status === BUSY ? this.wait.busy : this.wait.retry, undefined, { signal }).catch(() => {});
      }
    }
  }

  private async send(pair: Pair, text: string, options: Option[] = []) {
    const now = this.desk.now();
    const keys = options.map(([label, action, params]) => ({
      label,
      button: { id: uid(), owner: pair.owner, action, params, expires: now + ttl },
    }));
    if (keys.length)
      await this.desk.store.update((b) => {
        if (b.bot.pair?.owner !== pair.owner) return fail('Đã ngắt bot.');
        b.bot.buttons = [...b.bot.buttons.filter((k) => k.expires > now), ...keys.map((k) => k.button)].slice(-100);
      });
    const pages = Array.from(text.matchAll(/[\s\S]{1,3500}/gu), (x) => x[0]);
    for (const [i, page] of pages.entries()) {
      const token = await this.desk.store.read((b) => b.bot.pair?.owner === pair.owner && b.bot.token);
      if (!token) return;
      const keyboard = keys.map((k) => [{ text: k.label, callback_data: k.button.id }]);
      await this.call(
        token,
        'sendMessage',
        {
          chat_id: pair.chat,
          text: pages.length > 1 ? i + 1 + '/' + pages.length + '\n' + page : page,
          link_preview_options: { is_disabled: true },
          reply_markup: i === pages.length - 1 && keys.length ? { inline_keyboard: keyboard } : undefined,
        },
        this.abort.signal,
      );
    }
  }

  private async deliver(pair: Pair) {
    const id = await this.desk.store.read(
      (b) => b.drafts.find((d) => d.owner === pair.owner && d.delivery === 'pending')?.id,
    );
    if (!id) return;
    // Không tự gửi lại nếu mất phản hồi sau khi Telegram đã nhận tin.
    const claimed = await this.desk.store.update((b) => {
      const d = b.drafts.find((j) => j.id === id && j.delivery === 'pending');
      if (!d || b.bot.pair?.owner !== pair.owner) return false;
      d.delivery = 'check';
      return true;
    });
    if (!claimed) return;
    await this.show(pair, id);
    await this.desk.store.update((b) => {
      const d = b.drafts.find((j) => j.id === id);
      if (d) d.delivery = 'sent';
    });
  }

  private async show(pair: Pair, id: string) {
    const { draft: d } = await this.desk.request(pair.owner, 'draft.get', { id });
    const p = { id, version: d.version, agentId: d.agentId, agentVersion: d.agentVersion, provider: d.provider };
    const options: Option[] = [];
    if (d.review === 'pending')
      options.push(['Duyệt bản này', 'review', p], ['Góp ý', 'feedback', p], ['Dạy ' + d.name, 'teach', p]);
    if (['queued', 'running'].includes(d.state)) options.push(['Dừng việc', 'cancel', p]);
    await this.send(
      pair,
      id + ' · ' + d.name + ' · Bản ' + d.version + ' · ' + d.provider + '\n' + (d.result || d.error || d.state),
      options,
    );
  }

  async receive(u: any, botId: number) {
    const q = u.callback_query;
    const msg = q ? q.message : u.message;
    const from = q ? q.from : msg?.from;
    const bot = await this.desk.store.read((b) => b.bot);
    if (!bot.token || botId !== bot.botId || !Number.isSafeInteger(u.update_id) || u.update_id < (bot.offset ?? 0)) return;
    let advance = true;
    try {
      if (!q && bot.pair && this.groups) {
        const event = u.my_chat_member;
        if (event?.new_chat_member?.user?.id === botId && ['left', 'kicked'].includes(event.new_chat_member.status)) {
          await this.groups.removed(botId, event.chat?.id);
          return;
        }
        if (msg?.chat?.type === 'group' || msg?.chat?.type === 'supergroup') {
          if (msg.migrate_to_chat_id) return await this.groups.removed(botId, msg.chat.id);
          // Chỉ xác nhận update sau khi đã ghi sổ. Nếu gửi phản hồi lỗi,
          // giữ nguyên việc đã lưu và không tự gửi tin lần hai.
          advance = false;
          await this.groups.receive(botId, msg, async text => {
            advance = true;
            await this.call(bot.token!, 'sendMessage', {
              chat_id: msg.chat.id, text,
              message_thread_id: msg.is_topic_message ? msg.message_thread_id : undefined,
              reply_parameters: { message_id: msg.message_id },
              link_preview_options: { is_disabled: true },
            }, this.abort.signal);
          });
          advance = true;
          return;
        }
      }
      if (
        !msg ||
        msg.chat?.type !== 'private' ||
        msg.forward_origin ||
        msg.forward_date ||
        msg.edit_date ||
        msg.via_bot ||
        !from ||
        from.is_bot ||
        !Number.isSafeInteger(from.id) ||
        msg.chat.id !== from.id ||
        msg.date < (bot.since ?? 0)
      )
        return;
      if (!bot.pair) {
        if (!q && bot.code && msg.text?.startsWith('/start ')) await this.pair(bot, from, msg.text);
        return;
      }
      const pair = bot.pair;
      if (from.id !== pair.user || msg.chat.id !== pair.chat) return;
      try {
        if (q) {
          if (msg.from?.id !== botId) return;
          await this.call(bot.token, 'answerCallbackQuery', { callback_query_id: q.id }, this.abort.signal).catch(() => {});
          await this.press(pair, q.data);
        } else if (typeof msg.text === 'string') await this.text(pair, msg.text.trim(), msg.date * 1000);
      } catch (e) {
        if (e instanceof RemoteError) await this.send(pair, e.message);
        else throw e;
      }
    } finally {
      if (advance) await this.desk.store.update((b) => {
        if (b.bot.botId === botId) b.bot.offset = Math.max(b.bot.offset ?? 0, u.update_id + 1);
      });
    }
  }

  private async pair(bot: Bot, from: any, text: string) {
    const candidate = await this.desk.store.update((b) => {
      const t = b.bot;
      if (!t.code || bot.code !== t.code || (t.expires ?? 0) <= this.desk.now()) return;
      if (text !== '/start ' + t.code) {
        t.attempts = (t.attempts ?? 0) + 1;
        if (t.attempts >= 5) delete t.code;
        return;
      }
      delete t.code;
      t.candidate = {
        user: from.id,
        chat: from.id,
        name: String(from.username || from.first_name || from.id),
        owner: 'tg:' + uid(),
        check: code(),
      };
      return t.candidate;
    });
    if (candidate)
      await this.call(
        bot.token!,
        'sendMessage',
        { chat_id: candidate.chat, text: 'Đối chiếu ' + candidate.check + ' rồi bấm Cho phép trên PC.' },
        this.abort.signal,
      );
  }

  private async press(pair: Pair, id: string) {
    const k = await this.desk.store.update((b) => {
      const key = b.bot.buttons.find((x) => x.id === id && x.owner === pair.owner && x.expires > this.desk.now());
      if (!key || b.bot.pair?.owner !== pair.owner) return;
      b.bot.buttons = b.bot.buttons.filter((x) => x.id !== id);
      if (key.action === 'feedback' || key.action === 'teach') b.bot.awaiting = key;
      return key;
    });
    if (!k) return;
    if (k.action === 'feedback' || k.action === 'teach') {
      const { draft } = await this.desk.request(pair.owner, 'draft.get', { id: k.params.id });
      if (draft.review !== 'pending' || draft.version !== k.params.version) return fail('Bản này đã đổi.');
      await this.send(pair, k.action === 'teach' ? 'Nhập lời dặn cho lần sau. PC sẽ duyệt.' : 'Nhập góp ý chỉ cho bản này.');
      return;
    }
    const r = await this.desk.request(pair.owner, 'draft.' + k.action, {
      ...k.params,
      requestId: k.id,
      decision: 'approved',
    });
    await this.send(
      pair,
      r.draft.id + ' · ' + (k.action === 'review' ? 'Đã duyệt' : k.action === 'cancel' ? 'Đã dừng' : 'Đã xếp hàng'),
    );
  }

  private async text(pair: Pair, text: string, at: number) {
    const owner = pair.owner;
    if (text === '/huy') {
      await this.desk.store.update((b) => {
        b.bot.buttons = [];
        delete b.bot.awaiting;
      });
      return this.send(pair, 'Đã hủy thao tác chờ.');
    }
    const { profiles, revision } = await this.desk.request(owner, 'assistant.list');
    if (text === '/doi')
      return this.send(pair, profiles.map((a: any) => a.name + ' · ' + a.role).join('\n') || 'Chưa có trợ lý cho Telegram.');
    if (/^\/viec(?: |$)/.test(text)) {
      if (text.startsWith('/viec ')) return this.show(pair, text.slice(6).trim().toUpperCase());
      const { drafts } = await this.desk.request(owner, 'draft.list');
      return this.send(
        pair,
        drafts
          .slice(0, 10)
          .map((d: any) => '/viec ' + d.id + ' · ' + d.name)
          .join('\n') || 'Chưa có việc.',
      );
    }
    if (text.startsWith('/dung ')) {
      const { draft } = await this.desk.request(owner, 'draft.get', { id: text.slice(6).trim().toUpperCase() });
      return this.send(pair, 'Dừng ' + draft.id + '?', [['Dừng việc', 'cancel', { id: draft.id, version: draft.version }]]);
    }
    if (text.startsWith('/tuyen ')) {
      const [name, ...rest] = text.slice(7).split(':');
      await this.desk.request(owner, 'assistant.propose', { name, instructions: rest.join(':') });
      return this.send(pair, 'Đã gửi đề nghị tuyển. Mở Trợ lý trên PC để duyệt.');
    }
    const k = await this.desk.store.read((b) => b.bot.awaiting);
    if (k && k.owner === owner && k.expires > this.desk.now() && !text.startsWith('/')) {
      await this.desk.store.update((b) => {
        delete b.bot.awaiting;
      });
      const { draft } = await this.desk.request(owner, 'draft.get', { id: k.params.id });
      if (draft.review !== 'pending' || draft.version !== k.params.version)
        return fail('Bản này đã đổi. Mở lại bằng /viec.');
      if (k.action === 'teach') {
        await this.desk.request(owner, 'assistant.propose', {
          id: k.params.agentId,
          version: k.params.agentVersion,
          teach: text,
        });
        return this.send(pair, 'Đã đề nghị dạy trợ lý. Mở PC để xem và xác nhận.');
      }
      return this.send(pair, 'Chỉ sửa ' + k.params.id + ' qua ' + k.params.provider + '\n' + text, [
        ['Sửa bản này', 'revise', { ...k.params, feedback: text, revision }],
      ]);
    }
    const m = /^(?:\/giao\s+|@)?(.+?)(?:\s+ơi[, ]+|:\s*)([\s\S]+)$/iu.exec(text);
    const a = profiles.find((v: any) => v.name.toLowerCase() === m?.[1]?.trim().toLowerCase());
    if (!m || !a) return this.send(pair, 'Dùng /doi, /giao Tên: ghi chú, /viec, /dung B1, /tuyen Tên: lời dặn hoặc /huy.');
    const source = m[2]!.trim();
    if (source.length > 2000) return fail('Ghi chú tối đa 2.000 ký tự.');
    const warning = this.desk.now() - at > ttl ? 'Tin cũ. Xem lại trước khi giao.\n' : '';
    return this.send(
      pair,
      warning + a.name + ' · ' + a.provider + ' · ' + a.model + '\n' + source + '\nTrả kết quả tại đây và trên PC.',
      [['Giao ' + a.name, 'submit', { agentId: a.id, agentVersion: a.version, revision, provider: a.provider, source }]],
    );
  }
}
