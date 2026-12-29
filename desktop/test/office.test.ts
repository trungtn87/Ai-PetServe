import assert from 'node:assert/strict';
import { mkdtemp, readFile, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { plainProtector } from '../src/agent/secrets.js';
import { newOffice, officeView, updateOffice } from '../src/office/model.js';
import { OfficeStore } from '../src/office/store.js';
import { officeFeature } from '../src/features/office.js';
import { startUiServer } from '../src/ui/server.js';

const task = { kind: 'task', title: 'Việc mẫu', detail: 'Bản nháp riêng', memberId: null, status: 'todo' };
const note = { kind: 'note', title: 'Ghi chú mẫu', body: 'Thông tin của nhóm A' };
const member = { kind: 'member', name: 'Thư', role: 'Hỗ trợ', instructions: 'Giọng văn riêng', skills: [] };
const project = { kind: 'project', name: 'Nhóm mới', context: 'Ngữ cảnh riêng', icon: 'folder' };

test('Văn phòng · tổng quan chỉ trả số lượng, không ghép nội dung của các nhóm', () => {
  const data = newOffice();
  const [a, b] = data.projects;
  assert.ok(a && b);
  const add = (item: object) => updateOffice(data, { ...item, revision: data.revision, projectId: a.id });
  add(note);
  add(task);
  add(member);
  const home = officeView(data);
  assert.equal(home.project, null);
  assert.equal(home.projects[0]?.notes, 1);
  assert.equal(home.projects[0]?.open, 1);
  assert.equal(home.projects[1]?.open, 0);
  for (const view of [home, officeView(data, b.id)]) {
    const payload = JSON.stringify(view);
    for (const privateText of [a.context, task.detail, member.instructions, note.body]) assert.ok(!payload.includes(privateText));
  }
  for (const badId of [null, '', 'không hợp lệ', crypto.randomUUID()]) assert.throws(() => officeView(data, badId));
});

test('Văn phòng · từ chối tham chiếu chéo, dự án thiếu và trường lạ', () => {
  const data = newOffice();
  const [a,b] = data.projects;
  assert.ok(a && b);
  const author = a.members[0]!;
  const n = updateOffice(data, { ...note, projectId: a.id, revision: 0 });
  const t = updateOffice(data, { ...task, projectId: a.id, revision: 1, memberId: author.id });
  const original = structuredClone(data);
  for (const input of [
    { ...member, id: author.id }, { ...task, id: t.id }, { ...note, id: n.id },
    { ...task, memberId: author.id }, { ...task, status: 'send' }, { ...note, projectId: undefined },
    { ...member, skills: [author.id] }, { ...note, projectId: null }, { ...member, provider: 'some-ai' },
    { kind: 'skill', name: 'Thử', instructions: 'Thử' },
  ]) {
    assert.throws(() => updateOffice(data, { revision: data.revision, projectId: b.id, ...input }));
    assert.deepEqual(data, original);
  }
});

test('Văn phòng · trùng tên giữa các nhóm vẫn tách lời dặn, cùng tham chiếu một kỹ năng', () => {
  const data = newOffice();
  const skill = data.skills[0]!;
  const a = data.projects[0]!, b = data.projects[1]!;
  for (const p of [a,b]) {
    updateOffice(data, { ...member, projectId: p.id, skills: [skill.id], revision: data.revision, instructions: p.name });
  }
  updateOffice(data, { kind: 'skill', ...skill, instructions: 'Phương pháp mới', revision: data.revision });
  for (const p of [a,b]) {
    const v = officeView(data, p.id);
    assert.deepEqual(v.project!.members.at(-1)?.skills, [skill.id]);
    assert.equal(v.project!.members.at(-1)?.instructions, p.name);
    assert.equal(v.skills[0]?.instructions, 'Phương pháp mới');
  }
  assert.notEqual(a.members.at(-1)!.id,b.members.at(-1)!.id);
  assert.throws(() => updateOffice(data, { ...member, revision: data.revision, projectId: a.id }), /đã có/);
});

test('Văn phòng · đổi tên dự án giữ nguyên việc, nhóm mới trống, tên trùng bị chặn', () => {
  const data = newOffice();
  const created = updateOffice(data, { ...project, revision: 0 });
  const p = officeView(data, created.id).project!;
  assert.deepEqual([p.notes,p.members,p.tasks], [[],[],[]]);
  assert.throws(() => updateOffice(data, { ...project, name: ' NHÓM MỚI ', revision: 1 }), /đã có/);
  const item = updateOffice(data, { ...task, projectId: created.id, revision: 1 });
  updateOffice(data, { ...project, id: created.id, name: 'Đã đổi tên', revision: 2 });
  updateOffice(data, { ...task, id: item.id, status: 'review', projectId: created.id, revision: 3 });
  const after = officeView(data, created.id);
  assert.equal(after.projects.at(-1)?.review, 1);
  assert.equal(after.project?.tasks[0]?.detail, task.detail);
});

test('Văn phòng · mở lại, lưu đồng thời và sổ hỏng không bị ghi đè', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'z-office-'));
  const file = path.join(dir, 'office.v1');
  const seed = path.join(dir, 'names.json');
  await writeFile(seed, JSON.stringify([{name: 'Biển', context: 'Quán ven biển'}, {name: 'Đồi'}, {name: 'Mây'}]));
  const a = new OfficeStore(file, plainProtector, seed);
  const b = new OfficeStore(file, plainProtector);
  const initial = await a.view();
  const key = initial.projects[0]!.id;
  assert.equal(initial.projects[0]!.name, 'Biển');
  assert.equal((await b.view(key)).project?.context, 'Quán ven biển');
  const cmd = { ...note, projectId: key, revision: initial.revision };
  const results = await Promise.allSettled([a.save(cmd), b.save(cmd)]);
  assert.deepEqual(results.map(r => r.status).sort(),['fulfilled','rejected']);
  assert.equal((await b.view(key)).project?.notes[0]?.body, note.body);
  await writeFile(file, 'hỏng');
  await assert.rejects(a.save(cmd));
  assert.equal(await readFile(file, 'utf8'), 'hỏng');
});

test('Văn phòng · chỉ nhận qua cửa sổ PC, không cần remote hoặc thay đổi sổ cũ', async t => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'z-office-ui-'));
  const configPath = path.join(dir,'config.json');
  await writeFile(configPath, '{}');
  const old = path.join(dir, 'assistants.v1');
  await writeFile(old,'giữ nguyên');
  const server = await startUiServer({ features: [officeFeature], port: 0, configPath,
    appActions: {}, io: { out: () => {}, err: () => {} } });
  t.after(() => server.close());
  const call = (action: string, input: object, allowed = true) => fetch(server.url + '/api/office/' + action, {
    method:'POST', headers: { 'content-type': 'application/json', 'x-zdesk':'1', cookie:'zdesk_ui=' + (allowed ? server.token : '') },
    body: JSON.stringify(input),
  });
  assert.equal((await call('view', {}, false)).status,403);
  const initial = await (await call('view',{})).json() as { data: ReturnType<typeof officeView> };
  const id = initial.data.projects[0]!.id;
  const res = await (await call('save',{...note, revision:0, projectId:id})).json() as {ok:boolean};
  assert.ok(res.ok);
  assert.equal((await call('view',{})).status,200);
  assert.ok(!(await (await call('view',{})).text()).includes(note.body));
  assert.ok((await (await call('view',{projectId:id})).text()).includes(note.body));
  assert.equal(await readFile(configPath,'utf8'),'{}');
  assert.equal(await readFile(old,'utf8'),'giữ nguyên');
});
