import { redact } from '../agent/driveMemory.js';
import type { Kind } from '../memory/model.js';
import { judge } from '../memory/remember.js';
import { isMoneyTalk } from '../memory/scope.js';
import type { SharedMemory } from '../memory/service.js';
import { pickTurns, TALK_KEEP } from '../memory/talk.js';
import { uid } from './book.js';
import { CHAT_LIMITS, type PhoneChat, type Question, type Turn } from './chat.js';
import { fail } from './report.js';

interface Entry {
  id: string;
  question: string;
  answer: string;
  at: number;
  /** Lượt nhận từ điện thoại. */
  phone?: boolean;
  used: string[];
  /** Mã điều Z vừa tự nhớ từ lượt này. */
  saved?: string;
  /** Điều Z hỏi trước khi nhớ. */
  ask?: { kind: Kind; text: string };
}

const WHY: Record<string, string> = {
  off: 'Bật Trợ lý ở trang Việc, phần Kết nối, để trò chuyện với AI trên PC.',
  model: 'Chọn mô hình AI ở trang Việc, phần Kết nối.',
  locked: 'AI trên PC còn khóa. Vào trang Việc, phần Kết nối, bấm Kiểm tra và mở khóa.',
  busy: 'AI trên PC đang làm việc khác. Chờ một lát rồi gửi lại.',
};
const STOPPED = 'AI trên PC đã dừng trước khi trả lời.';
const MAX_ENTRIES = 50;

/** Trò chuyện với AI ngay trên PC. Chỉ nằm trong RAM của Z Desk, giữ 12 giờ. */
export class Conversation {
  private entries: Entry[] = [];
  private pending?: { id: string; question: string };
  private problem = '';
  /** Câu chưa được trả lời, trả lại ô nhập. */
  private draft = '';

  constructor(private readonly chat: PhoneChat, private readonly memory: SharedMemory, private readonly now: () => number) {}

  private trim() {
    this.entries = this.entries.filter((e) => this.now() - e.at <= TALK_KEEP).slice(-MAX_ENTRIES);
  }

  private giveBack(question: string, reason: string) {
    this.pending = undefined;
    this.draft = question;
    this.problem = reason;
  }

  async control(op: string, p: Record<string, unknown>): Promise<unknown> {
    this.trim();
    if (this.pending?.id && this.chat.stopped(this.pending.id)) this.giveBack(this.pending.question, STOPPED);
    switch (op) {
      case 'talk.view':
        return this.view();
      case 'talk.ask':
        return this.ask(p.text);
      case 'talk.stop':
        if (this.pending) {
          const { id, question } = this.pending;
          this.giveBack(question, 'Đã dừng chờ AI.');
          this.chat.stopLocal(id);
        }
        return this.view();
      case 'talk.clear':
        if (this.pending) return fail('Dừng câu đang hỏi trước.');
        this.entries = [];
        this.problem = this.draft = '';
        return this.view();
      case 'talk.send': {
        const turns = pickTurns(this.entries, this.now());
        if (!turns.length) return fail('Chưa có lượt nào chuyển được trong 12 giờ qua. Tin về tiền bạc và sức khỏe không đi theo.');
        const { drive } = await this.memory.sendTalk(turns);
        return { turns: turns.length / 2, drive };
      }
      case 'talk.take': {
        const talk = await this.memory.takeTalk(p.id);
        if (talk && p.accept === true)
          for (let i = 0; i < talk.turns.length; i += 2)
            this.entries.push({ id: uid(), question: talk.turns[i]!.text, answer: talk.turns[i + 1]!.text, at: this.now(), phone: true, used: [] });
        return this.view();
      }
      case 'talk.keep': {
        const e = this.entries.find((x) => x.id === p.id);
        const ask = e?.ask;
        if (!e || !ask) return this.view();
        if (p.accept === true) e.saved = (await this.memory.remember(ask.text, ask.kind)).id;
        delete e.ask;
        return this.view();
      }
      case 'talk.undo': {
        const e = this.entries.find((x) => x.id === p.id);
        if (e?.saved) await this.memory.control({ op: 'change', change: 'forget', id: e.saved });
        return this.view();
      }
      default:
        return fail('Thao tác không hỗ trợ.');
    }
  }

  private async view() {
    // Chụp lại trước khi đọc kho: lượt vừa xong luôn được thêm sau khi điều của nó đã vào kho.
    const entries = [...this.entries];
    const { pending, problem, draft } = this;
    const items = await this.memory.items().catch(() => []);
    const live = new Map(items.filter((i) => i.state !== 'gone').map((i) => [i.id, i.text]));
    const { inbox, sent } = await this.memory.talks().catch(() => ({ inbox: undefined, sent: undefined }));
    const ready = await this.chat.ready();
    return {
      ready: ready.ready,
      reason: ready.ready || pending ? '' : (WHY[(ready as { reason: string }).reason] ?? 'AI trên PC chưa sẵn sàng.'),
      entries: entries.map((e) => ({
        id: e.id, question: e.question, answer: e.answer, at: e.at, phone: e.phone === true,
        used: e.used.length, usedTexts: e.used.flatMap((id) => live.get(id) ?? []),
        ...(e.saved && { saved: live.get(e.saved) ?? null }),
        ...(e.ask && { ask: e.ask.text }),
      })),
      pending: pending?.question ?? null,
      problem,
      draft,
      inbox: inbox ? { id: inbox.id, at: inbox.at, first: inbox.turns.at(-2)!.text, turns: inbox.turns.length / 2 } : null,
      sentAt: sent?.at ?? null,
    };
  }

  private async ask(value: unknown) {
    if (this.pending) return fail('Z đang trả lời câu trước.');
    const text = typeof value === 'string' ? value.trim() : '';
    if (!text) return fail('Nhập câu hỏi trước.');
    if (text.length > CHAT_LIMITS.text) return fail(`Câu hỏi tối đa ${CHAT_LIMITS.text} ký tự.`);
    if (isMoneyTalk(text) || redact(text) !== text) return fail('Có chuyện tiền bạc hoặc mật khẩu nên Z không gửi cho AI. Hãy bỏ phần đó rồi gửi lại.');
    const ready = await this.chat.ready();
    if (!ready.ready) return fail(WHY[(ready as { reason: string }).reason] ?? 'AI trên PC chưa sẵn sàng.');
    const rules = await this.memory.rules();
    const mark = (this.pending = { id: '', question: text });
    this.problem = this.draft = '';
    try {
      const q = await this.chat.begin('pc', uid(), text, this.history(), rules, (done) => void this.finish(mark, done));
      mark.id = q.id;
    } catch (error) {
      if (this.pending === mark) this.pending = undefined;
      this.draft = text;
      throw error;
    }
    return this.view();
  }

  /** Các lượt gần nhất vừa trong giới hạn của một câu hỏi. */
  private history(): Turn[] {
    const kept: Turn[] = [];
    let room = CHAT_LIMITS.history;
    for (const e of [...this.entries].reverse()) {
      room -= e.question.length + e.answer.length;
      if (room < 0 || kept.length + 2 > CHAT_LIMITS.turns) break;
      kept.unshift({ role: 'user', text: e.question }, { role: 'model', text: e.answer });
    }
    return kept;
  }

  private async finish(mark: { question: string }, q: Question) {
    if (this.pending !== mark) return;
    if (q.state !== 'done' || !q.text) {
      return this.giveBack(mark.question, q.error ?? STOPPED);
    }
    const entry: Entry = { id: uid(), question: mark.question, answer: q.text, at: this.now(), used: q.memories };
    try {
      const verdict = judge(q.remember, mark.question, await this.memory.items());
      if (verdict.do === 'save') entry.saved = (await this.memory.remember(verdict.text!, verdict.kind!)).id;
      if (verdict.do === 'ask') entry.ask = { kind: verdict.kind!, text: verdict.text! };
    } catch {
      // Kho đầy hoặc hỏng thì vẫn hiện câu trả lời.
    }
    if (this.pending !== mark) {
      if (entry.saved) await this.memory.control({ op: 'change', change: 'forget', id: entry.saved }).catch(() => undefined);
      return;
    }
    this.pending = undefined;
    this.entries.push(entry);
  }
}
