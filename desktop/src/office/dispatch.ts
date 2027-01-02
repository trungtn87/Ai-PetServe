import { createHash } from 'node:crypto';
import { updateOffice, type Office } from './model.js';

type Project = Office['projects'][number];
type Member = Project['members'][number];

const words = (s: string) => s.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '')
  .replaceAll('đ', 'd').replace(/[^\p{L}\p{N}]+/gu, ' ').trim();

// Chỉ dùng tên vai trò và kỹ năng được gắn cho người trong dự án này.
// Không đọc lời dặn, ngữ cảnh, việc cũ, bộ nhớ hay hồ sơ dự án khác.
const phrases: Record<string, string[]> = {
  'viet noi dung': ['viet bai', 'viet caption', 'bai dang', 'bai quang cao', 'bai facebook', 'content', 'kich ban', 'gioi thieu mon'],
  'bien tap': ['sua bai', 'sua loi', 'sua chinh ta', 'rut gon'],
  'cham soc khach hang': ['tra loi khach', 'phan hoi khach', 'khieu nai', 'tu van khach', 'cham soc khach', 'ho tro khach', 'cskh'],
  'lap ke hoach': ['ke hoach', 'lich lam viec', 'xep lich', 'nhac lich', 'nhac toi', 'dat lich'],
  'tom tat': ['tong hop cuoc hop', 'bien ban', 'tom luoc'],
  'tong hop thu chi': ['thu chi', 'chi phi', 'doanh thu', 'loi nhuan', 'cong no', 'doi soat', 'hoa don', 'chi tieu'],
  'dieu phoi': ['tai xe', 'shipper', 'don giao', 'giao don', 'giao hang', 'giao mon', 'giao do an', 'nhan don', 'dieu xe', 'xep tuyen', 'phan don', 'don hang'],
  'marketing': ['quang cao', 'khuyen mai', 'chien dich', 'truyen thong'],
};

function choose(project: Project, skills: Office['skills'], body: string): Member | undefined {
  const content = ' ' + words(body) + ' ';
  const matches = project.members.filter(person => {
    const labels = [person.role, ...skills.filter(s => person.skills.includes(s.id)).map(s => s.name)];
    return labels.map(words).some(label => [label, ...(phrases[label] ?? [])]
      .some(term => term.length >= 3 && content.includes(' ' + term + ' ')));
  });
  return matches.length === 1 ? matches[0] : undefined;
}

const plain = (s: string) => s.normalize('NFC').trim().replace(/^@/, '');

// "Linh viết bài": tên đứng đầu câu, đúng cả dấu và chữ hoa, thì giao cho Linh.
function leading(project: Project, text: string): Member | undefined {
  const line = plain(text);
  const found = project.members
    .filter(m => plain(m.name) && line.startsWith(plain(m.name)) && /^[\s,]+\S/u.test(line.slice(plain(m.name).length)))
    .sort((a, b) => plain(b.name).length - plain(a.name).length);
  const first = found[0];
  return first && found.filter(m => plain(m.name) === plain(first.name)).length === 1 ? first : undefined;
}

// "Viết bài: giới thiệu món mới" mở đầu bằng việc, không phải tên người. Một chữ
// đứng riêng hoặc tên có ở dự án khác thì vẫn coi là tên để không giao nhầm.
function isName(data: Office, name: string) {
  return name.startsWith('@') || !/\s/.test(name) ||
    data.projects.some(p => p.members.some(m => words(m.name) === words(name)));
}

export interface IncomingTask {
  projectId: string;
  botId: number;
  chat: number;
  message: number;
  body: string;
}

// Cùng một tin luôn có cùng UUID v8, kể cả khi PC dừng sau khi ghi sổ
// nhưng trước khi bot xác nhận offset. Sổ v1 không cần thêm trường.
function taskId(input: IncomingTask) {
  const raw = createHash('sha256').update(JSON.stringify(['telegram', input.botId, input.chat, input.message])).digest('hex');
  return [raw.slice(0, 8), raw.slice(8, 12), '8' + raw.slice(13, 16), '8' + raw.slice(17, 20), raw.slice(20, 32)].join('-');
}

export function dispatch(data: Office, input: IncomingTask) {
  const project = data.projects.find(p => p.id === input.projectId);
  if (!project) return { error: 'Dự án không còn trong sổ. Kiểm tra lại trên PC.' };
  const id = taskId(input);
  if (project.tasks.some(t => t.id === id)) return { duplicate: true };
  const text = input.body.trim();
  if (!text || text.length > 4000) return { error: 'Dùng /giao nội dung hoặc /giao Tên: nội dung, tối đa 4.000 ký tự.' };
  const explicit = /^([^:\n]{1,80}):(?!\/\/|\d)([\s\S]*)$/u.exec(text);
  let member: Member | undefined;
  let body = text;
  if (explicit) {
    const name = explicit[1]!.trim().replace(/^@/, '').normalize('NFC').toLowerCase();
    member = project.members.find(m => m.name.normalize('NFC').toLowerCase() === name);
    if (!member) {
      const matches = project.members.filter(m => words(m.name) && words(m.name) === words(name));
      if (matches.length === 1) member = matches[0];
    }
    if (member) {
      body = explicit[2]!.trim();
      if (!body) return { error: 'Cần thêm nội dung sau tên người nhận.' };
    } else if (isName(data, explicit[1]!.trim())) {
      return { error: 'Chưa xác định được người nhận. Kiểm tra tên nhân viên trong dự án rồi gửi lại.' };
    }
  }
  member ??= leading(project, body) ?? choose(project, data.skills, body);

  const title = body.replace(/\s+/gu, ' ').slice(0, 80).replace(/[\uD800-\uDBFF]$/, '').trim();
  updateOffice(data, {
    kind: 'task', projectId: project.id, title, detail: body, revision: data.revision,
    memberId: member?.id ?? null, status: 'todo',
  }, id);
  return { created: true, member: member?.name };
}
