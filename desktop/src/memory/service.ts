import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { RemoteError } from '../remote/errors.js';
import { canJoin, fileOf, overwriteSnapshot, readSnapshot, SPACE, stampOf, type Snapshot } from './drive.js';
import {
  absent, addItem, alwaysChars, changeItem, digest, isActive, isLive, MAX_ALWAYS, MAX_LIVE, MemoryError, mergeAll, newItemId, parseItems, tidy, versionOf,
  type Change, type Item, type Kind,
} from './model.js';
import { search, select, type Selection } from './select.js';
import type { MemoryBook, MemoryStore } from './store.js';
import { parseTalk, talkAlive, type Talk, type TalkTurn } from './talk.js';
import { memoryRules } from './remember.js';

export const POLL_MS = 60_000;
const REFRESH_MS = 10 * 60_000;
/** Trước khi gọi AI chỉ chờ Drive chừng này, quá thì dùng bản trên máy. */
export const PROMPT_WAIT_MS = 1000;
/** Mỗi gói qua Tailscale, để cả vỏ và chữ ký vẫn dưới MAX_BODY_BYTES sau khi mã base64. */
export const PACKET_BYTES = 10_000;

export interface MemoryOptions {
  store: MemoryStore;
  /** Thư mục "PetServe Z" đang chọn, đọc lại mỗi lần vì Owner đổi được lúc đang chạy. */
  folder: () => Promise<string | undefined>;
  now?: () => number;
  log?: (line: string) => void;
}

const OTHER_PHONE = { state: 'other', reason: 'Điện thoại đang dùng bộ nhớ của tài khoản Google khác. Z Desk giữ bản trên máy, không trộn hai bên.' } as const;

export type DriveState = 'off' | 'waiting' | 'ok' | 'error' | 'other';

export class SharedMemory {
  readonly now: () => number;
  private drive: { state: DriveState; reason?: string } = { state: 'waiting' };
  private phoneStamp?: string;
  private folder?: string;
  private written?: string;
  private syncing?: Promise<void>;
  private again = false;
  private linkOther = false;
  private timer?: NodeJS.Timeout;

  constructor(private readonly options: MemoryOptions) {
    this.now = options.now ?? Date.now;
  }

  start(): void {
    void this.sync();
    this.timer = setInterval(() => void this.sync(), POLL_MS);
    this.timer.unref();
  }

  async close(): Promise<void> {
    clearInterval(this.timer);
    await this.syncing;
  }

  /** Ghép với hai tệp trên Drive. Không bao giờ ném lỗi: lý do nằm trong trạng thái. */
  sync(): Promise<void> {
    if (this.syncing) {
      this.again = true;
      return this.syncing;
    }
    this.syncing = (async () => {
      do {
        this.again = false;
        try {
          await this.syncDrive();
        } catch (error) {
          this.phoneStamp = undefined;
          const reason = error instanceof MemoryError ? error.message : 'Không đọc hoặc ghi được thư mục PetServe Z. Kiểm tra Google Drive trên máy tính.';
          if (this.drive.reason !== reason) this.options.log?.(`Điều Z nhớ: ${reason}`);
          this.drive = { state: 'error', reason };
        }
      } while (this.again);
    })().finally(() => {
      this.syncing = undefined;
    });
    return this.syncing;
  }

  private async syncDrive(): Promise<void> {
    const { store } = this.options;
    // Xóa chữ của mục quên quá hạn cả khi không có gì mới từ điện thoại.
    await store.update((book) => {
      book.items = tidy(book.items, this.now());
      this.expire(book);
    });
    const folder = await this.options.folder();
    if (!folder) {
      this.drive = { state: 'off' };
      return;
    }
    if (folder !== this.folder) {
      this.folder = folder;
      this.phoneStamp = undefined;
      this.written = undefined;
    }
    const stamp = await stampOf(fileOf(folder, 'phone'));
    const mineStamp = await stampOf(fileOf(folder, 'desk'));
    if (!stamp || !mineStamp) {
      this.phoneStamp = undefined;
      this.drive = { state: 'waiting', reason: 'Chưa thấy tệp bộ nhớ của điện thoại. Mở app, vào Cài đặt, Điều Z nhớ rồi bấm Đồng bộ.' };
      return;
    }
    if (stamp !== this.phoneStamp) {
      const phone = (await readSnapshot(folder, 'phone'))!;
      // Máy mới cài lại: lấy cả bản cũ của chính PC. Tệp này hỏng thì bỏ qua, vì chỉ PC ghi nó.
      const own = await readSnapshot(folder, 'desk').catch(() => undefined);
      const joined = await store.update((book) => {
        if (!canJoin(book.space, phone.space)) return false;
        const now = this.now();
        if (!book.space && own?.space === phone.space) this.absorb(book, own.items, now, 0, now);
        book.space = phone.space;
        this.absorb(book, phone.items, now, book.syncedAt, phone.syncedAt);
        this.receive(book, phone.talk);
        book.syncedAt = now;
        book.driveAt = now;
        return true;
      });
      if (!joined) {
        this.drive = { state: 'other', reason: 'Thư mục này thuộc bộ nhớ của tài khoản Google khác. Z Desk giữ bản trên máy, không trộn hai bên.' };
        return;
      }
      this.phoneStamp = stamp;
    }
    const book = await store.read();
    if (book.space === '') return;
    const mark = markOf(book);
    if (this.written === undefined) {
      const own = await readSnapshot(folder, 'desk').catch(() => undefined);
      if (own && own.space === book.space) this.written = markOf(own);
    }
    if (this.written !== mark) {
      const snapshot: Snapshot = { v: 1, space: book.space, by: 'desk', savedAt: this.now(), syncedAt: book.syncedAt, items: book.items, ...(book.talk && { talk: book.talk }) };
      if (!(await overwriteSnapshot(folder, snapshot))) throw new MemoryError('Tệp bộ nhớ của PC trên Drive vừa mất. Mở app điện thoại để tạo lại.');
      this.written = mark;
    }
    // Tệp điện thoại không đổi cũng là đã đọc bản mới nhất, nên PC không tính là vắng.
    if (this.now() - book.driveAt > REFRESH_MS) {
      await store.update((b) => {
        b.syncedAt = this.now();
        b.driveAt = this.now();
      });
    }
    this.drive = { state: 'ok' };
  }

  private absorb(book: MemoryBook, theirs: Item[], now: number, mySync: number, theirSync: number): void {
    const merged = mergeAll({ mine: book.items, theirs, now, mySync, theirSync });
    book.items = merged.items;
    const known = new Set(book.review.map((i) => i.id));
    book.review.push(...merged.review.filter((i) => !known.has(i.id)));
  }

  /** PC vắng quá 180 ngày: lấy bản của điện thoại làm gốc, mục riêng của PC chờ người dùng xem lại. */
  private setAside(now: number): Promise<void> {
    return this.options.store.update((book) => {
      const known = new Set(book.review.map((i) => i.id));
      book.review.push(...book.items.filter((i) => isLive(i) && !known.has(i.id)));
      book.items = [];
      book.syncedAt = now;
    });
  }

  // ---- Tiếp chuyện ----

  private expire(book: MemoryBook): void {
    if (!talkAlive(book.talk, this.now())) delete book.talk;
    if (!talkAlive(book.inbox, this.now())) delete book.inbox;
  }

  private receive(book: MemoryBook, talk: Talk | undefined): void {
    if (talkAlive(talk, this.now()) && talk.from === 'phone' && talk.at > (book.talkSeen?.at ?? 0) && talk.at >= (book.inbox?.at ?? 0)) book.inbox = talk;
  }

  /** Để sẵn chuyện cho điện thoại lấy, qua Tailscale hoặc Drive. */
  async sendTalk(turns: TalkTurn[]): Promise<{ drive: boolean }> {
    await this.options.store.update((book) => {
      book.talk = { id: newItemId(), from: 'desk', at: this.now(), turns };
    });
    await this.sync();
    return { drive: this.drive.state === 'ok' };
  }

  /** Chuyện đang chờ và chuyện đã gửi mà điện thoại chưa nhận. */
  async talks(): Promise<{ inbox?: Talk; sent?: Talk }> {
    const book = await this.options.store.read();
    return {
      ...(talkAlive(book.inbox, this.now()) && { inbox: book.inbox }),
      ...(talkAlive(book.talk, this.now()) && { sent: book.talk }),
    };
  }

  /** Nhận hoặc bỏ qua chuyện từ điện thoại. Chỉ lần đầu trả về nội dung. */
  takeTalk(id: unknown): Promise<Talk | undefined> {
    return this.options.store.update((book) => {
      const talk = book.inbox;
      if (!talk || talk.id !== id) return undefined;
      book.talkSeen = { id: talk.id, at: talk.at };
      delete book.inbox;
      return talk;
    });
  }

  // ---- Z tự nhớ ----

  async items(): Promise<Item[]> {
    return tidy((await this.options.store.read()).items, this.now());
  }

  async remember(text: string, kind: Kind): Promise<Item> {
    const item = await this.options.store.update((book) => {
      const next = addItem(book.items, 'desk', this.now(), { text, kind });
      book.items = next.items;
      return next.item;
    });
    void this.sync();
    return item;
  }

  /** rules/memory.md trong thư mục Drive: điều Z được và không được nhớ. */
  async rules(): Promise<string> {
    try {
      const folder = await this.options.folder();
      return folder ? memoryRules(await readFile(path.join(folder, 'rules', 'memory.md'), 'utf8')) : '';
    } catch {
      return '';
    }
  }

  /** Lấy điều liên quan để gửi kèm câu hỏi. Lỗi kho không được chặn việc của AI. */
  async forPrompt(query: string): Promise<Selection> {
    let timer: NodeJS.Timeout | undefined;
    await Promise.race([this.sync(), new Promise<void>((done) => (timer = setTimeout(done, PROMPT_WAIT_MS)))]);
    clearTimeout(timer);
    try {
      return select((await this.options.store.read()).items, query, this.now());
    } catch {
      return { items: [], text: '', overflow: false };
    }
  }

  // ---- Cửa sổ Z Desk ----

  async control(body: Record<string, unknown>): Promise<unknown> {
    const { store } = this.options;
    const now = this.now();
    const edit = async (run: (items: Item[]) => { items: Item[]; item: Item }) => {
      const item = await store.update((book) => {
        const next = run(book.items);
        book.items = next.items;
        return next.item;
      });
      void this.sync();
      return { item: viewItem(item, now) };
    };
    switch (body.op) {
      case 'list': {
        if (body.sync === true) await this.sync();
        const book = await store.read();
        const items = tidy(book.items, now);
        return {
          items: items.filter(isLive).sort((a, b) => Number(b.pin) - Number(a.pin) || b.at - a.at).map((i) => viewItem(i, now)),
          forgotten: items.filter((i) => !isLive(i) && i.text).sort((a, b) => b.at - a.at).map((i) => viewItem(i, now)),
          review: leftover(book).map((i) => viewItem(i, now)),
          max: MAX_LIVE,
          always: { chars: alwaysChars(items, now), max: MAX_ALWAYS },
          drive: { ...(this.linkOther && this.drive.state !== 'other' ? OTHER_PHONE : this.drive), at: book.driveAt || null },
          linkAt: book.linkAt || null,
        };
      }
      case 'search':
        return { ids: search((await store.read()).items, String(body.query ?? ''), now).map((i) => i.id) };
      case 'add':
        return edit((items) => addItem(items, 'desk', now, { text: body.text, kind: body.kind, pin: body.pin }));
      case 'change':
        return edit((items) => changeItem(items, 'desk', now, body.id, readChange(body)));
      case 'review':
        return store.update((book) => {
          const item = book.review.find((i) => i.id === body.id);
          if (!item) throw new MemoryError('Điều này đã được xử lý.');
          if (body.keep === true) book.items = addItem(book.items, 'desk', now, { text: item.text, kind: item.kind }).items;
          book.review = book.review.filter((i) => i !== item);
          return { left: leftover(book).length };
        }).finally(() => void this.sync());
      case 'adopt':
        // Người dùng đã đổi tài khoản Google và muốn ghép kho này với tài khoản mới.
        await store.update((book) => {
          book.space = '';
          book.syncedAt = 0;
        });
        this.phoneStamp = undefined;
        this.written = undefined;
        this.linkOther = false;
        await this.sync();
        return { done: true };
      default:
        throw new MemoryError('Z Desk không có thao tác này.');
    }
  }

  // ---- Điện thoại gọi qua Tailscale (memory.sync) ----

  /**
   * hello: so mã kho và dấu vân tay. list: danh sách mã và phiên bản, từng trang.
   * get: lấy các mục lệch. put: gửi mục của điện thoại sang.
   */
  async remote(p: Record<string, unknown>): Promise<unknown> {
    const bad = (message: string) => new RemoteError('BAD_REQUEST', message);
    const space = p.space;
    if (typeof space !== 'string' || (space !== '' && !SPACE.test(space))) throw bad('params.space không hợp lệ.');
    const { store } = this.options;
    const now = this.now();
    const book = await store.read().catch((error: Error) => {
      throw new RemoteError('COMMAND_FAILED', error.message, 409);
    });
    this.linkOther = !canJoin(book.space, space);
    if (this.linkOther) {
      throw new RemoteError('MEMORY_OTHER', 'PC đang giữ bộ nhớ của tài khoản Google khác.', 409);
    }
    const page = (from: unknown) => {
      const after = typeof from === 'string' ? from : '';
      const rows: [string, string][] = [];
      let size = 0;
      const items = book.items.filter((i) => i.id > after);
      for (const i of items) {
        const row: [string, string] = [i.id, versionOf(i)];
        size += i.id.length + row[1].length + 8;
        if (size > PACKET_BYTES) return { rows, next: rows.at(-1)![0] };
        rows.push(row);
      }
      return { rows, next: null };
    };
    switch (p.op) {
      case 'hello': {
        if (space && absent(book.syncedAt, now)) await this.setAside(now);
        const b = await store.read();
        // Có trường talk nghĩa là Z Desk này biết lệnh talk.
        return { space: b.space, hash: digest(b.items), count: b.items.length, syncedAt: b.syncedAt, talk: { id: talkAlive(b.talk, now) ? b.talk.id : '', got: b.inbox?.id ?? '', seen: b.talkSeen?.id ?? '' } };
      }
      case 'list':
        return page(p.after);
      case 'get': {
        const ids = p.ids;
        if (!Array.isArray(ids) || ids.length > 500 || ids.some((id) => typeof id !== 'string')) throw bad('params.ids không hợp lệ.');
        const want = new Set(ids as string[]);
        const items: Item[] = [];
        let size = 0;
        for (const i of book.items) {
          if (!want.has(i.id)) continue;
          size += Buffer.byteLength(JSON.stringify(i)) + 1;
          if (size > PACKET_BYTES && items.length) break;
          items.push(i);
        }
        return { items };
      }
      case 'put': {
        if (!space) throw bad('Thiếu params.space.');
        const theirSync = p.syncedAt;
        if (typeof theirSync !== 'number' || !Number.isSafeInteger(theirSync) || theirSync < 0) throw bad('params.syncedAt không hợp lệ.');
        let items: Item[];
        try {
          items = parseItems(p.items);
        } catch (error) {
          throw bad((error as Error).message);
        }
        const hash = await store.update((b) => {
          if (!b.space || b.space.startsWith('l-')) b.space = space;
          // Gói này chỉ là một phần kho nên chưa kết luận được mục nào vắng bên điện thoại.
          const merged = mergeAll({ mine: b.items, theirs: items, now, mySync: 0, theirSync });
          b.items = merged.items;
          return digest(b.items);
        });
        void this.sync();
        return { hash };
      }
      case 'talk': {
        // Trao đổi chuyện hai bên đang gửi nhau, kèm mã chuyện mỗi bên đã nhận.
        const reply = await store.update((b) => {
          this.expire(b);
          this.receive(b, parseTalk(p.talk));
          if (typeof p.seen === 'string' && b.talk?.id === p.seen) delete b.talk;
          return { talk: b.talk ?? null };
        });
        void this.sync();
        return reply;
      }
      case 'done': {
        // Điện thoại báo đã ghép xong cả kho: danh sách mã đầy đủ của nó khớp dấu vân tay này.
        if (typeof p.hash !== 'string' || p.hash !== digest(book.items)) return { ok: false };
        await store.update((b) => {
          b.syncedAt = now;
          b.linkAt = now;
          b.review = leftover(b);
        });
        return { ok: true };
      }
      default:
        throw bad('params.op không hợp lệ.');
    }
  }
}

/** Phần được ghi lên Drive, để chỉ ghi khi có gì đổi. */
const markOf = (b: { items: Item[]; talk?: Talk }) => JSON.stringify([b.items, b.talk ?? null]);

/** Mục chờ xem lại mà kho chưa có câu y hệt. */
function leftover(book: MemoryBook): Item[] {
  const texts = new Set(book.items.filter(isLive).map((i) => i.text));
  return book.review.filter((i) => !texts.has(i.text));
}

function readChange(body: Record<string, unknown>): Change {
  const change = body.change;
  if (change === 'edit') return { op: 'edit', text: body.text, kind: body.kind };
  if (change === 'pin' || change === 'on') return { op: change, value: body.value === true };
  if (change === 'pick' && typeof body.index === 'number') return { op: 'pick', index: body.index };
  if (change === 'extend' || change === 'forget' || change === 'restore') return { op: change };
  throw new MemoryError('Z Desk không có thao tác này.');
}

export function viewItem(i: Item, now: number) {
  return {
    id: i.id, kind: i.kind, text: i.text, pin: i.pin, on: i.state === 'on', from: i.from, by: i.by, at: i.at,
    until: i.until, expired: i.state === 'on' && !isActive(i, now), alt: i.alt,
  };
}
