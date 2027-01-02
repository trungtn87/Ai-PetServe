import { setTimeout as sleep } from 'node:timers/promises';
import { realpath, stat } from 'node:fs/promises';
import path from 'node:path';
import { uid } from '../assistants/book.js';
import { outOfQuota, prepare, type Execute } from '../assistants/cli.js';
import type { Gate, Place } from '../assistants/gate.js';
import { fail } from '../assistants/report.js';
import { brief, findExe } from '../assistants/verify.js';
import type { AgentService } from '../agent/service.js';
import type { OfficeStore } from '../office/store.js';
import { OfficeError } from '../office/model.js';
import { RemoteError } from '../remote/errors.js';
import type { Selection } from '../memory/select.js';
import { isProtected, needsLogin, noSession, projectArgs, Reader, samePath, userLine, wrongProject, type Run } from './agy.js';
import { live, type Link, type TeamBook, type TeamStore, type Turn } from './book.js';
import { checkProject, type CheckResult } from './check.js';
import { diffLines, isText } from './diff.js';
import { autoRun, changeMemory, listSkills, LONG_MEMORY, MEMORY, noteText, readMemory, readRole, readSkill, saveRole, saveSkill, scaffold, ROLE } from './kit.js';
import { findProjects, projectAt, type Found } from './registry.js';
import { makeSample, SAMPLE_NAME } from './sample.js';
import { changesOf, guard, TooBig, type Change, type Shots } from './shots.js';
import { judgeNote, promptFor, readAnswer, readNotes, tidyPrompt } from './talk.js';

const DAY = 86_400_000;
const KEEP_SHOTS = 10;
const SHOT_DAYS = 7;
const KEEP_TURNS = 300;
const MAX_TEXT = 8000;
const MAX_ANSWER = 60_000;
const RETRY = [3_000, 15_000, 45_000];
const MAX_DIFF = 512 * 1024;
/** Số tệp giữ trong sổ để hiện. Hoàn tác vẫn tính trên cả hai bản chụp. */
const MAX_LIST = 500;

export interface TeamOptions {
  store: TeamStore;
  shots: Shots;
  jobs: Pick<AgentService, 'enqueueDraft' | 'stopDraft'>;
  office: Pick<OfficeStore, 'view' | 'save'>;
  place: Place;
  gate: Gate;
  run: Run;
  plain: Execute;
  recall?: (query: string) => Promise<Selection>;
  projects?: () => Promise<Found[]>;
  now?: () => number;
  wait?: (ms: number, signal: AbortSignal) => Promise<void>;
  sampleRoot?: string;
  log?: (text: string) => void;
}
type Params = Record<string, unknown>;
interface Test { id: string; state: 'queued' | 'running' | 'done' | 'failed'; step?: string; result?: CheckResult; error?: string }

const LOST = 'Không thấy thư mục dự án. Nếu đã dời chỗ, gỡ rồi nối lại. Lịch sử vẫn còn.';
const TRUST = 'Dự án có tệp tự chạy lệnh vừa đổi. Xem và đồng ý ở mục Được làm gì trước khi giao việc.';
const isDir = (p: string) => stat(p).then((s) => s.isDirectory(), () => false);
const dayOf = (at: number) => new Date(at).toLocaleDateString('sv');
const str = (v: unknown, max: number, message: string) => {
  const t = typeof v === 'string' ? v.trim() : '';
  return t && t.length <= max ? t : fail(message);
};

/** Trợ lý dự án: nối dự án Antigravity, giao việc, xin quyền, ghi nhớ và hoàn tác. Chỉ mở cho cửa sổ trên PC. */
export class Team {
  private readonly now: () => number;
  private readonly projects: () => Promise<Found[]>;
  private test?: Test;
  private closed = false;
  /** Tệp Z vừa ghi theo nút bấm của Owner trong lúc trợ lý đang chạy, không tính là trợ lý sửa. */
  private readonly mine = new Map<string, Set<string>>();
  private recovering: Promise<void> = Promise.resolve();

  constructor(private readonly o: TeamOptions) {
    this.now = o.now ?? Date.now;
    this.projects = o.projects ?? findProjects;
  }

  /** PC tắt giữa chừng: ghi lại tệp đã đổi, không tự chạy lại. */
  async start() {
    const cut = await this.o.store.read((b) => b.turns.filter(live).map((t) => t.id));
    if (!cut.length) return;
    await this.o.store.update((b) => {
      for (const t of b.turns) if (cut.includes(t.id)) Object.assign(t, { state: 'interrupted', ended: this.now(), error: 'Z Desk đã tắt giữa việc này.' });
    });
    this.recovering = (async () => {
      for (const id of cut) await this.compare(id, true).catch(() => this.o.log?.('Không so được tệp của việc bị dừng.'));
    })();
  }
  async close() {
    this.closed = true;
    for (const id of await this.o.store.read((b) => b.turns.filter(live).map((t) => t.id))) this.o.jobs.stopDraft(id);
    if (this.test) this.o.jobs.stopDraft(this.test.id);
    await this.recovering;
  }

  async control(op: string, p: Params): Promise<unknown> {
    if (this.closed) return fail('Dịch vụ đã dừng.');
    switch (op) {
      case 'team.view': return this.view();
      case 'team.find': return this.find();
      case 'team.look': return this.look(p);
      case 'team.link': return this.link(p);
      case 'team.sample': return this.sample();
      case 'team.unlink': return this.unlink(p);
      case 'team.trust': return this.trust(p);
      case 'team.open': return this.open(p);
      case 'team.ask': return this.ask(p);
      case 'team.new': return this.fresh(p);
      case 'team.stop': return this.stop(p);
      case 'team.resume': return this.resume(p);
      case 'team.allow': return this.allow(p);
      case 'team.revoke': return this.revoke(p);
      case 'team.note': return this.note(p);
      case 'team.note.keep': return this.keepNote(p);
      case 'team.tidy': return this.tidy(p);
      case 'team.tidy.keep': return this.keepTidy(p);
      case 'team.skill': return readSkill((await this.ready(p)).folder, p.name);
      case 'team.skill.save': return this.skill(p);
      case 'team.skill.keep': return this.keepSkill(p);
      case 'team.role': return { text: await readRole((await this.ready(p)).folder) };
      case 'team.role.save': return this.role(p);
      case 'team.diff': return this.diff(p);
      case 'team.undo': return this.undo(p);
      case 'team.held': return this.useHeld(p);
      case 'team.limits': return this.limits(p);
      case 'team.check': return this.check(p);
      case 'team.where': return this.where(p.id, p.path);
      case 'team.lock': return this.lock();
      default: return fail('Thao tác không hỗ trợ.');
    }
  }

  // ---- Xem ----

  private linkIn(b: TeamBook, id: unknown) {
    return b.links.find((l) => l.id === id && l.on) ?? fail('Trợ lý này chưa nối với dự án Antigravity.');
  }
  private turnIn(b: TeamBook, id: unknown) {
    const t = b.turns.find((t) => t.id === id) ?? fail('Không thấy việc này.');
    return { turn: t, link: this.linkIn(b, t.link) };
  }
  private async ready(p: Params): Promise<Link> {
    const link = await this.o.store.read((b) => this.linkIn(b, p.id));
    return (await isDir(link.folder)) ? link : fail(LOST);
  }
  private async gateView() {
    const view = await this.o.gate.view('antigravity');
    return { ...view, found: view.exe ?? (await findExe('antigravity', this.o.place.platform)), test: this.test };
  }

  private async view() {
    const book = await this.o.store.read((b) => b);
    const links = await Promise.all(
      book.links.filter((l) => l.on).map(async (l) => {
        const turns = book.turns.filter((t) => t.link === l.id);
        const last = turns.at(-1);
        const here = await isDir(l.folder);
        const [skills, memory] = here ? await Promise.all([listSkills(l.folder), readMemory(l.folder).catch(() => ({ items: [] }))]) : [[], { items: [] }];
        const rest = !last || last.state === 'cancelled' || (last.seen && last.state !== 'asking');
        const state = !here ? 'lost' : rest ? 'idle' : live(last) ? 'busy' : last.state;
        return {
          id: l.id, folder: l.folder, state, skills: skills.length, notes: memory.items.length,
          last: last && { text: last.text.slice(0, 160), at: last.at, files: last.undone ? 0 : (last.files ?? 0) },
        };
      }),
    );
    return { gate: await this.gateView(), links, limits: book.limits, used: this.usedToday(book) };
  }
  private usedToday = (b: TeamBook) => (b.used.day === dayOf(this.now()) ? b.used.count : 0);

  /** Dự án có trong Antigravity mà chưa nối. */
  private async find() {
    const links = await this.o.store.read((b) => b.links.filter((l) => l.on).map((l) => l.folder));
    const all = (await this.projects()).filter((f) => !links.some((l) => samePath(l, f.folder)));
    const seen = new Set<string>();
    const list = all.filter((f) => !seen.has(f.folder.toLowerCase()) && seen.add(f.folder.toLowerCase())).slice(0, 60);
    return { projects: await Promise.all(list.map(async (f) => ({ ...f, ...(await this.inspect(f.folder)) }))) };
  }
  private async inspect(folder: string) {
    try {
      const [skills, memory, role] = await Promise.all([listSkills(folder), readMemory(folder), readRole(folder)]);
      return { skills: skills.length, notes: memory.items.length, role: Boolean(role) };
    } catch {
      return { skills: 0, notes: 0, role: false };
    }
  }

  // ---- Nối ----

  private async folderOf(v: unknown) {
    const asked = str(v, 1000, 'Chọn thư mục dự án.');
    if (!path.isAbsolute(asked) || !(await isDir(asked))) return fail('Không thấy thư mục này trên PC.');
    const folder = await realpath(asked);
    const parent = path.dirname(folder);
    const broad = [process.env.USERPROFILE, process.env.HOME, process.env.SystemRoot, process.env.APPDATA, process.env.LOCALAPPDATA, process.env.ProgramFiles, process.env['ProgramFiles(x86)'], process.env.ProgramData];
    // Nối cả ổ đĩa hay thư mục người dùng là cho trợ lý sửa mọi thứ trong đó.
    if (parent === folder || broad.some((b) => b && samePath(b, folder))) return fail('Thư mục này quá rộng. Chọn đúng thư mục của dự án.');
    const mine = path.dirname(this.o.store.file);
    if (samePath(mine, folder) || !path.relative(folder, mine).startsWith('..')) return fail('Không nối được thư mục chứa dữ liệu của Z Desk.');
    return folder;
  }
  /** Xem trước một thư mục: có sẵn gì, có tệp tự chạy lệnh không. */
  private async look(p: Params) {
    const folder = await this.folderOf(p.folder);
    const found = projectAt(await this.projects(), folder);
    return { folder, name: found?.name ?? path.basename(folder), known: Boolean(found), ...(await this.inspect(folder)), auto: await autoRun(folder) };
  }
  private async link(p: Params) {
    const folder = await this.folderOf(p.folder);
    const auto = await autoRun(folder);
    if (auto.hash && p.trusted !== auto.hash) return { confirm: auto, folder };
    const name = str(p.name ?? path.basename(folder), 80, 'Đặt tên trợ lý, tối đa 80 ký tự.');
    await this.o.store.read((b) => {
      const other = b.links.find((l) => l.on && samePath(l.folder, folder));
      if (other && other.id !== p.id) fail('Thư mục này đã nối với trợ lý ' + other.name + '.');
    });
    const found = projectAt(await this.projects(), folder);
    const id = p.id === undefined ? await this.desk(name) : await this.known(p.id);
    if (p.create === true) await scaffold(folder, name);
    await this.o.store.update((b) => {
      const old = b.links.find((l) => l.id === id);
      if (old?.on) return fail('Trợ lý này đã nối rồi. Gỡ trước khi nối dự án khác.');
      const talk = uid();
      const same = old && samePath(old.folder, folder);
      const next: Link = {
        id, name, folder, on: true, trusted: auto.hash, talk, talks: {},
        ...(found ? { agy: found.id } : {}),
        // Nối lại đúng thư mục cũ thì giữ quyền đã cho. Thư mục khác thì bắt đầu lại từ đầu.
        grants: same ? old.grants : [], notes: same ? old.notes : [],
      };
      if (old) b.links[b.links.indexOf(old)] = next;
      else b.links.push(next);
    });
    return { id };
  }
  /** Tạo dự án trong Văn phòng AI để trợ lý có chỗ đứng. Trùng tên thì thêm số. */
  private async desk(name: string): Promise<string> {
    for (let n = 1; n < 30; n++) {
      const view = await this.o.office.view();
      const title = n === 1 ? name : `${name.slice(0, 75)} ${n}`;
      if (view.projects.some((v) => v.name.normalize('NFC').toLowerCase() === title.normalize('NFC').toLowerCase())) continue;
      try {
        return (await this.o.office.save({ kind: 'project', revision: view.revision, name: title, icon: 'folder', context: '' })).id;
      } catch (e) {
        if (!(e instanceof OfficeError)) throw e;
      }
    }
    return fail('Không tạo được trợ lý. Đổi tên rồi thử lại.');
  }
  private async known(id: unknown) {
    const view = await this.o.office.view();
    return view.projects.find((v) => v.id === id)?.id ?? fail('Không thấy dự án này trong Văn phòng AI.');
  }
  private async sample() {
    const folder = await makeSample(this.o.sampleRoot);
    return this.link({ folder, name: SAMPLE_NAME });
  }
  private async unlink(p: Params) {
    const ids = await this.o.store.update((b) => {
      const l = this.linkIn(b, p.id);
      l.on = false;
      return b.turns.filter((t) => t.link === l.id && live(t)).map((t) => t.id);
    });
    for (const id of ids) await this.cancel(id);
    return { unlinked: true };
  }
  private async trust(p: Params) {
    const link = await this.ready(p);
    const auto = await autoRun(link.folder);
    if (auto.hash !== (p.hash ?? '')) return fail('Tệp vừa đổi lần nữa. Xem lại rồi đồng ý.');
    await this.o.store.update((b) => void (this.linkIn(b, p.id).trusted = auto.hash));
    return { trusted: true };
  }

  private async open(p: Params) {
    const pick = (b: TeamBook) => {
      const link = this.linkIn(b, p.id);
      const all = b.turns.filter((t) => t.link === link.id);
      if (p.seen === true) for (const t of all) if (!live(t)) t.seen = true;
      return { link, turns: all, used: this.usedToday(b), limits: b.limits };
    };
    const { link, turns, used, limits } = await (p.seen === true ? this.o.store.update(pick) : this.o.store.read(pick));
    const here = await isDir(link.folder);
    const read = async <T>(run: () => Promise<T>, other: T) => (here ? run().catch(() => other) : other);
    const [skills, memory, auto] = await Promise.all([
      read(() => listSkills(link.folder), []),
      read(() => readMemory(link.folder), { items: [], chars: 0 }),
      read(() => autoRun(link.folder), { hash: '', files: [] }),
    ]);
    const meta = new Map(link.notes.map((n) => [n.text, n]));
    const shown = turns.filter((t) => t.talk === link.talk).slice(-40);
    return {
      id: link.id, name: link.name, folder: link.folder, lost: !here,
      turns: shown.map((t) => ({ ...t, steps: t.steps.slice(-6) })),
      older: turns.filter((t) => t.talk !== link.talk).slice(-20).reverse().map((t) => ({ id: t.id, text: t.text.slice(0, 160), at: t.at, state: t.state })),
      skills, notes: memory.items.map((text) => ({ text, at: meta.get(text)?.at, by: meta.get(text)?.by })), long: memory.chars > LONG_MEMORY,
      grants: link.grants.map(({ label, rule }) => ({ label, rule })),
      auto: auto.hash !== link.trusted ? auto : undefined,
      gate: await this.gateView(), used, limits,
    };
  }

  // ---- Giao việc ----

  private async open4work(link: Link) {
    if (!(await isDir(link.folder))) return fail(LOST);
    if ((await autoRun(link.folder)).hash !== link.trusted) return fail(TRUST);
    const gate = await this.o.gate.view('antigravity');
    // Gọi để lấy đúng câu báo lý do khóa.
    if (gate.state !== 'open') await this.o.gate.allowed('antigravity');
    return gate;
  }
  private async push(id: unknown, turn: Pick<Turn, 'kind' | 'text'> & Partial<Turn>) {
    await this.recovering;
    const made = await this.o.store.update((b) => {
      const link = this.linkIn(b, id);
      if (b.turns.some((t) => t.link === link.id && live(t))) return fail(link.name + ' đang làm một việc. Chờ xong hoặc bấm Dừng.');
      const day = dayOf(this.now());
      const count = this.usedToday(b);
      if (count >= b.limits.perDay) return fail(`Hôm nay đã giao đủ ${b.limits.perDay} lần. Đổi trần ở mục Dự án.`);
      b.used = { day, count: count + 1 };
      // Nhắn câu khác khi còn thẻ xin quyền nghĩa là bỏ qua thẻ đó.
      for (const t of b.turns) if (t.link === link.id && t.state === 'asking') t.state = 'done';
      for (const t of b.turns) if (t.link === link.id) t.seen = true;
      const next: Turn = { id: uid(), link: link.id, talk: link.talk, at: this.now(), state: 'queued', steps: [], ...turn };
      b.turns.push(next);
      const mine = b.turns.filter((t) => t.link === link.id);
      if (mine.length > KEEP_TURNS) {
        const drop = new Set(mine.slice(0, mine.length - KEEP_TURNS).map((t) => t.id));
        b.turns = b.turns.filter((t) => !drop.has(t.id));
      }
      return next;
    });
    this.o.jobs.enqueueDraft(made.id, (signal) => this.work(made.id, signal));
    return { id: made.id };
  }
  private async ask(p: Params) {
    const text = str(p.text, MAX_TEXT, 'Nhắn việc cần làm, tối đa 8.000 ký tự.');
    await this.open4work(await this.ready(p));
    return this.push(p.id, { kind: 'work', text });
  }
  private async fresh(p: Params) {
    await this.o.store.update((b) => {
      const link = this.linkIn(b, p.id);
      if (b.turns.some((t) => t.link === link.id && live(t))) return fail('Chờ việc đang làm xong hoặc bấm Dừng.');
      for (const t of b.turns) if (t.link === link.id && t.state === 'asking') t.state = 'done';
      link.talk = uid();
    });
    return { started: true };
  }
  private async cancel(id: string) {
    await this.o.store.update((b) => {
      const t = b.turns.find((t) => t.id === id);
      // Việc đang chạy thì hàm work ghi trạng thái sau khi tiến trình đã dừng hẳn.
      if (t?.state === 'queued') Object.assign(t, { state: 'cancelled', ended: this.now() });
    });
    this.o.jobs.stopDraft(id);
  }
  private async stop(p: Params) {
    const id = await this.o.store.read((b) => this.turnIn(b, p.turn).turn.id);
    await this.cancel(id);
    return { stopping: true };
  }
  private async resume(p: Params) {
    const { turn, link } = await this.o.store.read((b) => this.turnIn(b, p.turn));
    if (!['interrupted', 'failed', 'cancelled'].includes(turn.state) || turn.kind === 'tidy') return fail('Việc này không cần làm tiếp.');
    await this.open4work(link);
    return this.push(link.id, { kind: 'go', text: 'Việc trước bị dừng giữa chừng. Xem các tệp hiện có rồi làm tiếp việc này: ' + turn.text, once: turn.once });
  }

  /** Trả lời thẻ xin quyền. Khi mọi mục đã có câu trả lời thì trợ lý làm tiếp đúng cuộc trò chuyện cũ. */
  private async allow(p: Params) {
    const how = p.how === 'once' || p.how === 'always' || p.how === 'no' ? p.how : fail('Chọn cho hoặc không.');
    const before = await this.o.store.read((b) => this.turnIn(b, p.turn));
    if (how !== 'no') {
      const gate = await this.open4work(before.link);
      const want = before.turn.wants?.[Number(p.want)];
      if (want?.kind === 'command' && !gate.commands) return fail('Bản Antigravity trên máy này chưa cho được từng lệnh, nên phần chạy lệnh còn khóa.');
    }
    const done = await this.o.store.update((b) => {
      const { turn, link } = this.turnIn(b, p.turn);
      const want = turn.wants?.[Number(p.want)];
      if (turn.state !== 'asking' || !want || want.pick) return fail('Thẻ này đã được trả lời.');
      if (how !== 'no' && !want.rule) return fail('Z không cho được điều này.');
      want.pick = how;
      if (how === 'always' && !link.grants.some((g) => g.rule === want.rule)) link.grants.push({ rule: want.rule, label: want.label, at: this.now() });
      if (turn.wants!.some((w) => w.rule && !w.pick)) return undefined;
      turn.state = 'done';
      turn.seen = true;
      const yes = turn.wants!.filter((w) => w.pick && w.pick !== 'no');
      turn.refused = turn.wants!.filter((w) => w.pick === 'no').map((w) => w.label);
      return { link: link.id, yes, once: yes.filter((w) => w.pick === 'once').map((w) => w.rule) };
    });
    if (!done?.yes.length) return { waiting: !done };
    return this.push(done.link, { kind: 'go', text: 'Đã cho: ' + done.yes.map((w) => w.label).join('; ') + '. Làm tiếp việc đang dở.', once: done.once });
  }
  private async revoke(p: Params) {
    await this.o.store.update((b) => {
      const link = this.linkIn(b, p.id);
      link.grants = link.grants.filter((g) => g.rule !== p.rule);
    });
    return { revoked: true };
  }

  private patch(id: string, change: (t: Turn, l: Link | undefined) => void) {
    return this.o.store.update((b) => {
      const t = b.turns.find((t) => t.id === id);
      if (t) change(t, b.links.find((l) => l.id === t.link));
    });
  }

  private async work(id: string, abort: AbortSignal): Promise<void> {
    const limits = await this.o.store.read((b) => b.limits);
    const timeout = AbortSignal.timeout(limits.minutes * 60_000);
    const signal = AbortSignal.any([abort, timeout]);
    let shot = false;
    let link: Link | undefined;
    let end: Partial<Turn> = {};
    try {
      const got = await this.o.store.update((b) => {
        const t = b.turns.find((t) => t.id === id);
        const l = b.links.find((l) => l.id === t?.link && l.on);
        if (!t || t.state !== 'queued' || !l) return undefined;
        t.state = 'running';
        const refused = b.turns.filter((x) => x.talk === t.talk && x.id !== id).at(-1)?.refused;
        return { t, l, refused };
      });
      if (!got) return;
      link = got.l;
      const { t, l } = got;
      await this.open4work(l);
      const { exe, version, commands } = await this.o.gate.allowed('antigravity');
      await this.step(id, 'Chụp lại thư mục để hoàn tác được');
      const before = await this.o.shots.take(l.folder, await this.lastShot(l.id), signal).catch((e) => {
        if (e instanceof TooBig) return fail('Thư mục có quá nhiều tệp nên Z không chụp lại để hoàn tác được. Chọn thư mục nhỏ hơn.');
        if (e?.code === 'ENOSPC') return fail('Ổ đĩa không đủ chỗ để chụp lại thư mục trước khi làm.');
        throw e;
      });
      await this.o.shots.save(id, 'truoc', before);
      shot = true;
      this.mine.set(l.id, new Set());
      const ready = await prepare(this.o.plain, 'antigravity', exe, AbortSignal.any([signal, AbortSignal.timeout(60_000)]));
      if (ready.version !== version) return fail('Antigravity đã lên bản mới. Ở Văn phòng AI, bấm Kiểm tra quyền dự án.');
      const memory = t.kind === 'tidy' ? (await readMemory(l.folder)).items : [];
      const recalled = t.kind === 'work' ? (await this.o.recall?.(t.text))?.text : '';
      const prompt = t.kind === 'tidy' ? tidyPrompt(memory) : promptFor({ text: t.text, recalled, refused: got.refused });
      const allow = [...l.grants.map((g) => g.rule), ...(t.once ?? [])].filter((r) => commands || !r.startsWith('command('));
      const { reader, err } = await this.call(id, l, exe, prompt, t.kind === 'tidy' ? [] : allow, t.kind === 'tidy' ? undefined : l.talks[t.talk], signal);
      end = await this.finish(l, t, reader, err, memory);
    } catch (e) {
      const message = e instanceof RemoteError ? e.message : 'Việc dừng vì lỗi. Thử Làm tiếp.';
      if (this.closed) end = { state: 'interrupted', error: 'Z Desk đã tắt giữa việc này.' };
      else if (abort.aborted) end = { state: 'cancelled' };
      else if (timeout.aborted) end = { state: 'failed', error: `Quá ${limits.minutes} phút nên Z đã dừng.` };
      else end = { state: 'failed', error: message, login: /đăng nhập/i.test(message) };
    }
    // Dù xong, lỗi hay bị dừng, danh sách tệp phải đúng với thư mục lúc này.
    if (shot) await this.compare(id).catch(() => void (end.filesNote = 'Không so được thư mục sau việc này.'));
    if (link) this.mine.delete(link.id);
    await this.patch(id, (t) => {
      if (live(t)) Object.assign(t, end, { ended: this.now() });
    });
    await this.tidyShots().catch(() => this.o.log?.('Chưa dọn được bản chụp cũ.'));
  }

  private step(id: string, label: string) {
    return this.patch(id, (t) => {
      if (t.steps.at(-1) === label) return;
      t.steps.push(label);
      if (t.steps.length > 60) t.steps.shift();
    });
  }

  private async call(id: string, l: Link, exe: string, prompt: string, allow: string[], conversation: string | undefined, signal: AbortSignal) {
    // Ghi tiến độ thưa ra, vì mỗi lần ghi là mã hóa lại cả sổ.
    let label = '', writing: Promise<unknown> = Promise.resolve(), timer: NodeJS.Timeout | undefined;
    const show = (text: string) => {
      label = text;
      timer ??= setTimeout(() => {
        timer = undefined;
        writing = writing.then(() => this.step(id, label)).catch(() => {});
      }, 700);
    };
    try {
      for (let n = 0; ; n++) {
        const where = l.agy ? { project: l.agy } : l.byFolder ? { dir: l.folder } : { create: l.folder };
        const ctrl = new AbortController();
        const reader = new Reader(l.folder, show);
        const r = await this.o.run(exe, projectArgs(where, allow, conversation), userLine(prompt), {
          cwd: l.folder,
          signal: AbortSignal.any([signal, ctrl.signal]),
          onLine: (line) => {
            reader.line(line);
            if (reader.stop) ctrl.abort();
          },
        }).catch((e) => {
          if (reader.stop) return fail(reader.stop);
          throw e;
        });
        if (reader.stop) return fail(reader.stop);
        if (!l.agy && !l.byFolder) await this.adopt(l);
        const said = r.err + ' ' + reader.error;
        if (l.agy && wrongProject(r.err)) return fail('Antigravity không thấy dự án này nữa. Gỡ rồi nối lại.');
        if (noSession(said) && !reader.used.length && !reader.response && n < RETRY.length) {
          // Lỗi mở phiên đã có người gặp trên Windows. Lúc này chưa có bước nào chạy nên thử lại an toàn.
          show('Antigravity chưa mở được phiên, đang thử lại');
          await (this.o.wait ?? ((ms, s) => sleep(ms, undefined, { signal: s })))(RETRY[n]!, signal);
          continue;
        }
        if (outOfQuota(said)) return fail('Tài khoản Google đã hết lượt dùng Antigravity. Thử lại sau.');
        if (needsLogin(said)) return fail('Cần đăng nhập trên PC.');
        if (!reader.status || (reader.status !== 'SUCCESS' && reader.status !== 'WAITING'))
          return fail('Antigravity dừng giữa chừng. ' + (brief(reader.error || r.err) || 'Mã thoát ' + r.code + '.'));
        if (reader.conversation && conversation === undefined)
          await this.patch(id, (t, link) => {
            if (link && t.kind !== 'tidy') link.talks[t.talk] = reader.conversation;
          });
        return { reader, err: r.err };
      }
    } finally {
      clearTimeout(timer);
      await writing;
    }
  }
  /** Sau lượt tạo dự án, tìm mã mà Antigravity vừa đặt để các lượt sau mở đúng dự án đó. */
  private async adopt(l: Link) {
    const made = projectAt(await this.projects(), l.folder);
    if (made) l.agy = made.id;
    else l.byFolder = true;
    await this.o.store.update((b) => {
      const link = b.links.find((x) => x.id === l.id);
      if (link) Object.assign(link, made ? { agy: made.id } : { byFolder: true });
    });
  }

  /** Đọc câu trả lời thành phần ghi vào sổ: lời đáp, thẻ xin quyền, điều nhớ và bản soạn skill. */
  private async finish(l: Link, t: Turn, reader: Reader, err: string, memory: string[]): Promise<Partial<Turn>> {
    if (t.kind === 'tidy') {
      const items = readNotes(reader.response);
      if (!items.length) return fail('Trợ lý chưa soạn được bản gọn. Thử lại sau.');
      return { state: 'done', answer: 'Đây là bản gọn. Bấm Dùng bản gọn thì Z mới thay.', tidy: { items, was: memory, state: 'draft' } };
    }
    const said = readAnswer(reader.response);
    const wants = reader.wants(err);
    const end: Partial<Turn> = {
      state: wants.some((w) => w.rule) ? 'asking' : 'done',
      answer: said.text.slice(0, MAX_ANSWER) || (wants.length ? '' : 'Trợ lý làm xong nhưng không viết gì.'),
      ...(wants.length ? { wants } : {}),
    };
    if (t.kind === 'work') {
      const { items } = await readMemory(l.folder).catch(() => ({ items: [] }));
      const verdict = judgeNote(said.note, t.text, items);
      if (verdict.do === 'ask') end.note = { text: verdict.text, state: 'ask' };
      if (verdict.do === 'save')
        try {
          await this.write(l.id, MEMORY, () => changeMemory(l.folder, { add: verdict.text }));
          await this.o.store.update((b) => void b.links.find((x) => x.id === l.id)?.notes.push({ text: verdict.text, at: this.now(), by: 'z' }));
          end.note = { text: verdict.text, state: 'saved' };
        } catch {
          end.note = { text: verdict.text, state: 'ask' };
        }
    }
    if (said.skill) {
      const skills = await listSkills(l.folder);
      end.skill = { ...said.skill, state: 'draft', replaces: skills.some((s) => s.name === said.skill!.name) };
    }
    return end;
  }

  // ---- Tệp đã đổi ----

  private async lastShot(link: string) {
    const ids = await this.o.store.read((b) => b.turns.filter((t) => t.link === link).map((t) => t.id).reverse());
    for (const id of ids.slice(0, KEEP_SHOTS + 1)) {
      const shot = (await this.o.shots.load(id, 'sau')) ?? (await this.o.shots.load(id, 'truoc'));
      if (shot) return shot;
    }
    return undefined;
  }
  /**
   * So thư mục với bản chụp trước việc. Tệp dặn dò do trợ lý tự sửa thì trả bản cũ ngay.
   * Sau khi Z Desk tắt đột ngột thì không trả, vì có thể chính Owner đã sửa trong lúc Z Desk tắt.
   */
  private async compare(id: string, late = false) {
    const { turn, link } = await this.o.store.read((b) => {
      const turn = b.turns.find((t) => t.id === id);
      return { turn, link: b.links.find((l) => l.id === turn?.link) };
    });
    const before = turn && (await this.o.shots.load(id, 'truoc'));
    if (!turn || !link || !before || !(await isDir(link.folder))) return;
    const after = await this.o.shots.take(link.folder, before);
    await this.o.shots.save(id, 'sau', after);
    const mine = this.mine.get(link.id) ?? new Set();
    const changes = changesOf(before, after).filter((c) => !mine.has(c.p));
    const held = late ? [] : changes.filter((c) => isProtected(c.p));
    if (held.length) await this.o.shots.undo(link.folder, before, after, held, true);
    const list = changes.filter((c) => !isProtected(c.p));
    await this.patch(id, (t) => {
      t.changes = list.slice(0, MAX_LIST);
      t.files = list.length;
      if (late) t.filesNote = 'Danh sách gồm cả tệp đổi từ lúc Z Desk tắt tới lúc mở lại.';
      if (held.length) t.held = held.map((c) => c.p);
    });
  }
  private async tidyShots() {
    const keep = await this.o.store.read((b) =>
      b.turns.filter((t) => live(t) || t.at > this.now() - SHOT_DAYS * DAY).slice(-KEEP_SHOTS).map((t) => t.id),
    );
    await this.o.shots.prune(new Set(keep));
  }
  private async pair(id: string) {
    const [before, after] = await Promise.all([this.o.shots.load(id, 'truoc'), this.o.shots.load(id, 'sau')]);
    return before && after ? { before, after } : fail('Bản chụp của việc này đã được dọn. Z giữ 10 việc gần nhất, tối đa 7 ngày.');
  }
  private async diff(p: Params) {
    const { turn } = await this.o.store.read((b) => this.turnIn(b, p.turn));
    const change = [...(turn.changes ?? []), ...(turn.held ?? []).map((h): Change => ({ p: h, kind: 'edit', undo: true }))].find((c) => c.p === p.path);
    if (!change) return fail('Không thấy tệp này trong việc.');
    const { before, after } = await this.pair(turn.id);
    const side = async (files: typeof before.files) => {
      const f = files.find((f) => f.p === change.p);
      return !f ? Buffer.alloc(0) : f.h && f.s <= MAX_DIFF ? this.o.shots.read(f.h) : undefined;
    };
    const [a, b] = await Promise.all([side(before.files), side(after.files)]);
    if (!a || !b) return { binary: true, reason: 'Tệp quá lớn để xem ở đây. Mở tệp để xem.' };
    if (!isText(a) || !isText(b)) return { binary: true, reason: 'Tệp này không phải chữ thuần, như Excel hay ảnh. Mở tệp để xem.' };
    return diffLines(a.toString('utf8'), b.toString('utf8'));
  }
  private async undo(p: Params) {
    const { turn, link } = await this.o.store.read((b) => {
      const got = this.turnIn(b, p.turn);
      if (b.turns.some((t) => t.link === got.link.id && live(t))) return fail('Chờ trợ lý làm xong hoặc bấm Dừng trước khi hoàn tác.');
      return got;
    });
    if (turn.undone || !turn.files) return fail('Việc này không còn gì để hoàn tác.');
    await this.recovering;
    const { before, after } = await this.pair(turn.id);
    const result = await this.o.shots.undo(link.folder, before, after, changesOf(before, after).filter((c) => !isProtected(c.p)), p.force === true);
    if (result.changed.length) return result;
    if (!result.failed.length) await this.patch(turn.id, (t) => void (t.undone = this.now()));
    return result;
  }
  /** Owner xem rồi muốn dùng bản tệp dặn dò mà trợ lý đã sửa. */
  private async useHeld(p: Params) {
    const { turn, link } = await this.o.store.read((b) => this.turnIn(b, p.turn));
    if (!turn.held?.length) return fail('Không còn bản sửa nào đang giữ.');
    if (p.use === true) {
      const { before, after } = await this.pair(turn.id);
      const changes = changesOf(after, before).filter((c) => turn.held!.includes(c.p));
      // Đổi vai hai bản chụp: "trả về" ở đây là đưa bản của trợ lý vào lại.
      const r = await this.o.shots.undo(link.folder, after, before, changes, p.force === true);
      if (r.changed.length || r.failed.length) return r;
    }
    await this.patch(turn.id, (t) => void delete t.held);
    return { changed: [], failed: [] };
  }

  // ---- Dạy ----

  private async write(link: string, rel: string, run: () => Promise<unknown>) {
    await run();
    this.mine.get(link)?.add(rel);
  }
  private async note(p: Params) {
    const link = await this.ready(p);
    const add = p.add === undefined ? undefined : noteText(p.add);
    const old = typeof p.old === 'string' ? p.old : undefined;
    const next = p.next === undefined ? undefined : noteText(p.next);
    if (add === undefined && old === undefined) return fail('Ghi điều cần nhớ.');
    await this.write(link.id, MEMORY, () => changeMemory(link.folder, { add, old, next }));
    await this.o.store.update((b) => {
      const l = this.linkIn(b, p.id);
      l.notes = l.notes.filter((n) => n.text !== old);
      const text = add ?? next;
      if (text) l.notes.push({ text, at: this.now(), by: 'me' });
      // Điều vừa bỏ có thể là điều Z tự nhớ ở một việc đang hiện.
      for (const t of b.turns) if (t.link === l.id && t.note?.state === 'saved' && t.note.text === old) t.note.state = 'dropped';
    });
    return { saved: true };
  }
  private async keepNote(p: Params) {
    const { turn, link } = await this.o.store.read((b) => this.turnIn(b, p.turn));
    if (turn.note?.state !== 'ask') return fail('Điều này đã được trả lời.');
    if (p.accept === true) await this.note({ id: link.id, add: turn.note.text });
    await this.patch(turn.id, (t) => void (t.note!.state = p.accept === true ? 'saved' : 'dropped'));
    return { saved: p.accept === true };
  }
  private async tidy(p: Params) {
    const link = await this.ready(p);
    await this.open4work(link);
    if ((await readMemory(link.folder)).items.length < 2) return fail('Bộ nhớ còn ngắn, chưa cần rút gọn.');
    return this.push(link.id, { kind: 'tidy', text: 'Rút gọn bộ nhớ dự án' });
  }
  private async keepTidy(p: Params) {
    const { turn, link } = await this.o.store.read((b) => this.turnIn(b, p.turn));
    const t = turn.tidy;
    if (t?.state !== 'draft') return fail('Bản gọn này đã được trả lời.');
    if (p.accept === true) {
      const items = (await readMemory(link.folder)).items;
      if (JSON.stringify(items) !== JSON.stringify(t.was)) return fail('Bộ nhớ đã đổi sau khi soạn bản gọn. Rút gọn lại.');
      await this.write(link.id, MEMORY, () => changeMemory(link.folder, { all: t.items.map(noteText) }));
    }
    await this.patch(turn.id, (x) => void (x.tidy!.state = p.accept === true ? 'saved' : 'dropped'));
    return { saved: p.accept === true };
  }
  private async skill(p: Params) {
    const link = await this.ready(p);
    const saved = await saveSkill(link.folder, { name: p.name, description: p.description, body: p.body }, p.edit === true ? 'edit' : 'new');
    this.mine.get(link.id)?.add(saved.path);
    return { name: saved.name };
  }
  private async keepSkill(p: Params) {
    const { turn, link } = await this.o.store.read((b) => this.turnIn(b, p.turn));
    if (turn.skill?.state !== 'draft') return fail('Bản soạn này đã được trả lời.');
    let name = turn.skill.name;
    if (p.accept === true) {
      const draft = { name: p.name ?? turn.skill.name, description: p.description ?? turn.skill.description, body: p.body ?? turn.skill.body };
      const saved = await saveSkill(link.folder, draft, turn.skill.replaces && draft.name === turn.skill.name ? 'any' : 'new');
      this.mine.get(link.id)?.add(saved.path);
      name = saved.name;
    }
    await this.patch(turn.id, (t) => Object.assign(t.skill!, { state: p.accept === true ? 'saved' : 'dropped', name }));
    return { name };
  }
  private async role(p: Params) {
    const link = await this.ready(p);
    await this.write(link.id, ROLE, () => saveRole(link.folder, p.text));
    return { saved: true };
  }
  private async limits(p: Params) {
    const num = (v: unknown, min: number, max: number) => (Number.isInteger(v) && Number(v) >= min && Number(v) <= max ? Number(v) : fail(`Nhập số từ ${min} tới ${max}.`));
    const limits = { perDay: num(p.perDay, 1, 200), minutes: num(p.minutes, 1, 120) };
    await this.o.store.update((b) => void (b.limits = limits));
    return { saved: true };
  }

  // ---- Kiểm tra quyền ----

  private async check(p: Params) {
    if (p.cancel === true) {
      if (this.test) this.o.jobs.stopDraft(this.test.id);
      if (this.test?.state === 'queued') this.test = undefined;
      return { cancelled: true };
    }
    if (this.test && ['queued', 'running'].includes(this.test.state)) return fail('Đang kiểm tra. Chờ xong hoặc bấm Dừng.');
    const file = str(p.file ?? (await findExe('antigravity', this.o.place.platform)), 400, 'Không tự tìm thấy agy.exe. Dán đường dẫn đầy đủ.');
    const test: Test = { id: uid(), state: 'queued' };
    this.test = test;
    this.o.jobs.enqueueDraft(test.id, async (abort) => {
      test.state = 'running';
      try {
        const { place, gate, run, plain } = this.o;
        test.result = await checkProject({ place, gate, run, plain, projects: this.projects }, file, AbortSignal.any([abort, AbortSignal.timeout(900_000)]), (s) => (test.step = s));
        test.state = 'done';
      } catch (e) {
        test.state = 'failed';
        test.error = e instanceof RemoteError ? e.message : 'Chưa kiểm tra xong. Thử lại sau.';
      }
    });
    return { id: test.id };
  }
  private async lock() {
    await this.o.gate.save('antigravity', undefined);
    for (const id of await this.o.store.read((b) => b.turns.filter(live).map((t) => t.id))) await this.cancel(id);
    return { locked: true };
  }

  /** Đường dẫn thật của một tệp trong dự án, để cửa sổ PC mở thư mục chứa nó. */
  private async where(id: unknown, rel?: unknown) {
    const link = await this.ready({ id });
    if (rel === undefined) return { path: link.folder };
    const file = await guard(link.folder, str(rel, 2000, 'Chọn tệp.')).catch(() => fail('Không mở được tệp này.'));
    return (await stat(file).then(() => true, () => false)) ? { path: file } : fail('Tệp không còn ở đó.');
  }
}
