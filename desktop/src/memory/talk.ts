import { redact } from '../agent/driveMemory.js';
import type { Side } from './model.js';
import { carriesSecret, isPrivateTopic } from './scope.js';

/**
 * Tiếp chuyện: vài lượt chat gần nhất được chuyển sang máy kia khi người dùng bấm.
 * Bản Dart: lib/features/shared_memory/talk.dart.
 */
export const TALK_KEEP = 12 * 3_600_000;
export const TALK_TURNS = 3;
export const TALK_CHARS = 1500;

export type Role = 'user' | 'model';
export interface TalkTurn { role: Role; text: string }
export interface Talk {
  id: string;
  from: Side;
  at: number;
  turns: TalkTurn[];
}
/** Một lượt là một câu hỏi và câu trả lời của nó. */
export interface Exchange { question: string; answer: string; at: number; private?: boolean }

const kept = (text: string) => redact(text) === text && !isPrivateTopic(text) && !carriesSecret(text);

/** Chọn các lượt được chuyển. Trống nếu không còn lượt nào hợp. */
export function pickTurns(exchanges: Exchange[], now: number): TalkTurn[] {
  const picked: TalkTurn[] = [];
  let room = TALK_CHARS;
  const usable = exchanges.filter((e) => !e.private && now - e.at <= TALK_KEEP && e.question.trim() && e.answer.trim() && kept(e.question) && kept(e.answer));
  for (const e of usable.slice(-TALK_TURNS).reverse()) {
    const question = e.question.trim();
    let answer = e.answer.trim();
    if (question.length + answer.length > room) {
      // Lượt mới nhất quá dài thì cắt bớt câu trả lời, các lượt cũ hơn thì bỏ.
      if (picked.length || question.length > room - 200) break;
      answer = `${answer.slice(0, room - question.length - 1).trimEnd()}…`;
    }
    room -= question.length + answer.length;
    picked.unshift({ role: 'user', text: question }, { role: 'model', text: answer });
  }
  return picked;
}

/** Đọc gói từ máy kia. Sai dạng thì bỏ qua, không làm hỏng phần Điều Z nhớ. */
export function parseTalk(value: unknown): Talk | undefined {
  const v = value as Record<string, unknown> | null | undefined;
  if (typeof v !== 'object' || v === null || typeof v.id !== 'string' || !/^[A-Za-z0-9_-]{6,40}$/.test(v.id)) return undefined;
  if (v.from !== 'phone' && v.from !== 'desk') return undefined;
  if (typeof v.at !== 'number' || !Number.isSafeInteger(v.at) || v.at < 0) return undefined;
  if (!Array.isArray(v.turns) || !v.turns.length || v.turns.length > TALK_TURNS * 2 || v.turns.length % 2) return undefined;
  const turns: TalkTurn[] = [];
  let chars = 0;
  for (const [n, t] of (v.turns as Record<string, unknown>[]).entries()) {
    const role = n % 2 ? 'model' : 'user';
    if (t?.role !== role || typeof t.text !== 'string' || !t.text.trim()) return undefined;
    chars += t.text.length;
    turns.push({ role, text: t.text });
  }
  return chars <= TALK_CHARS ? { id: v.id, from: v.from, at: v.at, turns } : undefined;
}

export const talkAlive = (t: Talk | undefined, now: number): t is Talk => t !== undefined && now - t.at <= TALK_KEEP && t.at - now < 3_600_000;
