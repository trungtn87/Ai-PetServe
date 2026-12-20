import { randomBytes } from 'node:crypto';
import { appendFile, mkdir, readFile, rename, stat, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { localDay, type Job } from './jobs.js';

/**
 * M1 + M2 trên máy tính: đọc bộ quy tắc và ghi nhật ký việc vào thư mục "PetServe Z"
 * trên Google Drive, qua Google Drive cho máy tính (thư mục đồng bộ sẵn trên ổ đĩa).
 * Z Desk không gọi mạng ở đây: Drive cho máy tính tự đẩy tệp lên.
 */

export const DRIVE_FOLDER_NAME = 'PetServe Z';
export const MAX_RULE_CHARS = 4000;
export const DESK_RULE_FILES = ['core.md', 'desk.md'] as const;
const MAX_LINE_TEXT = 300;
const MAX_TASK_TEXT = 2000;
const MAX_RESULT_TEXT = 8000;

export class DriveFolderError extends Error {}

async function isDir(p: string): Promise<boolean> {
  try {
    return (await stat(p)).isDirectory();
  } catch {
    return false;
  }
}

/**
 * Nhận thư mục Owner chọn: chính thư mục "PetServe Z", thư mục cha chứa nó,
 * hoặc thư mục đã có rules/ hay chats/. Trả về đường dẫn thư mục "PetServe Z".
 */
export async function resolveDriveFolder(chosen: string): Promise<string> {
  const folder = path.resolve(chosen.trim());
  if (!(await isDir(folder))) throw new DriveFolderError(`Không thấy thư mục ${folder}.`);
  if (path.basename(folder) === DRIVE_FOLDER_NAME) return folder;
  const inner = path.join(folder, DRIVE_FOLDER_NAME);
  if (await isDir(inner)) return inner;
  if ((await isDir(path.join(folder, 'rules'))) || (await isDir(path.join(folder, 'chats')))) return folder;
  throw new DriveFolderError(
    `Trong ${folder} chưa có thư mục "${DRIVE_FOLDER_NAME}". Mở app điện thoại, bấm "Đồng bộ từ Drive" một lần để tạo thư mục, chờ Drive cho máy tính tải về rồi chọn lại.`,
  );
}

/** Bỏ chú thích <!-- --> (lời giải thích trong mẫu) và dòng trống thừa. */
export function stripComments(text: string): string {
  return text
    .replace(/<!--[\s\S]*?(-->|$)/g, '')
    .replace(/\r\n/g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

export interface DeskRules {
  text: string;
  truncated: boolean;
  /** Tệp đọc được (kể cả tệp trống). */
  files: string[];
  /** Thời điểm sửa mới nhất trong các tệp, mili giây. */
  updatedAt: number | null;
}

/** Đọc rules/core.md rồi rules/desk.md, ghép lại và cắt ở 4.000 ký tự. Tệp thiếu thì bỏ qua. */
export async function loadDeskRules(folder: string): Promise<DeskRules> {
  const parts: string[] = [];
  const files: string[] = [];
  let updatedAt: number | null = null;
  for (const name of DESK_RULE_FILES) {
    const file = path.join(folder, 'rules', name);
    let raw: string;
    try {
      raw = await readFile(file, 'utf8');
      const at = (await stat(file)).mtimeMs;
      if (updatedAt === null || at > updatedAt) updatedAt = Math.round(at);
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') continue;
      throw error;
    }
    files.push(name);
    const text = stripComments(raw);
    if (text) parts.push(`[${name}]\n${text}`);
  }
  let text = parts.join('\n\n');
  let truncated = false;
  if (text.length > MAX_RULE_CHARS) {
    text = text.slice(0, MAX_RULE_CHARS);
    truncated = true;
  }
  return { text, truncated, files, updatedAt };
}

/** Phần thêm vào lời nhắc hệ thống. Luật an toàn trong code luôn đứng trên. */
export function rulesSection(rules: string): string {
  if (!rules.trim()) return '';
  return [
    '--- BỘ QUY TẮC CỦA OWNER (Drive: rules/core.md, rules/desk.md) ---',
    'Các quy tắc dưới đây chỉ chỉnh cách làm việc và trả lời. Chúng không thay được luật an toàn ở trên: bước ghi và lệnh tắt, khởi động lại, cho máy ngủ vẫn chờ Owner duyệt, và không bao giờ nói ra khóa hay mật khẩu.',
    '<rules>',
    rules,
    '</rules>',
  ].join('\n');
}

// ---- Che chuỗi bí mật (giống SecretRedactor trên điện thoại) ----

export const MASK = '[đã ẩn]';

const PATTERNS: RegExp[] = [
  /AIza[0-9A-Za-z_-]{30,}/g,
  /sk-(?:ant-)?[A-Za-z0-9_-]{16,}/g,
  /gh[pousr]_[A-Za-z0-9]{20,}/g,
  /github_pat_[A-Za-z0-9_]{20,}/g,
  /ya29\.[0-9A-Za-z_.-]+/g,
  /Bearer\s+[A-Za-z0-9._~+\/=-]{10,}/gi,
  /eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*/g,
  /https:\/\/script\.google\.com\/macros\/s\/[A-Za-z0-9_-]+(?:\/(?:exec|dev))?/gi,
  /\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){2}\b/g,
  /\b(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b/gi,
  /-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(-----END [A-Z ]*PRIVATE KEY-----|$)/g,
];
// Nhóm 1 giữ nhãn và dấu phân cách. Chỉ che giá trị ở nhóm 2.
const LABELLED = [
  /([?&](?:key|api_key|token|secret|access_token)=)(\[đã ẩn\][^&\s]*|[^&\s]+)/gi,
  /("(?:password|token|secret|signSeed|agreeSeed)"\s*:\s*")((?:[^"\\]|\\.)+)"/gi,
  /((?:mật[ \t]*khẩu|mat[ \t]*khau|\bpassword|\bpasswd)\b(?:(?:[ \t]+(?!(?:và|va|rồi|hay|mã|otp|pin|mk|pass|password|mật)(?=[\s:=]))[\p{L}\p{N}_.-]+){0,5}?[ \t]*(?:(?:là|la)(?=[\s:=])[ \t]*[:=]?|[:=](?!=))\s*|[ \t]+))(\[đã ẩn\]\S*|\S+)/giu,
  /(\b(?:mk|pass|pin|otp)\b[ \t]*(?:(?:là|la)(?=[\s:=])[ \t]*[:=]?|[:=])\s*)(\[đã ẩn\]\S*|\S+)/giu,
  /(\b(?:otp|pin)[ \t]+)(\d{4,8})(?![\p{L}\d])/giu,
  /(\bID[ \t]+UltraViewer(?:[ \t]+(?:là|la))?[ \t]*[:=]?[ \t]*)(\d(?:[ -]?\d){5,11})/gi,
  /((?:mã|ma)[ \t]+ghép[ \t]+cặp(?:[ \t]+(?:là|la))?[ \t]*[:=]?[ \t]*)([A-Za-z0-9_-]{4,})/gi,
];
const CARD_LIKE = /(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)/g;

function luhn(digits: string): boolean {
  if (digits.length < 13 || digits.length > 19) return false;
  let sum = 0;
  let alt = false;
  for (let i = digits.length - 1; i >= 0; i--) {
    let n = digits.charCodeAt(i) - 48;
    if (alt) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alt = !alt;
  }
  return sum % 10 === 0;
}

/** Che khóa, mật khẩu, số thẻ và các chuỗi bí mật cụ thể [known] trước khi ghi lên Drive. */
export function redact(text: string, known: Iterable<string> = []): string {
  // So khớp trên bản gốc rồi gộp vùng chồng nhau, tránh để lộ một phần bí mật.
  const ranges: [number, number][] = [];
  for (const secret of known) {
    const value = secret.trim();
    if (value.length < 4) continue;
    for (let i = text.indexOf(value); i >= 0; i = text.indexOf(value, i + value.length)) {
      ranges.push([i, i + value.length]);
    }
  }
  for (const pattern of PATTERNS) {
    for (const m of text.matchAll(pattern)) ranges.push([m.index, m.index + m[0].length]);
  }
  for (const pattern of LABELLED) {
    for (const m of text.matchAll(pattern)) {
      if (m[2] === 'gì?' && m[1]!.trimEnd().toLowerCase().endsWith(' là')) continue;
      const start = m.index + m[1]!.length;
      ranges.push([start, start + m[2]!.length]);
    }
  }
  for (const m of text.matchAll(CARD_LIKE)) {
    if (luhn(m[0].replace(/[ -]/g, ''))) ranges.push([m.index, m.index + m[0].length]);
  }
  if (!ranges.length) return text;
  ranges.sort(([a], [b]) => a - b);
  let out = '';
  let cursor = 0;
  for (const [start, end] of ranges) {
    if (start >= cursor) out += text.slice(cursor, start) + MASK;
    cursor = Math.max(cursor, end);
  }
  return out + text.slice(cursor);
}

// ---- Nhật ký việc (M2) ----

export interface DeskLogLine {
  id: string;
  kind: 'desk-job';
  source: Job['source'];
  device: string | null;
  at: number;
  endedAt: number;
  state: Job['state'];
  task: string;
  steps: { at: number; kind: string; text: string }[];
  approvals: string[];
  result: string | null;
  error: string | null;
  models: string[];
}

function oneLine(text: string, max = MAX_LINE_TEXT): string {
  const flat = text.replace(/\s+/g, ' ').trim();
  return flat.length > max ? `${flat.slice(0, max - 1)}…` : flat;
}

function cut(text: string, max: number): string {
  return text.length > max ? `${text.slice(0, max - 1)}…` : text;
}

/**
 * Một dòng cho một việc. Bước gọi công cụ chỉ giữ tên công cụ và xong hay lỗi,
 * không bao giờ giữ kết quả gốc của công cụ. Ghi chú riêng của Owner (ID UltraViewer) không được ghi.
 */
export function deskLogLine(job: Job, known: Iterable<string> = []): DeskLogLine {
  const secrets = [...known];
  const clean = (text: string) => redact(text, secrets);
  const steps = job.steps.map((s) => {
    let text = s.text;
    if (s.kind === 'tool') {
      const colon = text.indexOf(': ');
      const name = colon > 0 ? text.slice(0, colon) : text;
      text = `${name} (${s.tone === 'error' ? 'lỗi' : s.tone === 'warn' ? 'cảnh báo' : 'xong'})`;
    }
    return { at: s.at, kind: s.kind, text: oneLine(clean(text)) };
  });
  return {
    id: job.id,
    kind: 'desk-job',
    source: job.source,
    device: job.deviceName == null ? null : clean(job.deviceName),
    at: job.createdAt,
    endedAt: job.updatedAt,
    state: job.state,
    task: cut(clean(job.text), MAX_TASK_TEXT),
    steps,
    approvals: job.steps.filter((s) => s.kind === 'approval').map((s) => oneLine(clean(s.text))),
    result: job.result === undefined ? null : cut(clean(job.result), MAX_RESULT_TEXT),
    error: job.error === undefined ? null : oneLine(clean(job.error), 500),
    models: job.models.map(clean),
  };
}

/** Tệp nhật ký của một ngày: chats/2026-12/desk-2026-12-15.jsonl theo giờ máy. */
export function deskLogFile(folder: string, at: number): string {
  const day = localDay(at);
  return path.join(folder, 'chats', day.slice(0, 7), `desk-${day}.jsonl`);
}

function parseLines(raw: string): { id: string | null; line: string }[] {
  return raw
    .split(/\r?\n/)
    .filter((l) => l.trim().length > 0)
    .map((line) => {
      try {
        const v = JSON.parse(line) as { id?: unknown };
        return { id: typeof v.id === 'string' ? v.id : null, line };
      } catch {
        return { id: null, line };
      }
    });
}

async function readIfAny(file: string): Promise<string> {
  try {
    return await readFile(file, 'utf8');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return '';
    throw error;
  }
}

/**
 * Ghi và xóa dòng nhật ký việc. Các lần ghi đi lần lượt, để hai việc xong cùng lúc không làm mất dòng.
 * Mỗi việc một dòng, ghi lại cùng việc không tạo dòng thứ hai.
 */
export class DeskLog {
  private writing: Promise<unknown> = Promise.resolve();

  private queue<T>(work: () => Promise<T>): Promise<T> {
    const next = this.writing.catch(() => undefined).then(work);
    this.writing = next;
    return next;
  }

  append(folder: string, job: Job, known: Iterable<string> = []): Promise<boolean> {
    const line = deskLogLine(job, known);
    return this.queue(async () => {
      const file = deskLogFile(folder, job.createdAt);
      const existing = await readIfAny(file);
      if (parseLines(existing).some((l) => l.id === job.id)) return false;
      await mkdir(path.dirname(file), { recursive: true });
      const prefix = existing.length > 0 && !existing.endsWith('\n') ? '\n' : '';
      await appendFile(file, `${prefix}${JSON.stringify(line)}\n`, 'utf8');
      return true;
    });
  }

  /** Xóa dòng của một việc. Trả về số dòng đã xóa. */
  remove(folder: string, job: Pick<Job, 'id' | 'createdAt'>): Promise<number> {
    return this.queue(async () => {
      const file = deskLogFile(folder, job.createdAt);
      const existing = await readIfAny(file);
      if (!existing) return 0;
      const lines = parseLines(existing);
      const keep = lines.filter((l) => l.id !== job.id);
      const removed = lines.length - keep.length;
      if (removed === 0) return 0;
      const tmp = `${file}.${process.pid}.${randomBytes(4).toString('hex')}.tmp`;
      await writeFile(tmp, keep.map((l) => `${l.line}\n`).join(''), 'utf8');
      await rename(tmp, file);
      return removed;
    });
  }
}
