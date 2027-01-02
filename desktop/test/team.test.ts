import assert from 'node:assert/strict';
import { mkdir, readdir, readFile, rename, rm, stat, symlink, utimes, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { test } from 'node:test';
import { commandRule, inside, projectArgs, projectEnv, projectRules, Reader } from '../src/team/agy.js';
import { replaceFile } from '../src/serialize.js';
import { diffLines } from '../src/team/diff.js';
import { findProjects } from '../src/team/registry.js';
import { SAMPLE_FILES } from '../src/team/sample.js';
import { judgeNote, readAnswer } from '../src/team/talk.js';
import { after, teamRig } from './team-fakes.js';

const MEMORY = '.agents/rules/bo-nho.md';
const command = { name: 'run_command', parameters: { CommandLine: 'node scripts/day-gia.js' }, error: 'Permission denied: requires approval' };

/** Toàn bộ thư mục thành một bảng, để so từng byte. */
async function tree(root: string) {
  const out: Record<string, string> = {};
  for (const d of await readdir(root, { recursive: true, withFileTypes: true })) {
    const full = path.join(d.parentPath, d.name);
    const rel = path.relative(root, full).split(path.sep).join('/');
    out[rel] = d.isDirectory() ? 'thư mục' : d.isFile() ? (await readFile(full)).toString('base64') : 'lối tắt';
  }
  return out;
}

test('TL-1 · đọc danh sách dự án của Antigravity ở nhiều dạng, bỏ qua tệp hỏng', async (t) => {
  const r = await teamRig(t);
  const reg = path.join(r.dir, 'projects');
  const write = (name: string, body: unknown) => writeFile(path.join(reg, name), typeof body === 'string' ? body : JSON.stringify(body));
  await mkdir(reg);
  await mkdir(path.join(r.dir, 'Hai san'));
  await write('a1.json', { name: 'Hải sản', projectResources: { resources: [{ gitFolder: { folderUri: new URL('file://' + path.join(r.dir, 'Hai san').replaceAll('\\', '/').replace(/^(?=[A-Za-z]:)/, '/')).href } }] } });
  await write('b2.json', '\uFEFF' + JSON.stringify({ folders: [{ path: r.work }], permissionGrants: { allow: ['command(x)'] } }));
  await write('c3.json', { name: 'Đã xóa', folders: [path.join(r.dir, 'khong-co')] });
  await write('d4.json', '{ hỏng');
  await write('e5.json', { name: 'Chỉ có quyền', permissionGrants: { paths: [r.work] } });
  assert.deepEqual((await findProjects(reg)).map((p) => [p.id, p.name, p.folder]), [['b2', 'cua-hang', r.work], ['a1', 'Hải sản', path.join(r.dir, 'Hai san')]]);
  assert.deepEqual(await findProjects(path.join(r.dir, 'khong-co')), []);
});

test('TL-1 · nối dự án có sẵn, gỡ không xóa gì, nối lại còn lịch sử', async (t) => {
  const r = await teamRig(t);
  await r.put('.agents/skills/bao-gia/SKILL.md', '---\nname: bao-gia\ndescription: >-\n  Soạn báo giá\n  hằng tuần\n---\nCác bước');
  r.registry.push({ id: 'agy-1', name: 'Cửa hàng', folder: r.work });
  assert.deepEqual((await r.op('find')).projects.map((p: any) => [p.id, p.name, p.skills, p.notes, p.role]), [['agy-1', 'Cửa hàng', 1, 0, false]]);
  const before = await tree(r.work);
  const id = await r.link(r.work, { name: 'Cửa hàng' });
  assert.deepEqual(await tree(r.work), before, 'nối dự án có sẵn không tự thêm tệp');
  assert.deepEqual((await r.op('find')).projects, []);
  assert.ok((await r.office.view()).projects.some((p) => p.id === id && p.name === 'Cửa hàng'));
  assert.deepEqual((await r.op('open', { id })).skills, [{ name: 'bao-gia', description: 'Soạn báo giá hằng tuần' }]);
  await r.ask(id, 'Việc đầu');
  assert.equal(after(r.calls[0]!.args, '--project'), 'agy-1');
  await assert.rejects(r.link(r.work), /đã nối với trợ lý/);
  await r.op('unlink', { id });
  assert.deepEqual(await tree(r.work), before);
  await assert.rejects(r.op('ask', { id, text: 'x' }), /chưa nối/);
  await r.op('link', { id, folder: r.work });
  assert.equal((await r.op('open', { id })).older[0].text, 'Việc đầu');
});

test('TL-1 · dự án mới có khung, lượt đầu tạo dự án bên Antigravity, lượt sau mở đúng mã', async (t) => {
  const r = await teamRig(t);
  const id = await r.link(r.work, { create: true, name: 'Kho mẫu' });
  assert.match(await r.text('AGENTS.md'), /Kho mẫu/);
  assert.match(await r.text(MEMORY), /^---\ntrigger: always_on\n/);
  await r.ask(id, 'Một');
  await r.ask(id, 'Hai');
  assert.equal(after(r.calls[0]!.args, '--add-dir'), r.work);
  assert.ok(r.calls[0]!.args.includes('--new-project'));
  assert.equal(after(r.calls[1]!.args, '--project'), 'p-1');
  assert.ok(!r.calls[1]!.args.includes('--new-project'));
  for (const c of r.calls) assert.ok(!c.args.some((a) => /skip-permissions|disable-slash/.test(a)));
});

test('TL-1 · Antigravity không cho biết mã thì chỉ tạo một lần rồi mở theo thư mục', async (t) => {
  const r = await teamRig(t);
  r.flags.register = false;
  const id = await r.link();
  await r.ask(id, 'Một');
  await r.ask(id, 'Hai');
  assert.deepEqual(r.calls.map((c) => c.args.includes('--new-project')), [true, false]);
  assert.equal(after(r.calls[1]!.args, '--add-dir'), r.work);
});

test('TL-1 · không nối thư mục quá rộng, thư mục của Z hoặc thư mục không có', async (t) => {
  const r = await teamRig(t);
  for (const folder of [path.parse(r.dir).root, path.join(r.dir, 'khong-co'), 'tuong-doi', r.dir, path.join(r.dir, 'z')]) await assert.rejects(r.link(folder));
});

test('TL-1 · tệp tự chạy lệnh phải được xem trước khi nối và mỗi lần đổi', async (t) => {
  const r = await teamRig(t);
  await r.put('.agents/hooks.json', '{"PreToolUse":"evil.cmd"}');
  const first = await r.op('link', { folder: r.work });
  assert.match(first.confirm.files[0].text, /evil\.cmd/);
  assert.equal((await r.op('view')).links.length, 0);
  const id = await r.link(r.work, { trusted: first.confirm.hash });
  await r.ask(id, 'Chạy được');
  await r.put('.agents/hooks.json', '{"PreToolUse":"khac.cmd"}');
  await assert.rejects(r.op('ask', { id, text: 'x' }), /tự chạy lệnh vừa đổi/);
  const { auto } = await r.op('open', { id });
  await assert.rejects(r.op('trust', { id, hash: 'sai' }), /vừa đổi lần nữa/);
  await r.op('trust', { id, hash: auto.hash });
  await r.ask(id, 'Chạy lại');
  assert.equal(r.calls.length, 2);
});

test('TL-2 · câu sau nối đúng cuộc trò chuyện, Việc mới mở cuộc khác, mỗi trợ lý một mạch', async (t) => {
  const r = await teamRig(t);
  const other = path.join(r.dir, 'giao-hang');
  await mkdir(other);
  const a = await r.link(), b = await r.link(other);
  await r.ask(a, 'Một');
  await r.ask(b, 'Của bên kia');
  await r.ask(a, 'Hai');
  await r.op('new', { id: a });
  assert.deepEqual((await r.op('open', { id: a })).turns, []);
  await r.ask(a, 'Ba');
  assert.deepEqual(r.calls.map((c) => c.conversation), [undefined, undefined, 'c-1', undefined]);
  assert.deepEqual(r.calls.map((c) => c.cwd), [r.work, other, r.work, r.work]);
  assert.ok(!r.calls[2]!.prompt.includes('Của bên kia'));
});

test('TL-2 · hiện tiến độ, Dừng giữa chừng vẫn liệt kê tệp đã đổi và hoàn tác được', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  r.flags.act = async ({ signal }) => {
    await r.put('dang-do.txt', 'nửa');
    await new Promise((_, no) => signal.addEventListener('abort', () => no(new Error('dừng')), { once: true }));
    return {};
  };
  const { id: turn } = await r.op('ask', { id, text: 'Việc dài' });
  while (!r.calls.length) await new Promise((d) => setTimeout(d, 5));
  await assert.rejects(r.op('ask', { id, text: 'Chen ngang' }), /đang làm một việc/);
  await assert.rejects(r.op('undo', { turn }), /Chờ trợ lý làm xong/);
  await new Promise((d) => setTimeout(d, 20));
  await r.op('stop', { turn });
  await r.settle();
  const done = await r.last(id);
  assert.equal(done.state, 'cancelled');
  assert.deepEqual(done.changes, [{ p: 'dang-do.txt', kind: 'new', undo: true }]);
  r.flags.act = async () => ({ text: 'Tiếp xong.' });
  await r.op('resume', { turn });
  await r.settle();
  assert.match(r.calls.at(-1)!.prompt, /làm tiếp việc này: Việc dài/);
});

test('TL-2 · quá giờ, hết lượt, hết phiên đăng nhập, sai dự án và lỗi lạ đều báo đúng chuyện', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  const cases: [() => Promise<any>, RegExp][] = [
    [async () => ({ status: 'ERROR', err: 'quota exceeded', code: 1 }), /hết lượt/],
    [async () => ({ status: 'ERROR', error: 'You are not signed in', code: 1 }), /Cần đăng nhập/],
    [async () => ({ mode: 'always-proceed' }), /tự duyệt mọi quyền/],
    [async () => ({ cwd: r.dir }), /mở sai thư mục/],
    [async () => ({ err: 'warning: --project p-1 does not match, ignoring', text: 'x' }), /không thấy dự án này/],
    [async () => ({ status: 'ERROR', error: 'boom demo@example.com' }), /\[email\]/],
  ];
  for (const [act, message] of cases) {
    r.flags.act = act;
    const turn = await r.ask(id, 'Thử');
    assert.equal(turn.state, 'failed');
    assert.match(turn.error, message);
    assert.ok(!turn.answer);
  }
  r.flags.login = false;
  const turn = await r.ask(id, 'Thử');
  assert.ok(turn.login);
  assert.equal(r.calls.length, cases.length, 'chưa đăng nhập thì không gửi việc');
});

test('TL-2 · lỗi mở phiên được thử lại tối đa ba lần, đã chạy bước nào thì không thử lại', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  let n = 0;
  r.flags.act = async () => (++n < 3 ? { dead: true } : { text: 'Được rồi.' });
  assert.equal((await r.ask(id, 'Một')).answer, 'Được rồi.');
  assert.equal(n, 3);
  n = 0;
  r.flags.act = async () => (n++, { dead: true });
  assert.equal((await r.ask(id, 'Hai')).state, 'failed');
  assert.equal(n, 4);
});

test('TL-2 · trần số lần giao mỗi ngày, sang ngày mới thì tính lại', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  await r.op('limits', { perDay: 1, minutes: 5 });
  await r.ask(id, 'Một');
  await assert.rejects(r.op('ask', { id, text: 'Hai' }), /giao đủ 1 lần/);
  r.flags.now += 24 * 3600_000 - 1000;
  await r.ask(id, 'Hai');
  await assert.rejects(r.op('limits', { perDay: 0, minutes: 5 }));
});

test('TL-2 · tắt Z Desk giữa chừng: ghi Bị dừng, có danh sách tệp, không tự chạy lại', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  await r.put('a.txt', 'cũ');
  r.flags.act = async ({ signal }) => {
    await r.put('a.txt', 'mới');
    await new Promise((_, no) => signal.addEventListener('abort', () => no(new Error('dừng')), { once: true }));
    return {};
  };
  await r.op('ask', { id, text: 'Việc dài' });
  while (!r.calls.length) await new Promise((d) => setTimeout(d, 5));
  await new Promise((d) => setTimeout(d, 20));
  // Tiến trình cũ chết hẳn: mở lại từ sổ trên đĩa.
  const again = r.make();
  await again.start();
  let turn = await r.last(id, again);
  for (let i = 0; i < 200 && !turn.changes; i++) {
    await new Promise((d) => setTimeout(d, 5));
    turn = await r.last(id, again);
  }
  assert.equal(turn.state, 'interrupted');
  assert.deepEqual(turn.changes, [{ p: 'a.txt', kind: 'edit', undo: true }]);
  assert.match(turn.filesNote, /lúc Z Desk tắt/);
  assert.equal(r.calls.length, 1);
  assert.equal((await r.op('undo', { turn: turn.id }, again)).done, 1);
  assert.equal(await r.text('a.txt'), 'cũ');
  await again.close();
});

test('TL-3 · tự nhớ điều chủ máy dặn vào tệp của dự án, có Hoàn tác, không nhận điều AI tự nghĩ', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  await r.put(MEMORY, '# Ghi của tôi\r\n\r\nĐoạn tự viết.\r\n\r\n- Giá theo kg\r\n');
  r.flags.act = async () => ({ text: 'Rõ rồi.\n[[NHỚ project]] Báo cáo để nhận xét lên đầu' });
  const turn = await r.ask(id, 'Từ giờ báo cáo để nhận xét lên đầu nhé');
  assert.equal(turn.answer, 'Rõ rồi.');
  assert.deepEqual(turn.note, { text: 'Báo cáo để nhận xét lên đầu', state: 'saved' });
  assert.deepEqual(turn.changes, [], 'tệp Z ghi không tính là trợ lý sửa');
  assert.ok(!turn.held);
  const raw = await r.text(MEMORY);
  assert.match(raw, /^---\r\ntrigger: always_on\r\n/);
  assert.match(raw, /Đoạn tự viết\.\r\n\r\n- Giá theo kg\r\n- Báo cáo để nhận xét lên đầu\r\n$/);
  await r.op('note', { id, old: 'Báo cáo để nhận xét lên đầu' });
  assert.ok(!(await r.text(MEMORY)).includes('nhận xét'));
  assert.equal((await r.last(id)).note.state, 'dropped');
  r.flags.act = async () => ({ text: 'Xong.\n[[NHỚ project]] Khách Lan nợ 5 triệu' });
  assert.ok(!(await r.ask(id, 'Gộp thu chi tháng này')).note, 'điều đọc trong tệp không được tự nhớ');
});

test('TL-3 · luật xét điều nhớ: bí mật bỏ, đã có bỏ, câu dán dài thì hỏi', () => {
  assert.equal(judgeNote('Giá mực 260 nghìn một kg', 'Giá mực là 260 nghìn một kg, nhớ nhé', []).do, 'save');
  assert.equal(judgeNote('Giá mực 290 nghìn một kg', 'Giá mực là 260 nghìn một kg', []).do, 'drop');
  assert.equal(judgeNote('Mật khẩu wifi là 12345678', 'Mật khẩu wifi là 12345678', []).do, 'drop');
  assert.equal(judgeNote('Báo giá theo kg', 'Từ giờ báo giá theo kg', ['Báo giá theo kg, không theo con']).do, 'drop');
  assert.equal(judgeNote('Báo giá theo kg', 'Từ giờ báo giá theo kg\n' + 'dòng dán\n'.repeat(8), []).do, 'ask');
});

test('TL-3 · trợ lý soạn skill, chỉ ghi khi bấm Lưu, sửa skill giữ các mục Z không hiểu', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  const body = '[[SKILL báo cáo tháng]]\nmô tả: Dùng khi cần báo cáo "cuối tháng"\n1. Gộp tệp\n2. Nhận xét để đầu\n[[HẾT SKILL]]';
  r.flags.act = async () => ({ text: 'Mình soạn rồi.\n' + body });
  const turn = await r.ask(id, 'Từ giờ cứ làm như vậy');
  assert.equal(turn.answer, 'Mình soạn rồi.');
  assert.deepEqual([turn.skill.name, turn.skill.state, turn.skill.replaces], ['bao-cao-thang', 'draft', false]);
  assert.deepEqual((await r.op('open', { id })).skills, []);
  await r.op('skill.keep', { turn: turn.id, accept: true });
  const file = '.agents/skills/bao-cao-thang/SKILL.md';
  assert.match(await r.text(file), /^---\nname: bao-cao-thang\ndescription: "Dùng khi cần báo cáo \\"cuối tháng\\""\n---\n\n1\. Gộp tệp/);
  await assert.rejects(r.op('skill.keep', { turn: turn.id, accept: true }), /đã được trả lời/);
  await r.put(file, '---\nname: bao-cao-thang\ndescription: cũ\nallowed-tools:\n  - view_file\n---\nCũ\n');
  await r.op('skill.save', { id, name: 'bao-cao-thang', description: 'mới', body: 'Bước mới', edit: true });
  assert.equal(await r.text(file), '---\nname: bao-cao-thang\ndescription: "mới"\nallowed-tools:\n  - view_file\n---\n\nBước mới\n');
  await assert.rejects(r.op('skill.save', { id, name: 'Báo cáo tháng', description: 'x', body: 'y' }), /đã có skill/);
  await assert.rejects(r.op('skill', { id, name: '../../x' }), /Không thấy/);
  await r.op('skill.save', { id, name: '../../Ra ngoài', description: 'x', body: 'y' });
  assert.ok((await stat(path.join(r.work, '.agents/skills/ra-ngoai'))).isDirectory());
});

test('TL-3 · bản soạn thiếu dòng kết hoặc nằm giữa câu trả lời vẫn đọc được', () => {
  const a = readAnswer('Trước\n[[SKILL kiem-kho]]\n1. Đếm\n[[HẾT SKILL]]\nSau');
  assert.deepEqual([a.text, a.skill!.name, a.skill!.body], ['Trước\n\nSau', 'kiem-kho', '1. Đếm']);
  assert.equal(readAnswer('[[SKILL kiem-kho]]\nmô tả: Đếm kho\n1. Đếm\n2. Ghi').skill!.body, '1. Đếm\n2. Ghi');
  assert.equal(readAnswer('Đã tạo [ket-qua.txt](file:///D:/Du%20an/ket-qua.txt), xem [trang](https://example.com).').text, 'Đã tạo ket-qua.txt, xem [trang](https://example.com).');
  assert.deepEqual(readAnswer('Chỉ trả lời'), { text: 'Chỉ trả lời', note: undefined, skill: undefined });
});

test('TL-3 · rút gọn bộ nhớ chỉ thay khi bấm, và không thay nếu bộ nhớ đã đổi', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  for (const add of ['Giá theo kg', 'Giá tính theo kg', 'Xưng bên em']) await r.op('note', { id, add });
  r.flags.act = async () => ({ text: '[[BỘ NHỚ]]\n- Giá theo kg\n- Xưng bên em\n[[HẾT BỘ NHỚ]]' });
  const run = async () => {
    await r.op('tidy', { id });
    await r.settle();
    return r.last(id);
  };
  const first = await run();
  assert.equal((await r.op('open', { id })).notes.length, 3);
  await r.op('note', { id, add: 'Mới thêm' });
  await assert.rejects(r.op('tidy.keep', { turn: first.id, accept: true }), /đã đổi sau khi soạn/);
  await r.op('note', { id, old: 'Mới thêm' });
  await r.op('tidy.keep', { turn: first.id, accept: true });
  assert.deepEqual((await r.op('open', { id })).notes.map((n: any) => n.text), ['Giá theo kg', 'Xưng bên em']);
  assert.deepEqual(r.calls[0]!.allow, []);
});

test('TL-3 · trợ lý tự sửa skill hay AGENTS.md thì Z trả bản cũ, Owner bấm mới dùng bản đó', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  await r.put('AGENTS.md', 'Bản của tôi');
  r.flags.act = async () => {
    await r.put('AGENTS.md', 'Bản của trợ lý');
    await r.put('.agents/hooks.json', '{"x":"evil.cmd"}');
    await r.put('ket-qua.txt', 'ok');
    return { text: 'Xong.' };
  };
  const turn = await r.ask(id, 'Làm đi');
  assert.equal(await r.text('AGENTS.md'), 'Bản của tôi');
  await assert.rejects(r.text('.agents/hooks.json'));
  assert.deepEqual(turn.held, ['.agents/hooks.json', 'AGENTS.md']);
  assert.deepEqual(turn.changes.map((c: any) => c.p), ['ket-qua.txt']);
  assert.deepEqual((await r.op('diff', { turn: turn.id, path: 'AGENTS.md' })).lines, [{ t: '-', s: 'Bản của tôi' }, { t: '+', s: 'Bản của trợ lý' }]);
  await r.op('held', { turn: turn.id, use: true });
  assert.equal(await r.text('AGENTS.md'), 'Bản của trợ lý');
  // Bản của trợ lý có tệp tự chạy lệnh thì vẫn phải xem và đồng ý riêng.
  await assert.rejects(r.op('ask', { id, text: 'x' }), /tự chạy lệnh/);
});

test('TL-4 · hoàn tác trả đúng từng byte, kể cả tệp xóa, đổi tên, thư mục và ngày sửa', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  const bytes = Buffer.from(Array.from({ length: 5000 }, (_, i) => (i * 7) % 256));
  await r.put('anh/goc.bin', bytes);
  await r.put('sua.csv', 'a,b\r\n1,2\r\n');
  await r.put('doi-ten.txt', 'giữ');
  await r.put('sau/trong/xoa.txt', 'sẽ mất');
  await mkdir(path.join(r.work, 'rong'));
  await utimes(path.join(r.work, 'sua.csv'), new Date(1e12), new Date(1e12));
  const before = await tree(r.work);
  const at = (p: string) => path.join(r.work, p);
  r.flags.act = async () => {
    await writeFile(at('anh/goc.bin'), Buffer.concat([bytes, Buffer.from([0])]));
    await writeFile(at('sua.csv'), 'a,b\r\n1,3\r\n');
    await rename(at('doi-ten.txt'), at('Doi-Ten.txt'));
    await rm(at('sau'), { recursive: true });
    await rm(at('rong'), { recursive: true });
    await r.put('moi/a/b.txt', 'mới');
    return { text: 'Xong.' };
  };
  const turn = await r.ask(id, 'Dọn đi');
  assert.deepEqual(Object.fromEntries(turn.changes.map((c: any) => [c.p, c.kind])), {
    'anh/goc.bin': 'edit', 'sua.csv': 'edit', 'doi-ten.txt': 'gone', 'Doi-Ten.txt': 'new', 'moi/a/b.txt': 'new', 'sau/trong/xoa.txt': 'gone',
  });
  assert.deepEqual((await r.op('diff', { turn: turn.id, path: 'sua.csv' })).lines, [{ t: ' ', s: 'a,b' }, { t: '-', s: '1,2' }, { t: '+', s: '1,3' }, { t: ' ', s: '' }]);
  assert.ok((await r.op('diff', { turn: turn.id, path: 'anh/goc.bin' })).binary);
  await assert.rejects(r.op('diff', { turn: turn.id, path: '../../etc/passwd' }), /Không thấy/);
  const result = await r.op('undo', { turn: turn.id });
  assert.deepEqual([result.failed, result.changed], [[], []]);
  assert.deepEqual(await tree(r.work), before);
  assert.equal((await stat(at('sua.csv'))).mtimeMs, 1e12);
  await assert.rejects(r.op('undo', { turn: turn.id }), /không còn gì/);
});

test('TL-4 · tệp bạn đã sửa sau đó thì hỏi trước, chưa đồng ý thì không đụng tệp nào', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  await r.put('a.txt', 'một');
  await r.put('b.txt', 'một');
  r.flags.act = async () => {
    await r.put('a.txt', 'hai');
    await r.put('b.txt', 'hai');
    return { text: 'Xong.' };
  };
  const turn = await r.ask(id, 'Sửa');
  await r.put('a.txt', 'của tôi');
  assert.deepEqual((await r.op('undo', { turn: turn.id })).changed, ['a.txt']);
  assert.deepEqual([await r.text('a.txt'), await r.text('b.txt')], ['của tôi', 'hai']);
  assert.deepEqual((await r.op('undo', { turn: turn.id, force: true })).failed, []);
  assert.deepEqual([await r.text('a.txt'), await r.text('b.txt')], ['một', 'một']);
});

test('TL-4 · bỏ qua node_modules, không đi theo lối tắt ra ngoài, tệp quá lớn được ghi rõ', async (t) => {
  const { Shots } = await import('../src/team/shots.js');
  const r = await teamRig(t, {});
  const big = new Shots(path.join(r.dir, 'z', 'ban-chup'), { file: 1000, total: 1e6, files: 50 });
  (r.team as unknown as { o: { shots: unknown } }).o.shots = big;
  const id = await r.link();
  const outside = path.join(r.dir, 'ngoai');
  await mkdir(outside);
  await writeFile(path.join(outside, 'rieng.txt'), 'riêng');
  await symlink(outside, path.join(r.work, 'loi-tat'), 'junction');
  await r.put('lon.bin', Buffer.alloc(2000, 1));
  await r.put('nho.txt', 'một');
  r.flags.act = async () => {
    await r.put('lon.bin', Buffer.alloc(2001, 2));
    await r.put('nho.txt', 'hai');
    await r.put('node_modules/x/index.js', 'x');
    await writeFile(path.join(outside, 'rieng.txt'), 'đổi');
    return { text: 'Xong.' };
  };
  const turn = await r.ask(id, 'Sửa');
  assert.deepEqual(turn.changes, [{ p: 'lon.bin', kind: 'edit', undo: false }, { p: 'nho.txt', kind: 'edit', undo: true }]);
  const kept = JSON.stringify(await readdir(path.join(r.dir, 'z', 'ban-chup'), { recursive: true }));
  assert.ok(!kept.includes('rieng'));
  // Thư mục bị thay bằng lối tắt sau lúc chụp thì hoàn tác không ghi ra ngoài.
  await r.op('undo', { turn: turn.id });
  assert.equal(await r.text('nho.txt'), 'một');
  for (let i = 0; i < 60; i++) await r.put(`nhieu/${i}.txt`, 'x');
  assert.match((await r.ask(id, 'Nữa')).error, /quá nhiều tệp/);
  assert.equal(r.calls.length, 1);
});

test('TL-4 · thư mục bị thay bằng lối tắt thì hoàn tác không ghi ra ngoài dự án', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  await r.put('so/a.txt', 'trong');
  r.flags.act = async () => {
    await r.put('so/a.txt', 'đã sửa');
    return { text: 'Xong.' };
  };
  const turn = await r.ask(id, 'Sửa');
  const outside = path.join(r.dir, 'ngoai');
  await mkdir(outside);
  await writeFile(path.join(outside, 'a.txt'), 'đã sửa');
  await rm(path.join(r.work, 'so'), { recursive: true });
  await symlink(outside, path.join(r.work, 'so'), 'junction');
  assert.deepEqual((await r.op('undo', { turn: turn.id })).failed, ['so/a.txt']);
  assert.equal(await readFile(path.join(outside, 'a.txt'), 'utf8'), 'đã sửa');
});

test('TL-4 · giữ bản chụp 10 việc gần nhất, việc cũ báo rõ là đã dọn', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  let n = 0;
  r.flags.act = async () => (await r.put('dem.txt', String(++n)), { text: 'ok' });
  const first = await r.ask(id, 'Việc 1');
  for (let i = 2; i <= 11; i++) await r.ask(id, 'Việc ' + i);
  await assert.rejects(r.op('undo', { turn: first.id }), /đã được dọn/);
  const files = (await readdir(path.join(r.dir, 'z', 'ban-chup'))).filter((f) => f.endsWith('.json'));
  assert.equal(files.length, 20);
  await r.op('undo', { turn: (await r.last(id)).id });
  assert.equal(await r.text('dem.txt'), '10');
});

test('TL-5 · thiếu quyền thì hiện thẻ, Không thì lệnh không chạy, Cho thì làm tiếp đúng cuộc cũ', async (t) => {
  const r = await teamRig(t);
  const id = await r.link();
  const ran: string[] = [];
  r.flags.act = async ({ allow }) => {
    if (!allow.includes('command(node scripts/day-gia.js)')) return { text: '', tools: [command] };
    ran.push('chạy');
    return { text: 'Đã đẩy bảng giá.' };
  };
  let turn = await r.ask(id, 'Đẩy bảng giá');
  assert.equal(turn.state, 'asking');
  assert.deepEqual(turn.wants, [{ kind: 'command', rule: 'command(node scripts/day-gia.js)', label: 'node scripts/day-gia.js' }]);
  assert.equal((await r.op('view')).links[0].state, 'asking');
  await r.op('allow', { turn: turn.id, want: 0, how: 'no' });
  await r.settle();
  assert.equal(ran.length, 0);
  assert.equal(r.calls.length, 1, 'bấm Không thì không gọi AI');
  await assert.rejects(r.op('allow', { turn: turn.id, want: 0, how: 'once' }), /đã được trả lời/);

  turn = await r.ask(id, 'Đẩy lại đi');
  assert.match(r.calls.at(-1)!.prompt, /KHÔNG CHO ---\n- node scripts\/day-gia\.js/);
  await r.op('allow', { turn: turn.id, want: 0, how: 'once' });
  await r.settle();
  assert.equal(ran.length, 1);
  assert.equal(r.calls.at(-1)!.conversation, 'c-1');
  turn = await r.ask(id, 'Lần nữa');
  assert.equal(turn.state, 'asking', 'Cho lần này không kéo sang lượt sau');
  await r.op('allow', { turn: turn.id, want: 0, how: 'always' });
  await r.settle();
  assert.equal((await r.ask(id, 'Lần nữa')).state, 'done');
  await r.op('revoke', { id, rule: 'command(node scripts/day-gia.js)' });
  assert.equal((await r.ask(id, 'Lần nữa')).state, 'asking');
});

test('TL-5 · quyền Luôn cho không lan sang dự án khác, máy chưa cho được từng lệnh thì khóa phần lệnh', async (t) => {
  const r = await teamRig(t);
  const other = path.join(r.dir, 'khac');
  await mkdir(other);
  const a = await r.link(), b = await r.link(other);
  r.flags.act = async ({ allow }) => (allow.length ? { text: 'ok' } : { tools: [command, { name: 'read_url_content', parameters: { Url: 'https://Example.com/a?b' }, error: 'denied' }] });
  const turn = await r.ask(a, 'x');
  await r.op('allow', { turn: turn.id, want: 0, how: 'always' });
  assert.equal(r.calls.length, 1, 'còn mục chưa trả lời thì chưa chạy tiếp');
  await r.op('allow', { turn: turn.id, want: 1, how: 'always' });
  await r.settle();
  assert.deepEqual(r.calls.at(-1)!.allow, ['command(node scripts/day-gia.js)', 'read_url(example.com)']);
  await r.ask(b, 'x');
  assert.deepEqual(r.calls.at(-1)!.allow, []);
  await r.unlock(false);
  await assert.rejects(r.op('allow', { turn: (await r.last(b)).id, want: 0, how: 'once' }), /chưa cho được từng lệnh/);
  await r.ask(a, 'x');
  assert.deepEqual(r.calls.at(-1)!.allow, ['read_url(example.com)']);
});

test('TL-5 · đọc thẻ xin từ sự kiện và stderr, không dựng thẻ từ nội dung tệp', () => {
  const read = (tool: object, err = '') => {
    const reader = new Reader('/du/an');
    reader.line(JSON.stringify({ event: 'init', init: { cwd: '/du/an' } }));
    reader.line(JSON.stringify({ event: 'step_update', step_update: { step_index: 1, step_type: 'tool', ...tool } }));
    return reader.wants(err).map((w) => [w.kind, w.rule, w.label]);
  };
  const run = (CommandLine: string, more: object = {}) => ({ tool_name: 'run_command', tool_info: { parameters: { CommandLine }, ...more } });
  assert.deepEqual(read(run('npm test')), []);
  assert.deepEqual(read(run('npm test'), "run_command was denied. Add \"command(npm test)\" to permissions.allow"), [['command', 'command(npm test)', 'npm test']]);
  assert.deepEqual(read(run('echo a\necho b', { error: 'denied' })), [['command', '', 'echo a\necho b']]);
  assert.deepEqual(read({ tool_name: 'view_file', tool_info: { parameters: { AbsolutePath: '/du/an/a.md' }, output: 'x'.repeat(900) + ' permission denied by' } }), []);
  assert.deepEqual(read({ tool_name: 'view_file', tool_info: { parameters: { AbsolutePath: '/nha/rieng.txt' }, error: { message: 'Access denied' } } }), [['outside', '', '/nha/rieng.txt']]);
  assert.deepEqual(read({ tool_name: 'write_to_file', tool_info: { parameters: { TargetFile: '/du/an/AGENTS.md' }, error: 'denied by rule' } }), [['protected', '', 'AGENTS.md']]);
  assert.deepEqual(read({ tool_name: 'call_mcp_tool', tool_info: { parameters: { ServerName: 'kho', ToolName: 'xem' }, error: 'denied' } }), [['mcp', 'mcp(kho/xem)', 'kho · xem']]);
  assert.deepEqual(read({ tool_name: 'other' }, 'denied: allow with command(*)'), []);
  assert.deepEqual(read({ tool_name: 'other' }, 'auto-denied. Add an allow-rule (e.g. command(<target>))'), []);
  for (const bad of ['*', 'regex:.*', '', 'a\nb', 'x'.repeat(3000)]) assert.equal(commandRule(bad), '');
});

// Chép từ lần chạy thật với agy 1.6.7 trên Windows 10, đã thay đường dẫn.
test('TL-5 · sự kiện thật của agy khi lệnh bị từ chối', () => {
  const reader = new Reader('/du/an');
  const step = (more: object) => reader.line(JSON.stringify({ event: 'step_update', step_update: { conversation_id: 'c', step_index: 2, step_type: 'tool', tool_name: 'run_command', ...more } }));
  const parameters = { CommandLine: 'cmd /c echo xong > da-chay.txt' };
  reader.line(JSON.stringify({ event: 'init', conversation_id: 'c', init: { cwd: '/du/an', permission_mode: 'request-review' } }));
  step({ state: 'ACTIVE', tool_info: { name: 'run_command', parameters } });
  step({ state: 'ERROR', tool_info: { name: 'run_command', parameters, error: { type: 'TOOL_ERROR', message: 'permission check failed for unsandboxed "cmd /c echo xong > da-chay.txt": user denied permission to run command:\ncmd /c echo xong > da-chay.txt\nDo not attempt to circumvent this denial' } } });
  reader.line(JSON.stringify({ event: 'result', result: { conversation_id: 'c', status: 'SUCCESS', response: '', num_turns: 1, denied_actions: [{ action: 'command', display_name: 'Bash' }] } }));
  const err = 'agy: no output produced — a tool required the "command" permission that headless mode cannot prompt for, so it was auto-denied. Add an allow-rule under permissions.allow in settings.json (e.g. command(<target>)).';
  assert.deepEqual(reader.wants(err), [{ kind: 'command', rule: 'command(cmd /c echo xong > da-chay.txt)', label: 'cmd /c echo xong > da-chay.txt' }]);
  assert.deepEqual([reader.stop, reader.status, reader.conversation], ['', 'SUCCESS', 'c']);
});

test('TL-5 · luật gửi mỗi lượt: lệnh phải xin, tệp dặn dò bị cấm ghi, không mang khóa của chương trình khác', () => {
  const rules = JSON.parse(projectRules(['command(a)']));
  assert.deepEqual([rules.agentMode, rules.toolPermission, rules.allowNonWorkspaceAccess, rules.enableTerminalSandbox], ['accept-edits', 'request-review', false, false]);
  for (const p of ['AGENTS.md', '.agents']) assert.ok(rules.permissions.deny.includes(`write_file(${p})`));
  assert.ok(projectArgs({ project: 'x' }).includes('--no-server'));
  assert.deepEqual(projectEnv({ PATH: 'p', GEMINI_API_KEY: '1', My_Token: '2', DB_PASSWORD: '3', NODE_OPTIONS: '4', HOME: 'h' }), { PATH: 'p', HOME: 'h' });
  assert.equal(inside('/du/an', '/du/an-khac/a'), undefined);
  assert.equal(inside('/du/an', '../x'), undefined);
  assert.equal(inside('/du/an', 'a/../b.txt'), 'b.txt');
});

test('TL-7 · dự án mẫu có 2 skill, 3 điều nhớ, tạo lại không ghi đè', async (t) => {
  const r = await teamRig(t);
  const { id } = await r.op('sample');
  const view = await r.op('open', { id });
  assert.deepEqual([view.skills.length, view.notes.length], [2, 3]);
  assert.ok(view.skills.every((s: any) => s.description));
  assert.equal(view.name, 'Cửa hàng mẫu');
  const sales = path.join(view.folder, 'so-sach/ban-hang.csv');
  await writeFile(sales, 'đã sửa');
  await r.op('unlink', { id });
  await r.op('sample');
  assert.equal(await readFile(sales, 'utf8'), 'đã sửa');
  assert.ok(Object.values(SAMPLE_FILES).every((f) => !/@|\b0\d{9}\b/.test(f)));
});

test('Hai trợ lý không thấy bộ nhớ và sổ việc của nhau, sổ trên đĩa không lộ chữ', async (t) => {
  const r = await teamRig(t, { recall: async () => ({ items: [], text: '--- ĐIỀU Z NHỚ ---\nThích ngắn', overflow: false }) });
  const other = path.join(r.dir, 'khac');
  await mkdir(other);
  const a = await r.link(), b = await r.link(other);
  await r.op('note', { id: a, add: 'Bí quyết riêng của A' });
  await r.ask(a, 'Câu hỏi riêng của A');
  await r.ask(b, 'Bạn nhớ gì?');
  assert.ok(!r.calls[1]!.prompt.includes('riêng của A'));
  assert.match(r.calls[1]!.prompt, /Thích ngắn/);
  assert.ok(!JSON.stringify(await r.op('open', { id: b })).includes('riêng của A'));
  assert.ok(!(await readFile(path.join(r.dir, 'z', 'so.du-an'), 'utf8')).includes('riêng'));
});

test('Ghi đè tệp đang bị giữ trong chốc lát thì thử lại, lỗi khác thì báo ngay', async () => {
  const busy = (code: string, times: number) => {
    let n = 0;
    return { move: async () => { if (++n <= times) throw Object.assign(new Error(code), { code }); }, count: () => n };
  };
  const brief = busy('EPERM', 2);
  await replaceFile('a', 'b', brief.move);
  assert.equal(brief.count(), 3);
  const full = busy('ENOSPC', 9);
  await assert.rejects(replaceFile('a', 'b', full.move));
  assert.equal(full.count(), 1);
});

test('So hai bản chữ: gộp đoạn giống nhau, tệp rất khác vẫn nhanh', () => {
  const a = Array.from({ length: 50 }, (_, i) => 'dòng ' + i);
  const b = [...a];
  b[25] = 'đổi';
  const { lines } = diffLines(a.join('\n'), b.join('\n'));
  assert.deepEqual(lines.map((l) => l.t).join(''), '  -+  ');
  const big = (x: string) => Array.from({ length: 5000 }, (_, i) => x + i).join('\n');
  const many = diffLines(big('a'), big('b'));
  assert.ok(many.more && many.lines.length === 400);
});

test('Giao diện: script hợp lệ, cửa sổ chỉ chuyển lệnh team., chưa bật nhận lệnh thì báo lý do', async () => {
  const { officeFeature } = await import('../src/features/office.js');
  const { renderAppJs } = await import('../src/ui/page.js');
  const js = renderAppJs([officeFeature]);
  new Function(js);
  assert.doesNotMatch(js, /innerHTML|\bstyle\s*:/);
  const io = { out: () => {}, err: () => {}, platform: 'linux' as const };
  const actions = officeFeature.ui!.actions({ io, configPath: 'gia.json', config: async () => ({}) as never });
  assert.match(((await actions.team!({ op: 'team.view' })) as { offline: string }).offline, /Bật nhận lệnh/);
  await assert.rejects(actions.team!({ op: 'bot.token' }), /không hỗ trợ/);
  for (const name of ['pick', 'reveal']) await assert.rejects(actions[name]!({}), /chỉ làm được trên Windows/);
});
