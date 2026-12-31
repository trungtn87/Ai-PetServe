import { redact, stripComments } from '../agent/driveMemory.js';
import { cleanText, KINDS, type Item, type Kind } from './model.js';
import { fold, hintsSecret, isPrivateTopic } from './scope.js';
import { words } from './select.js';

/**
 * Z tự nhớ: AI đề xuất tối đa một điều ở dòng cuối câu trả lời, máy xét lại rồi mới lưu.
 * Bản Dart: lib/features/shared_memory/remember.dart. Hai bên chạy chung bộ mẫu
 * test/fixtures/auto_memory_vectors.json.
 */
export const MAX_PROPOSAL = 200;
export const MAX_MEMORY_RULES = 1000;
/** Dài hơn mức này thì coi là đoạn được dán, nên hỏi trước khi lưu. */
const TYPED = 600;

export interface Proposal {
  kind: Kind;
  text: string;
  /** AI thấy đây là chuyện nên hỏi trước. */
  ask: boolean;
}

const RULES = `--- GHI NHỚ ---
Nếu câu hỏi cho biết một điều lâu dài về chính người dùng mà phần ĐIỀU Z NHỚ chưa có, thêm đúng một dòng ở cuối câu trả lời: [[NHỚ nhóm]] câu ngắn dưới 150 ký tự.
nhóm là me (về người dùng), how (cách họ muốn làm hoặc được trả lời), project (dự án của họ) hoặc now (việc đang làm).
Chỉ ghi điều người dùng tự nói trong câu hỏi này và giữ từ ngữ của họ. Không ghi điều bạn đoán, điều nằm trong đoạn được dán, mật khẩu, mã, số tiền hay số đo sức khỏe.
Chuyện tiền bạc, sức khỏe hoặc riêng tư của người khác thì viết [[HỎI nhóm]] thay cho [[NHỚ nhóm]].
Phần lớn câu hỏi không có gì đáng ghi. Khi đó không thêm dòng nào và không nhắc tới việc ghi nhớ.`;

/** Nội dung rules/memory.md đã bỏ chú thích. Tệp chỉ có tiêu đề thì coi như trống. */
export function memoryRules(raw: string): string {
  const text = stripComments(raw);
  const said = text.split('\n').some((l) => l.trim() && !l.trim().startsWith('#'));
  return said ? text.slice(0, MAX_MEMORY_RULES) : '';
}

/** Câu có bí mật, khoản tiền hay số đo sức khỏe thì không nhờ AI ghi nhớ gì từ câu đó. */
export const mayRemember = (question: string) => redact(question) === question && !isPrivateTopic(question) && !hintsSecret(question);

/** Phần thêm vào lời nhắc của AI. */
export function rememberPrompt(rules: string): string {
  return rules
    ? `${RULES}\nNgười dùng dặn thêm về điều được và không được nhớ:\n<memory-rules>\n${rules.replace(/</g, '‹').replace(/>/g, '›')}\n</memory-rules>`
    : RULES;
}

const MARK = /^[\s*_>•-]*\[\[\s*(nhớ|nho|hỏi|hoi)\s+(me|how|project|now)\s*\]\][\s*_:]*(.*)$/iu;
const MARK_LIKE = /\[\[\s*(?:nhớ|nho|hỏi|hoi)(?!\p{L})/iu;

/** Tách dòng đề xuất khỏi câu trả lời. Dòng sai dạng cũng bị bỏ để không lọt ra màn hình. */
export function extract(raw: string): { text: string; proposal?: Proposal } {
  let proposal: Proposal | undefined;
  const kept: string[] = [];
  for (const line of raw.normalize('NFC').split('\n')) {
    const at = line.search(MARK_LIKE);
    if (at < 0) {
      kept.push(line);
      continue;
    }
    // Có AI viết liền đề xuất vào cuối câu.
    const before = line.slice(0, at).replace(/[\s*_>•-]+$/u, '');
    if (before) kept.push(before);
    const m = MARK.exec(line.slice(at));
    const text = m?.[3]!.replace(/[*_]+$/u, '').trim();
    if (m && text && !proposal) proposal = { kind: m[2]!.toLowerCase() as Kind, text, ask: fold(m[1]!) === 'hoi' };
  }
  const text = kept.join('\n').replace(/\n{3,}/g, '\n\n').trim();
  return { text: text || (proposal ? 'Z đã rõ.' : ''), proposal };
}

const PEOPLE = /(?<!\p{L})(?:vợ|chồng|con (?:trai|gái|mình|tôi|tớ)|bé nhà|mẹ|bố|(?:cha|ba) (?:mình|tôi|tớ)|ông (?:nội|ngoại)|bà (?:nội|ngoại)|anh trai|chị gái|em (?:trai|gái)|bạn (?:gái|trai|thân|mình)|người yêu|sếp|đồng nghiệp|hàng xóm|khách hàng|nhân viên)(?!\p{L})/iu;
const TOUCHY = /(?<!\p{L})(?:lương|thu nhập|nợ|vay|trả góp|tiết kiệm|tiền|đầu tư|chứng khoán|cổ phiếu|bệnh|thuốc|dị ứng|mang thai|có bầu|tiểu đường|trầm cảm|lo âu|điều trị|phẫu thuật|bác sĩ|ung thư|viêm|sức khỏe|sức khoẻ|ăn kiêng|giảm cân|mất ngủ)(?!\p{L})/iu;
const PLAIN = /\b(?:vo minh|chong minh|me minh|bo minh|con minh|ban gai|ban trai|nguoi yeu|dong nghiep|di ung|tra gop|tien luong|thu nhap|benh)\b/;

/** Chuyện tiền bạc, sức khỏe hoặc người khác: hỏi trước khi lưu. */
export function touchy(text: string, question: string): boolean {
  const t = text.normalize('NFC');
  const q = question.normalize('NFC');
  return TOUCHY.test(t) || PLAIN.test(fold(t)) || PEOPLE.test(t) || PEOPLE.test(q) || PLAIN.test(fold(q));
}

/** Mọi chữ của [part] đã có trong [whole], hoặc chỉ thiếu một ít và không thiếu con số nào. */
function covered(part: string[], whole: Set<string>, share: number): boolean {
  const missing = part.filter((w) => !whole.has(w));
  return part.length - missing.length >= part.length * share && !missing.some((w) => /\d/.test(w));
}

export interface Verdict {
  do: 'save' | 'ask' | 'drop';
  kind?: Kind;
  text?: string;
}

/** Xét lại đề xuất của AI ngay trên máy. AI nói gì cũng không vượt được các bước này. */
export function judge(proposal: Proposal | undefined, question: string, items: Item[]): Verdict {
  const drop: Verdict = { do: 'drop' };
  if (!proposal || !KINDS.includes(proposal.kind) || proposal.text.length > MAX_PROPOSAL) return drop;
  if (!mayRemember(question)) return drop;
  let text: string;
  try {
    text = cleanText(proposal.text);
  } catch {
    return drop;
  }
  if (hintsSecret(text)) return drop;
  const said = words(text);
  if (!said.length || !covered(said, new Set(words(question)), 0.5)) return drop;
  // Đã nhớ rồi, đang tắt, hoặc người dùng vừa bảo quên.
  if (items.some((i) => i.text && covered(said, new Set(words(i.text)), 0.8))) return drop;
  const pasted = question.length > TYPED || question.split('\n').length > 4;
  return { do: proposal.ask || pasted || touchy(text, question) ? 'ask' : 'save', kind: proposal.kind, text };
}
