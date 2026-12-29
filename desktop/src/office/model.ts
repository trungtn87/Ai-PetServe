import { z } from 'zod';

const id = z.uuid();
const title = z.string().trim().min(1).max(80);
const text = z.string().trim().max(4000);
const projectFields = {
  name: title, icon: z.enum(['sea', 'ship', 'personal', 'folder']), context: text,
};
const skillFields = { name: title, instructions: text.min(1) };
const memberFields = {
  name: title, role: title, instructions: text, skills: z.array(id).max(50),
};
const taskFields = {
  title, detail: text, memberId: id.nullable(), status: z.enum(['todo', 'doing', 'review', 'done']),
};
const noteFields = { title, body: text.min(1) };

const project = z.strictObject({
  id, ...projectFields,
  members: z.array(z.strictObject({ id, ...memberFields })),
  tasks: z.array(z.strictObject({ id, ...taskFields })),
  notes: z.array(z.strictObject({ id, ...noteFields })),
});
export const officeSchema = z.strictObject({
  version: z.literal(1), revision: z.int().nonnegative(),
  skills: z.array(z.strictObject({ id, ...skillFields })),
  projects: z.array(project),
});
export type Office = z.infer<typeof officeSchema>;
type Project = z.infer<typeof project>;
export class OfficeError extends Error {}

const starter = z.strictObject({ name: title, context: text.optional() });
const starters = z.tuple([starter, starter, starter]).refine(
  items => new Set(items.map(s => normalize(s.name))).size === items.length,
);

function normalize(name: string) {
  return name.normalize('NFC').toLowerCase();
}

// Chỉ tạo mẫu trên lần khởi tạo sổ đầu tiên. Không suy ra dự án từ tin nhắn.
export function newOffice(seed: unknown = [{ name: 'Hải sản' }, { name: 'Giao đồ ăn' }, { name: 'Cá nhân' }]): Office {
  const [sea, ship, personal] = starters.parse(seed);
  const skills: Office['skills'] = [];
  function skill(name: string, instructions: string) {
    const item = { id: crypto.randomUUID(), name, instructions };
    skills.push(item);
    return item.id;
  }
  const writing = skill('Viết nội dung', 'Viết theo giọng của dự án. Mở bằng lợi ích cụ thể và kết thúc bằng một lời mời.');
  const care = skill('Chăm sóc khách hàng', 'Xác nhận nhu cầu và đề xuất bước tiếp theo. Chỉ dùng giá và chính sách đã có.');
  const plan = skill('Lập kế hoạch', 'Chia việc theo ưu tiên, người phụ trách và thời hạn. Đánh dấu những điểm cần hỏi.');
  const finance = skill('Tổng hợp thu chi', 'Tách thu và chi, ghi rõ thời gian và đơn vị. Hỏi lại nếu thiếu số liệu.');
  const summary = skill('Tóm tắt', 'Giữ các quyết định quan trọng và liệt kê việc cần làm tiếp theo.');
  const edit = skill('Biên tập', 'Rút gọn, sửa chính tả, giữ nguyên số liệu và đánh dấu chỗ thiếu nguồn.');

  function member(name: string, role: string, ...skills: string[]) {
    return { id: crypto.randomUUID(), name, role, skills, instructions: '' };
  }
  function team(item: z.infer<typeof starter>, icon: Project['icon'], context: string, members: Project['members']): Project {
    return { id: crypto.randomUUID(), name: item.name, icon, context: item.context ?? context, members, tasks: [], notes: [] };
  }
  return { version: 1, revision: 0, skills, projects: [
    team(sea, 'sea', 'Kinh doanh hải sản và làm nội dung về món ăn.', [
      member('Mai', 'Nội dung', writing, edit), member('Linh', 'Chăm sóc khách hàng', care), member('Quân', 'Kế toán', finance),
    ]),
    team(ship, 'ship', 'Giao đồ ăn tại địa phương, kết nối nhà hàng và tài xế.', [
      member('An', 'Điều phối', plan, summary), member('Minh', 'Marketing', writing), member('Vy', 'Chăm sóc khách hàng', care),
    ]),
    team(personal, 'personal', 'Sắp xếp công việc, kế hoạch và ghi chú cá nhân.', [
      member('An', 'Thư ký', summary, plan), member('Hà', 'Thu chi cá nhân', finance),
    ]),
  ] };
}

function find<T extends { id: string }>(items: T[], key: string): T {
  const item = items.find(v => v.id === key);
  if (!item) throw new OfficeError('Không tìm thấy mục này trong phạm vi đã chọn.');
  return item;
}

function unique(items: { id: string; name: string }[], item: { id?: string; name: string }) {
  if (items.some(v => v.id !== item.id && normalize(v.name) === normalize(item.name))) {
    throw new OfficeError('Tên này đã có. Hãy chọn tên khác.');
  }
}

export function officeView(data: Office, projectId?: unknown) {
  const projects = data.projects.map(p => ({
    id: p.id, name: p.name, icon: p.icon, members: p.members.length, notes: p.notes.length,
    open: p.tasks.filter(t => t.status !== 'done').length,
    review: p.tasks.filter(t => t.status === 'review').length,
    done: p.tasks.filter(t => t.status === 'done').length,
  }));
  const selected = projectId === undefined ? null : find(data.projects, checked(id, projectId));
  return structuredClone({ revision: data.revision, projects, skills: data.skills, project: selected });
}

const item = { revision: z.int().nonnegative(), id: id.optional() };
const scoped = { ...item, projectId: id };
const command = z.discriminatedUnion('kind', [
  z.strictObject({ kind: z.literal('project'), ...item, ...projectFields }),
  z.strictObject({ kind: z.literal('skill'), ...item, ...skillFields }),
  z.strictObject({ kind: z.literal('member'), ...scoped, ...memberFields }),
  z.strictObject({ kind: z.literal('task'), ...scoped, ...taskFields }),
  z.strictObject({ kind: z.literal('note'), ...scoped, ...noteFields }),
]);

function checked<T>(schema: z.ZodType<T>, value: unknown) {
  const result = schema.safeParse(value);
  if (!result.success) throw new OfficeError('Dữ liệu chưa hợp lệ. Kiểm tra nội dung và dự án đã chọn.');
  return result.data;
}

// Dùng cùng một luật cho tạo và sửa. Mọi tham chiếu riêng phải thuộc dự án được gửi.
export function updateOffice(data: Office, input: unknown, newId?: string) {
  const change = checked(command, input);
  if (change.revision !== data.revision) throw new OfficeError('Dữ liệu đã thay đổi. Làm mới trước khi lưu lại.');
  const key = change.id ?? (newId ? checked(id, newId) : crypto.randomUUID());
  function save<T extends { id: string }>(items: T[], value: T) {
    if (change.id) Object.assign(find(items, key), value);
    else items.push(value);
  }
  if (change.kind === 'project') {
    unique(data.projects, change);
    const { name, icon, context } = change;
    const previous = change.id ? find(data.projects, key) : { members: [], tasks: [], notes: [] };
    save(data.projects, { ...previous, id: key, name, icon, context });
  } else if (change.kind === 'skill') {
    unique(data.skills, change);
    save(data.skills, { id: key, name: change.name, instructions: change.instructions });
  } else {
    const p = find(data.projects, change.projectId);
    if (change.kind === 'member') {
      unique(p.members, change);
      const { name, role, instructions, skills } = change;
      for (const skill of skills) find(data.skills, skill);
      save(p.members, { id: key, name, role, instructions, skills: [...new Set(skills)] });
    } else if (change.kind === 'task') {
      const { title, memberId, status, detail } = change;
      if (memberId) find(p.members, memberId);
      save(p.tasks, { id: key, title, memberId, status, detail });
    } else {
      save(p.notes, { id: key, title: change.title, body: change.body });
    }
  }
  data.revision++;
  return { id: key };
}
