import type { OfficeStore } from '../office/store.js';
import { createHash } from 'node:crypto';
import path from 'node:path';
import type { PairedDevice, StateStore } from '../remote/state.js';
import { BookStore } from './book.js';
import { Assistants, type Options } from './service.js';
import { Telegram } from './telegram.js';
import { fail } from './report.js';
import { execute } from './cli.js';
import { windowsPlace } from './gate.js';
import { runAgy } from '../team/agy.js';
import { TeamStore } from '../team/book.js';
import { projectGate, projectPlace } from '../team/check.js';
import { Team, type TeamOptions } from '../team/service.js';
import { Shots } from '../team/shots.js';

export const phoneOwner = (device: PairedDevice) =>
  'phone:' +
  createHash('sha256')
    .update(JSON.stringify([device.id, device.pairedAt, device.signKey]))
    .digest('hex');

export function bookPath(stateFile: string) {
  const key = createHash('sha256').update(path.resolve(stateFile).toLowerCase()).digest('hex');
  return process.platform === 'win32' && process.env.LOCALAPPDATA
    ? path.join(process.env.LOCALAPPDATA, 'PetServe', 'ZDesk', key, 'assistants.v1')
    : stateFile + '.assistants';
}

export class AssistantRuntime {
  readonly desk: Assistants;
  readonly bot: Telegram;
  /** Trợ lý dự án. Chỉ cửa sổ PC gọi được, điện thoại và Telegram chưa có đường vào. */
  readonly team?: Team;
  private timer?: NodeJS.Timeout;
  constructor(
    private state: StateStore,
    options: Omit<Options, 'store' | 'paired'>,
    office?: OfficeStore,
    team?: Partial<TeamOptions>,
  ) {
    this.desk = new Assistants({
      ...options,
      store: new BookStore(bookPath(state.file)),
      paired: async (owner) => (await state.load()).devices.some((d) => phoneOwner(d) === owner),
    });
    this.bot = new Telegram(this.desk, undefined, office);
    if (office) {
      const base = bookPath(state.file);
      const place = projectPlace(windowsPlace());
      this.team = new Team({
        store: new TeamStore(base + '.du-an'), shots: new Shots(base + '.ban-chup'), jobs: options.jobs, office,
        place, gate: projectGate(place), run: runAgy, plain: execute, recall: options.recall, now: options.now, ...team,
      });
    }
  }
  async start() {
    await this.desk.start();
    await this.bot.start();
    await this.team?.start();
    this.timer = setInterval(() => void this.desk.revoke().catch(() => {}), 2000);
    this.timer.unref();
  }
  async control(p: Record<string, unknown>) {
    const op = String(p.op);
    if (op === 'forward') {
      const target = (await this.state.load()).devices.find((d) => phoneOwner(d) === p.target);
      if (!target) return fail('Thiết bị đã gỡ ghép.');
      return this.desk.store.update((b) => {
        const a = b.proposals.find((a) => a.id === p.id && a.owner === b.bot.pair?.owner && a.expires > this.desk.now());
        if (!a) return fail('Đề nghị đã hết hạn.');
        a.target = phoneOwner(target);
        return { sent: true };
      });
    }
    if (op.startsWith('group.')) {
      const result = await this.bot.control(op, p);
      return { ...result, status: this.bot.status };
    }
    if (op.startsWith('talk.')) return this.desk.conversation ? this.desk.conversation.control(op, p) : fail('Z Desk trên máy này chưa bật Điều Z nhớ.');
    if (op.startsWith('team.')) return this.team ? this.team.control(op, p) : fail('Z Desk trên máy này chưa có Văn phòng AI.');
    if (op.startsWith('bot.')) return this.bot.control(op, p);
    const r = await this.desk.request('pc', op, p);
    if (op === 'configure') await this.bot.start();
    if (op === 'settings') {
      r.bot.status = this.bot.status;
      r.devices = (await this.state.load()).devices.map((d) => ({ name: d.name, target: phoneOwner(d) }));
    }
    return r;
  }
  async close() {
    clearInterval(this.timer);
    await this.bot.close();
    await this.team?.close();
    await this.desk.close();
  }
}
export const unavailable = () => fail('Không mở được sổ trợ lý. Kiểm tra tài khoản Windows trước khi thử lại.');
