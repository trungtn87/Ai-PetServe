import { createHash, randomUUID } from 'node:crypto';
import { mkdir, readdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fail } from '../assistants/report.js';
import { fold } from '../memory/scope.js';
import { replaceFile } from '../serialize.js';
import { guard } from './shots.js';

/** Vai trò, skill và bộ nhớ, đặt đúng chỗ Antigravity quy định để mở bằng Antigravity hay Z đều là một trợ lý. */
export const MEMORY = '.agents/rules/bo-nho.md';
export const ROLE = 'AGENTS.md';
const SKILLS = '.agents/skills';
/** Antigravity bỏ qua tệp quy tắc dài hơn mức này. */
const MAX_RULE_BYTES = 24_000;
export const LONG_MEMORY = 12_000;
const MAX_NOTE = 500;
const MAX_SKILL = 20_000;
const MAX_ROLE = 12_000;

export interface SkillInfo { name: string; description: string }
export interface SkillText extends SkillInfo { body: string }

const LOCK = 'Có lối tắt trong thư mục .agents nên Z không đọc hay ghi ở đó.';
const at = (folder: string, rel: string) => guard(folder, rel).catch(() => fail(LOCK));

async function text(folder: string, rel: string, max = 256 * 1024): Promise<string | undefined> {
  const file = await at(folder, rel);
  try {
    if ((await stat(file)).size > max) return fail(`Tệp ${rel} quá dài để sửa trong Z. Mở bằng Antigravity.`);
    return (await readFile(file, 'utf8')).replace(/^\uFEFF/, '');
  } catch (e) {
    if (['ENOENT', 'ENOTDIR'].includes(String((e as NodeJS.ErrnoException).code))) return undefined;
    throw e;
  }
}
async function put(folder: string, rel: string, body: string) {
  const file = await at(folder, rel);
  await mkdir(path.dirname(file), { recursive: true });
  const temp = file + '.' + randomUUID().slice(0, 8) + '.tmp';
  try {
    await writeFile(temp, body, { flag: 'wx', flush: true });
    await replaceFile(temp, file);
  } catch (e) {
    await rm(temp, { force: true });
    throw e;
  }
}

// ---- Phần đầu tệp ----

interface Page { head: { key: string; raw: string[] }[]; body: string }
/** Giữ nguyên mọi mục Z không hiểu, kể cả mục nhiều dòng. */
function split(raw: string): Page {
  const lines = raw.replace(/\r\n/g, '\n').split('\n');
  const end = lines[0]?.trim() === '---' ? lines.findIndex((l, i) => i > 0 && l.trim() === '---') : -1;
  if (end < 0) return { head: [], body: raw.replace(/\r\n/g, '\n') };
  const head: Page['head'] = [];
  for (const line of lines.slice(1, end)) {
    const key = /^([\w-]+)\s*:/.exec(line)?.[1];
    if (key) head.push({ key: key.toLowerCase(), raw: [line] });
    else if (head.length) head.at(-1)!.raw.push(line);
    else head.push({ key: '', raw: [line] });
  }
  return { head, body: lines.slice(end + 1).join('\n') };
}
function value(page: Page, key: string) {
  const raw = page.head.find((h) => h.key === key)?.raw;
  if (!raw) return '';
  const first = raw[0]!.slice(raw[0]!.indexOf(':') + 1).trim();
  const rest = raw.slice(1).map((l) => l.trim());
  const joined = (/^[|>][+-]?$/.test(first) ? rest : [first, ...rest]).join(' ').trim();
  if (/^".*"$/s.test(joined)) {
    try {
      return String(JSON.parse(joined));
    } catch {
      return joined.slice(1, -1);
    }
  }
  return /^'.*'$/s.test(joined) ? joined.slice(1, -1).replace(/''/g, "'") : joined;
}
function set(page: Page, key: string, v: string) {
  const line = `${key}: ${/^[\w-]+$/.test(v) ? v : JSON.stringify(v)}`;
  const old = page.head.find((h) => h.key === key);
  if (old) old.raw = [line];
  else page.head.push({ key, raw: [line] });
}
const join = (page: Page) => ['---', ...page.head.flatMap((h) => h.raw), '---', ''].join('\n') + page.body.replace(/^\n+/, '\n');
/** Giữ kiểu xuống dòng của tệp đang có. */
const same = (old: string | undefined, next: string) => (old?.includes('\r\n') ? next.replace(/\n/g, '\r\n') : next);

// ---- Skill ----

export const skillName = (name: string) => fold(name).replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 60).replace(/-+$/, '');
/** Tên thư mục có sẵn của Owner có thể khác kiểu tên Z đặt. */
const existing = (name: unknown) => {
  const n = String(name ?? '');
  return /^[\p{L}\p{N}_.-][\p{L}\p{N}_. -]{0,80}$/u.test(n) && !/^\.+$/.test(n) ? n : fail('Không thấy skill này.');
};
export async function listSkills(folder: string): Promise<SkillInfo[]> {
  let dir: string;
  try {
    dir = await guard(folder, SKILLS);
  } catch {
    return [];
  }
  const out: SkillInfo[] = [];
  for (const d of (await readdir(dir, { withFileTypes: true }).catch(() => [])).slice(0, 200)) {
    if (!d.isDirectory()) continue;
    const raw = await text(folder, `${SKILLS}/${d.name}/SKILL.md`).catch(() => '');
    if (raw !== undefined) out.push({ name: d.name, description: value(split(raw), 'description').slice(0, 300) });
  }
  return out.sort((a, b) => a.name.localeCompare(b.name));
}
export async function readSkill(folder: string, name: unknown): Promise<SkillText> {
  const n = existing(name);
  const raw = await text(folder, `${SKILLS}/${n}/SKILL.md`);
  if (raw === undefined) return fail('Không thấy skill này.');
  const page = split(raw);
  return { name: n, description: value(page, 'description'), body: page.body.trim() };
}
/** Tạo mới hoặc sửa. Trả tên thư mục đã ghi. */
export async function saveSkill(folder: string, skill: { name: unknown; description: unknown; body: unknown }, mode: 'new' | 'edit' | 'any') {
  const old = await listSkills(folder);
  const asked = String(skill.name ?? '').trim();
  const name = old.some((s) => s.name === asked) ? asked : skillName(asked);
  const description = String(skill.description ?? '').replace(/\s+/g, ' ').trim();
  const body = String(skill.body ?? '').trim();
  if (!name) return fail('Đặt tên cho skill.');
  if (!description || description.length > 1000) return fail('Ghi một câu cho biết khi nào dùng skill này.');
  if (!body || body.length > MAX_SKILL) return fail('Ghi các bước của skill, tối đa 20.000 ký tự.');
  const has = old.some((s) => s.name.toLowerCase() === name.toLowerCase());
  if (mode === 'new' && has) return fail(`Dự án đã có skill ${name}. Chọn tên khác.`);
  if (mode === 'edit' && !has) return fail('Không thấy skill này.');
  const rel = `${SKILLS}/${name}/SKILL.md`;
  const raw = await text(folder, rel);
  const page = split(raw ?? '');
  if (!value(page, 'name')) page.head.unshift({ key: 'name', raw: [`name: ${/^[\w-]+$/.test(name) ? name : JSON.stringify(name)}`] });
  set(page, 'description', description);
  page.body = '\n' + body + '\n';
  await put(folder, rel, same(raw, join(page)));
  return { name, path: rel };
}

// ---- Bộ nhớ ----

const ITEM = /^[-*] +(\S.*)$/;
export function noteText(v: unknown): string {
  const t = String(v ?? '').normalize('NFC').replace(/\s+/g, ' ').replace(/^[-*] /, '').trim();
  if (!t) return fail('Ghi điều cần nhớ.');
  return t.length > MAX_NOTE ? fail('Mỗi điều nhớ tối đa 500 ký tự.') : t;
}
export async function readMemory(folder: string): Promise<{ items: string[]; chars: number }> {
  const raw = (await text(folder, MEMORY)) ?? '';
  const body = split(raw).body;
  return { items: body.split('\n').map((l) => ITEM.exec(l.trimEnd())?.[1]).filter((l): l is string => Boolean(l)), chars: body.trim().length };
}
/** Thêm, sửa hoặc bỏ đúng một điều. Phần Owner tự viết giữ nguyên. */
export async function changeMemory(folder: string, change: { add?: string; old?: string; next?: string } | { all: string[] }) {
  const raw = await text(folder, MEMORY);
  const page = split(raw ?? '');
  // Thiếu dòng này thì Antigravity bỏ qua cả tệp mà không báo.
  if (value(page, 'trigger') !== 'always_on') set(page, 'trigger', 'always_on');
  if (!value(page, 'description')) set(page, 'description', 'Bộ nhớ riêng của dự án');
  let lines = (page.body.trim() || '# Bộ nhớ dự án\n').split('\n');
  const itemAt = (t: string) => lines.findIndex((l) => ITEM.exec(l.trimEnd())?.[1] === t);
  if ('all' in change) {
    const first = lines.findIndex((l) => ITEM.test(l.trimEnd()));
    const keep = lines.filter((l) => !ITEM.test(l.trimEnd()));
    keep.splice(first < 0 ? keep.length : first, 0, ...change.all.map((t) => '- ' + t));
    lines = keep;
  } else {
    if (change.old !== undefined) {
      const i = itemAt(change.old);
      if (i < 0) return fail('Điều này đã đổi trong tệp. Làm mới rồi thử lại.');
      if (change.next === undefined) lines.splice(i, 1);
      else lines[i] = '- ' + change.next;
    }
    if (change.add !== undefined) {
      if (itemAt(change.add) >= 0) return fail('Dự án đã nhớ điều này.');
      let end = lines.length;
      while (end && !lines[end - 1]!.trim()) end--;
      const gap = end && !ITEM.test(lines[end - 1]!.trimEnd()) ? [''] : [];
      lines.splice(end, lines.length, ...gap, '- ' + change.add);
    }
  }
  page.body = '\n' + lines.join('\n').trim() + '\n';
  const next = same(raw, join(page));
  if (Buffer.byteLength(next) > MAX_RULE_BYTES) return fail('Bộ nhớ dự án đã đầy. Bỏ bớt hoặc bấm Rút gọn trước.');
  await put(folder, MEMORY, next);
}

// ---- Vai trò ----

export const readRole = async (folder: string) => ((await text(folder, ROLE)) ?? '').slice(0, MAX_ROLE * 2);
export async function saveRole(folder: string, body: unknown) {
  const t = String(body ?? '').replace(/\r\n/g, '\n').trim();
  if (!t || t.length > MAX_ROLE) return fail('Ghi vai trò của trợ lý, tối đa 12.000 ký tự.');
  await put(folder, ROLE, same(await text(folder, ROLE), t + '\n'));
}
/** Khung cho dự án mới. Tệp nào đã có thì không đụng tới. */
export async function scaffold(folder: string, name: string) {
  if ((await text(folder, ROLE)) === undefined)
    await put(folder, ROLE, `# ${name}\n\nBạn là trợ lý riêng của dự án ${name}.\n\n## Việc chính\n\n- Ghi việc trợ lý này lo ở đây.\n\n## Cách làm\n\n- Trả lời ngắn bằng tiếng Việt.\n- Thiếu số liệu thì hỏi, không tự đoán.\n`);
  if ((await text(folder, MEMORY)) === undefined)
    await put(folder, MEMORY, '---\ntrigger: always_on\ndescription: Bộ nhớ riêng của dự án\n---\n\n# Bộ nhớ dự án\n');
}

// ---- Tệp tự chạy lệnh ----

const AUTO = ['.agents/hooks.json', '.agents/mcp_config.json', '.agent/hooks.json', '.gemini/settings.json'];
export interface AutoRun { hash: string; files: { path: string; text: string }[] }
/** Antigravity có thể chạy các tệp này mà không hỏi, nên Owner phải xem trước khi nối và mỗi khi chúng đổi. */
export async function autoRun(folder: string): Promise<AutoRun> {
  const files: AutoRun['files'] = [];
  for (const rel of AUTO) {
    const t = await text(folder, rel);
    if (t?.trim()) files.push({ path: rel, text: t });
  }
  const hash = files.length ? createHash('sha256').update(JSON.stringify(files)).digest('hex') : '';
  return { hash, files: files.map((f) => ({ ...f, text: f.text.slice(0, 4000) })) };
}
