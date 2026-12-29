import { randomBytes } from 'node:crypto';
import { type GroupLink, uid } from './book.js';
import { fail } from './report.js';
import type { Assistants } from './service.js';
import type { OfficeStore } from '../office/store.js';
import { writerConfig, type OfficeWriter } from '../office/writer.js';
import { qrMatrix } from '../ui/qr.js';
import { serializeFile } from '../serialize.js';

const active = (link: GroupLink, now: number) => link.state === 'linked' || link.expires > now;
const bound = (link: GroupLink, chat: number) =>
  (link.state === 'linked' ? link.group : link.candidate)?.chat === chat;
const stale = () => fail('Liên kết đã thay đổi hoặc hết hạn. Bấm Làm mới rồi thử lại.');

// Một bot, một vòng getUpdates. Kênh nhóm chỉ ghi Hộp việc của văn phòng.
// Không truyền tin nhắn nhóm vào luồng báo cáo, nút duyệt hay giao việc có công cụ.
export class TelegramGroups {
  constructor(private desk: Assistants, private office: OfficeStore, private work?: OfficeWriter) {}

  // Xếp lần lượt cả lệnh ngắt từ PC và lần ghi sổ từ getUpdates.
  private ordered<T>(run: () => Promise<T>) {
    return serializeFile(this.desk.store.file + '.group-events', run);
  }

  control(op: string, p: Record<string, unknown>) {
    return this.ordered(async () => {
      const projectId = p.projectId;
      if (typeof projectId !== 'string' || !projectId) return stale();
      const now = this.desk.now();
      if (op === 'group.status') {
        const status = await this.desk.store.read(({ settings, bot }) => ({
          writer: this.work ? writerConfig(settings) : undefined,
          enabled: settings.enabled, protected: this.desk.store.protected,
          paired: !!bot.pair, name: bot.name, canJoin: bot.canJoinGroups !== false,
          link: bot.groups?.find(l => l.projectId === projectId && active(l, now)),
        }));
        const pending = status.link;
        const url = status.name && /^[a-z0-9_]+$/i.test(status.name) && pending?.state === 'waiting' && !pending.candidate
          ? 'https://t.me/' + status.name + '?startgroup=' + pending.code : undefined;
        return { ...status, url, qr: url ? qrMatrix(url) : undefined };
      }
      if (op === 'group.begin' || op === 'group.confirm') {
        // Luôn kiểm tra đúng sổ của tiến trình nền, kể cả khi mở hai cấu hình.
        const office = await this.office.view().catch(() => fail('Không mở được sổ văn phòng.'));
        if (!office.projects.some(v => v.id === projectId)) return fail('Kiểm tra cấu hình đang chạy nền và dự án đã chọn.');
      }
      const result = await this.desk.store.update(({ settings, bot }) => {
        if (!settings.enabled || !this.desk.store.protected || !bot.pair || !bot.token || !bot.name)
          return fail('Ghép bot Telegram riêng trên PC trước.');
        const at = this.desk.now();
        const links = bot.groups = (bot.groups ?? []).filter(l => active(l, at));
        const current = links.find(l => l.projectId === projectId);
        if (op === 'group.begin') {
          if (current) return stale();
          if (bot.canJoinGroups === false) return fail('Bật quyền tham gia nhóm của bot trong BotFather rồi ghép lại.');
          links.push({ id: uid(), projectId, state: 'waiting', since: Math.floor(at / 1000),
            code: randomBytes(9).toString('base64url'), expires: at + 5 * 60_000 });
        } else {
          if (!current || current.id !== p.id) return stale();
          if (op === 'group.unlink') {
            bot.groups = links.filter(l => l !== current);
          } else if (op === 'group.auto') {
            if (current.state !== 'linked' || !this.work || typeof p.enabled !== 'boolean') return stale();
            if (p.enabled) {
              if (p.revision !== settings.revision || current.auto) return stale();
              if (!writerConfig(settings).enabled) return fail('Chọn mô hình trong Việc → Kết nối trước.');
              current.auto = { id: uid(), revision: settings.revision, since: Math.floor(at / 1000) + 1 };
            } else {
              if (current.auto?.id !== p.autoId) return stale();
              delete current.auto;
            }
          } else if (op === 'group.confirm') {
            if (current.state !== 'waiting' || !current.candidate || current.candidate.chat !== p.chat) return stale();
            const group = current.candidate;
            if (links.some(l => l !== current && bound(l, group.chat))) return stale();
            links.splice(links.indexOf(current), 1, { state: 'linked', id: uid(), projectId,
              since: Math.floor(at / 1000), group });
          } else return fail('Thao tác ghép nhóm không hợp lệ.');
        }
        return { saved: true };
      });
      if (op === 'group.unlink' || op === 'group.auto') await this.work?.revoke();
      return result;
    });
  }

  removed(botId: number, chat: number) {
    return this.ordered(async () => {
      if (!Number.isSafeInteger(chat) || chat >= 0) return;
      if (await this.desk.store.read(b => b.bot.groups?.some(l => bound(l, chat))))
        await this.desk.store.update(({ bot }) => {
          if (bot.botId === botId) bot.groups = bot.groups?.filter(l => !bound(l, chat));
        });
      await this.work?.revoke();
    });
  }

  receive(botId: number, msg: any, reply: (text: string) => Promise<void>) {
    return this.ordered(async () => {
      const bot = await this.desk.store.read(b => b.settings.enabled ? b.bot : undefined);
      const now = this.desk.now();
      const chat = msg.chat.id;
      if (!bot?.pair || !bot.token || bot.botId !== botId || !this.desk.store.protected ||
        !Number.isSafeInteger(chat) || chat >= 0 || !Number.isSafeInteger(msg.message_id) || msg.message_id < 1 ||
        !Number.isSafeInteger(msg.date) || msg.date < (bot.since ?? 0) || msg.date * 1000 > now + 60_000 ||
        msg.from?.id !== bot.pair.user || msg.from.is_bot !== false || msg.sender_chat ||
        msg.forward_origin || msg.forward_date || msg.forward_from || msg.is_automatic_forward ||
        msg.edit_date || msg.via_bot || typeof msg.text !== 'string') return;
      const command = /^\/(start|ghep|giao)(?:@([a-zA-Z0-9_]+))?(?:\s+([\s\S]*))?$/u.exec(msg.text.trim());
      if (!command || (command[2] && command[2].toLowerCase() !== bot.name?.toLowerCase())) return;
      const body = command[3]?.trim() ?? '';
      const links = bot.groups?.filter(l => active(l, now)) ?? [];
      if (command[1] !== 'giao') {
        const invite = links.find(l => l.state === 'waiting' && l.code === body);
        if (!invite || invite.state !== 'waiting' || invite.candidate || msg.date < invite.since) return;
        if (links.some(l => bound(l, chat))) return reply('Nhóm đã được chọn. Kiểm tra liên kết trên PC.');
        const title = String(msg.chat.title || 'Nhóm Telegram').slice(0, 128);
        const saved = await this.desk.store.update(b => {
          const current = b.bot.groups?.find(l => l.id === invite.id);
          if (b.bot.pair?.owner !== bot.pair?.owner || current?.state !== 'waiting' ||
              current.expires <= this.desk.now() || current.candidate) return false;
          current.candidate = { chat, title };
          return true;
        });
        if (saved) await reply('Đã nhận yêu cầu ghép. Xác nhận nhóm ' + chat + ' trên PC trong thời hạn của mã.');
        return;
      }

      const link = links.find(l => l.state === 'linked' && l.group.chat === chat);
      if (!link || link.state !== 'linked' || msg.date < link.since) return;
      if (now - msg.date * 1000 > 600_000) return reply('Tin đã quá 10 phút. Gửi lại /giao nếu bạn vẫn cần.');
      const result = await this.office.receive({ botId, projectId: link.projectId, chat, message: msg.message_id, body })
        .catch(() => fail('Chưa ghi được việc vào sổ văn phòng. Kiểm tra tệp dữ liệu trên PC. Z sẽ thử lại.'));
      if (result.duplicate) return;
      if (result.error) return reply(result.error);
      if (result.member && link.auto && this.work && msg.date >= link.auto.since) {
        const queued = await this.work.fromGroup(link.projectId, result.id!, {
          autoId: link.auto.id, hash: result.hash!,
        }).catch(() => undefined);
        return reply('Đã giao cho ' + result.member + (queued
          ? '. Đã xếp hàng soạn nháp. Xem và duyệt trên PC.'
          : '. Chưa tự soạn được. Mở Hộp việc trên PC để kiểm tra.'));
      }
      await reply(result.member ? 'Đã giao cho ' + result.member + '.' : 'Đã lưu vào Hộp việc. Chọn người phụ trách trên PC.');
    });
  }
}
