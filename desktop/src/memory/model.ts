import { createHash, randomBytes } from 'node:crypto';
import { redact } from '../agent/driveMemory.js';
import { refusal } from './scope.js';

/**
 * Bộ nhớ chung giữa điện thoại và PC. Bản Dart ở lib/features/shared_memory/model.dart phải ghép ra
 * kết quả giống hệt: hai bên chạy chung bộ mẫu test/fixtures/shared_memory_vectors.json.
 */
export type Side = 'phone' | 'desk';
export const KINDS = ['me', 'how', 'project', 'now'] as const;
export type Kind = (typeof KINDS)[number];
export type State = 'on' | 'off' | 'gone';

export interface Item {
  id: string;
  /** Tăng 1 mỗi lần lấy lại mục đã quên. */
  gen: number;
  /** Số lần sửa trên từng máy. Tổng hai số là "rev"; so từng số để biết hai bên có cùng sửa không. */
  p: number;
  d: number;
  at: number;
  /** Máy sửa lần cuối. */
  by: Side;
  /** Máy ghi mục này lần đầu. */
  from: Side;
  kind: Kind;
  text: string;
  pin: boolean;
  state: State;
  /** Chỉ dùng cho "đang làm": hết hạn thì không gửi AI nữa. */
  until: number | null;
  /** Chữ của bản thua khi hai máy cùng sửa. Có thì hiện "Có 2 bản". */
  alt: string[];
}

export const DAY = 24 * 3_600_000;
export const MAX_TEXT = 300;
export const MAX_LIVE = 300;
export const MAX_ALT = 3;
export const NOW_DAYS = 14;
export const KEEP_TEXT_DAYS = 7;
export const KEEP_ID_DAYS = 180;
export const MAX_FILE_BYTES = 512 * 1024;

export class MemoryError extends Error {
  readonly status = 409;
}

export const newItemId = () => randomBytes(9).toString('base64url');
export const versionOf = (i: Item) => `${i.gen}.${i.p}.${i.d}`;

export function parseItem(value: unknown): Item {
  const v = value as Record<string, unknown>;
  const count = (n: unknown): n is number => typeof n === 'number' && Number.isSafeInteger(n) && n >= 0;
  const side = (s: unknown): s is Side => s === 'phone' || s === 'desk';
  if (
    typeof v !== 'object' || v === null || Array.isArray(v) ||
    typeof v.id !== 'string' || !/^[A-Za-z0-9_-]{6,40}$/.test(v.id) ||
    !count(v.gen) || !count(v.p) || !count(v.d) || !count(v.at) ||
    !side(v.by) || !side(v.from) ||
    !KINDS.includes(v.kind as Kind) ||
    typeof v.text !== 'string' || v.text.length > MAX_TEXT ||
    typeof v.pin !== 'boolean' ||
    (v.state !== 'on' && v.state !== 'off' && v.state !== 'gone') ||
    (v.until !== null && !count(v.until)) ||
    !Array.isArray(v.alt) || v.alt.length > MAX_ALT || v.alt.some((a) => typeof a !== 'string' || a.length > MAX_TEXT) ||
    (v.text === '' && v.state !== 'gone')
  ) {
    throw new MemoryError('Bộ nhớ có mục sai dạng.');
  }
  return {
    id: v.id, gen: v.gen, p: v.p, d: v.d, at: v.at, by: v.by, from: v.from, kind: v.kind as Kind,
    text: v.text, pin: v.pin, state: v.state, until: v.until as number | null, alt: [...(v.alt as string[])],
  };
}

export function parseItems(value: unknown): Item[] {
  if (!Array.isArray(value)) throw new MemoryError('Bộ nhớ sai dạng.');
  const items = value.map(parseItem);
  if (new Set(items.map((i) => i.id)).size !== items.length) throw new MemoryError('Bộ nhớ có mục trùng mã.');
  return items;
}

/** Ghép hai bản của cùng một mục. Đổi chỗ hai bên vẫn ra một kết quả. */
export function mergeItem(a: Item, b: Item): Item {
  if (a.gen !== b.gen) return a.gen > b.gen ? a : b;
  if (a.p === b.p && a.d === b.d) {
    if (a.text === b.text) return a.alt.length <= b.alt.length ? a : b;
    // Một bên đã xóa chữ của mục quên từ lâu.
    if (!a.text || !b.text) return a.text ? b : a;
    return join(a, b, a.p, a.d);
  }
  if (a.p >= b.p && a.d >= b.d) return a;
  if (b.p >= a.p && b.d >= a.d) return b;
  // Hai máy cùng sửa khi chưa kịp khớp.
  const p = Math.max(a.p, b.p);
  const d = Math.max(a.d, b.d);
  if (a.state === 'gone' || b.state === 'gone') {
    const both = a.state === b.state;
    const gone = both ? (later(a, b) ? a : b) : a.state === 'gone' ? a : b;
    return { ...gone, p, d };
  }
  return join(a, b, p, d);
}

function join(a: Item, b: Item, p: number, d: number): Item {
  const [win, lose] = later(a, b) ? [a, b] : [b, a];
  const alt: string[] = [];
  for (const text of [lose.text, ...win.alt, ...lose.alt]) {
    if (text !== win.text && !alt.includes(text)) alt.push(text);
  }
  return { ...win, p, d, alt: alt.slice(0, MAX_ALT) };
}

const later = (a: Item, b: Item) => (a.at !== b.at ? a.at > b.at : a.by !== b.by ? a.by > b.by : a.text >= b.text);

export interface MergeInput {
  mine: Item[];
  theirs: Item[];
  now: number;
  /** Lần gần nhất mỗi bên đọc được bản của bên kia, 0 nếu chưa lần nào. */
  mySync: number;
  theirSync: number;
}

export interface MergeResult {
  items: Item[];
  /** Mục riêng của máy này sau hơn 180 ngày vắng: để người dùng xem lại, không tự đưa vào. */
  review: Item[];
}

export const absent = (at: number, now: number) => at > 0 && now - at > KEEP_ID_DAYS * DAY;

export function mergeAll({ mine, theirs, now, mySync, theirSync }: MergeInput): MergeResult {
  const other = new Map(theirs.map((i) => [i.id, i]));
  const items: Item[] = [];
  const review: Item[] = [];
  const iWasAway = absent(mySync, now);
  for (const item of mine) {
    const match = other.get(item.id);
    other.delete(item.id);
    if (match) items.push(mergeItem(item, match));
    else if (!iWasAway) items.push(item);
    else if (item.state !== 'gone') review.push(item);
  }
  if (iWasAway || !absent(theirSync, now)) items.push(...other.values());
  return { items: tidy(items, now), review };
}

/** Xóa chữ của mục đã quên quá 7 ngày, bỏ hẳn sau 180 ngày. */
export function tidy(items: Item[], now: number): Item[] {
  return items
    .filter((i) => i.state !== 'gone' || now - i.at <= KEEP_ID_DAYS * DAY)
    .map((i) => (i.state === 'gone' && now - i.at > KEEP_TEXT_DAYS * DAY && (i.text || i.alt.length) ? { ...i, text: '', alt: [] } : i))
    .sort((a, b) => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
}

/** Dấu vân tay của cả kho: hai máy giống nhau thì không cần gửi gì thêm. */
export function digest(items: Item[]): string {
  const lines = items.map((i) => `${i.id}:${versionOf(i)}`).sort();
  return createHash('sha256').update(lines.join('\n')).digest('hex').slice(0, 32);
}

export const isLive = (i: Item) => i.state !== 'gone';
/** Mục AI được dùng: đang bật và chưa hết hạn. */
export const isActive = (i: Item, now: number) => i.state === 'on' && (i.until === null || i.until > now);

// ---- Việc người dùng làm ----

export function cleanText(value: unknown): string {
  const text = typeof value === 'string' ? value.replace(/\s+/g, ' ').trim() : '';
  if (!text) throw new MemoryError('Viết điều cần nhớ trước.');
  if (text.length > MAX_TEXT) throw new MemoryError(`Mỗi điều tối đa ${MAX_TEXT} ký tự. Tách ra thành nhiều điều ngắn.`);
  if (redact(text) !== text) throw new MemoryError('Câu này có mật khẩu, mã hoặc khóa nên Z không lưu.');
  const reason = refusal(text);
  if (reason) throw new MemoryError(reason);
  return text;
}

export function kindOf(value: unknown): Kind {
  if (!KINDS.includes(value as Kind)) throw new MemoryError('Chọn một nhóm.');
  return value as Kind;
}

function touch(item: Item, side: Side, now: number, change: Partial<Item>): Item {
  const count = side === 'phone' ? { p: item.p + 1 } : { d: item.d + 1 };
  return { ...item, ...change, ...count, by: side, at: Math.max(now, item.at + 1) };
}

export function addItem(items: Item[], side: Side, now: number, input: { text: unknown; kind: unknown; pin?: unknown }): { items: Item[]; item: Item } {
  const text = cleanText(input.text);
  const kind = kindOf(input.kind);
  const same = items.find((i) => i.state === 'on' && i.text.toLowerCase() === text.toLowerCase());
  if (same) return { items, item: same };
  if (items.filter(isLive).length >= MAX_LIVE) throw new MemoryError(`Đã đủ ${MAX_LIVE} điều. Quên bớt điều cũ rồi thêm.`);
  const item: Item = {
    id: newItemId(), gen: 0, p: side === 'phone' ? 1 : 0, d: side === 'desk' ? 1 : 0, at: now, by: side, from: side,
    kind, text, pin: false, state: 'on', until: kind === 'now' ? now + NOW_DAYS * DAY : null, alt: [],
  };
  if (input.pin === true) item.pin = true;
  const next = tidy([...items, item], now);
  if (item.pin) checkPins(next, now);
  return { items: next, item };
}

export type Change =
  | { op: 'edit'; text?: unknown; kind?: unknown }
  | { op: 'pin' | 'on' ; value: boolean }
  | { op: 'pick'; index: number }
  | { op: 'extend' | 'forget' | 'restore' };

export function changeItem(items: Item[], side: Side, now: number, id: unknown, change: Change): { items: Item[]; item: Item } {
  const old = items.find((i) => i.id === id);
  if (!old) throw new MemoryError('Điều này không còn nữa. Mở lại danh sách.');
  if (old.state === 'gone' && change.op !== 'restore') throw new MemoryError('Điều này đã được quên. Lấy lại trước khi sửa.');
  let item: Item;
  switch (change.op) {
    case 'edit': {
      const kind = change.kind === undefined ? old.kind : kindOf(change.kind);
      const text = change.text === undefined ? old.text : cleanText(change.text);
      const until = kind !== 'now' ? null : old.kind === 'now' && old.until ? old.until : now + NOW_DAYS * DAY;
      item = touch(old, side, now, { kind, text, until, alt: change.text === undefined ? old.alt : [] });
      break;
    }
    case 'pin':
      item = touch(old, side, now, { pin: change.value });
      break;
    case 'on':
      item = touch(old, side, now, { state: change.value ? 'on' : 'off' });
      break;
    case 'pick': {
      const text = change.index < 0 ? old.text : old.alt[change.index];
      if (text === undefined) throw new MemoryError('Hai bản đã đổi. Mở lại để chọn.');
      item = touch(old, side, now, { text, alt: [] });
      break;
    }
    case 'extend':
      if (old.kind !== 'now') throw new MemoryError('Chỉ điều đang làm mới có hạn.');
      item = touch(old, side, now, { until: now + NOW_DAYS * DAY });
      break;
    case 'forget':
      item = touch(old, side, now, { state: 'gone', pin: false });
      break;
    case 'restore':
      if (old.state !== 'gone' || !old.text) throw new MemoryError('Đã quá 7 ngày nên không lấy lại được.');
      item = { ...touch(old, side, now, { state: 'on' }), gen: old.gen + 1 };
      if (item.kind === 'now') item.until = now + NOW_DAYS * DAY;
      break;
  }
  const next = tidy(items.map((i) => (i.id === id ? item : i)), now);
  if (change.op === 'restore' && next.filter(isLive).length > MAX_LIVE) throw new MemoryError(`Đã đủ ${MAX_LIVE} điều. Quên bớt điều cũ rồi thử lại.`);
  if ((change.op === 'pin' && change.value) || (change.op === 'edit' && item.pin)) checkPins(next, now);
  return { items: next, item };
}

export const MAX_ALWAYS = 1000;
/** Điều ghim và điều về bạn luôn được gửi kèm. */
export const always = (i: Item) => i.pin || i.kind === 'me';
export const alwaysChars = (items: Item[], now: number) =>
  items.filter((i) => isActive(i, now) && always(i)).reduce((n, i) => n + i.text.length + 3, 0);

function checkPins(items: Item[], now: number) {
  if (alwaysChars(items, now) > MAX_ALWAYS) throw new MemoryError(`Điều ghim và điều về bạn đã quá ${MAX_ALWAYS} ký tự. Bỏ ghim bớt trước.`);
}
