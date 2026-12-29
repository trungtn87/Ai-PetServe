import { OfficeWriter } from '../office/writer.js';
import type { OfficeStore } from '../office/store.js';
import { createHash } from 'node:crypto';
import path from 'node:path';
import type { PairedDevice, StateStore } from '../remote/state.js';
import { BookStore } from './book.js';
import { Assistants, type Options } from './service.js';
import { Telegram } from './telegram.js';
import { RemoteError } from '../remote/errors.js';
import { fail } from './report.js';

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
  readonly work?: OfficeWriter;
  private timer?: NodeJS.Timeout;
  constructor(
    private state: StateStore,
    options: Omit<Options, 'store' | 'paired'>,
    office?: OfficeStore,
  ) {
    this.desk = new Assistants({
      ...options,
      store: new BookStore(bookPath(state.file)),
      paired: async (owner) => (await state.load()).devices.some((d) => phoneOwner(d) === owner),
    });
    if (office) this.work = new OfficeWriter(this.desk, office, options);
    this.bot = new Telegram(this.desk, undefined, office, this.work);
  }
  async start() {
    await this.desk.start();
    await this.work?.revoke('restart');
    await this.bot.start();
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
    if (op.startsWith('ai.')) {
      if (!this.work) return fail('Chưa có sổ văn phòng.');
      try { return await this.work.control(op,p); }
      catch (e) {
        if (e instanceof RemoteError) throw e;
        return fail('Không thao tác được với bản nháp. Kiểm tra sổ văn phòng trên PC.');
      }
    }
    if (op.startsWith('group.')) {
      const result = await this.bot.control(op, p);
      return { ...result, status: this.bot.status };
    }
    if (op.startsWith('bot.')) return this.bot.control(op, p);
    const r = await this.desk.request('pc', op, p);
    if (op === 'configure') { await this.work?.revoke(); await this.bot.start(); }
    if (op === 'settings') {
      r.bot.status = this.bot.status;
      r.devices = (await this.state.load()).devices.map((d) => ({ name: d.name, target: phoneOwner(d) }));
    }
    return r;
  }
  async close() {
    clearInterval(this.timer);
    await this.bot.close();
    await this.work?.revoke('close');
    await this.desk.close();
  }
}
export const unavailable = () => fail('Không mở được sổ trợ lý. Kiểm tra tài khoản Windows trước khi thử lại.');
