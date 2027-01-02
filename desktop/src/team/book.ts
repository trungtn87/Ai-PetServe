import { Sealed } from '../assistants/book.js';
import type { Protector } from '../agent/secrets.js';
import type { Want } from './agy.js';
import type { SkillText } from './kit.js';
import type { Change } from './shots.js';

/** Một trợ lý: một dự án trong Văn phòng AI nối với một thư mục dự án Antigravity. */
export interface Link {
  /** Mã dự án trong Văn phòng AI. */
  id: string;
  name: string;
  folder: string;
  on: boolean;
  /** Mã dự án của Antigravity. Thiếu thì lượt đầu tạo dự án cho thư mục này. */
  agy?: string;
  /** Antigravity không cho biết mã sau khi tạo, nên các lượt sau chỉ mở theo thư mục. */
  byFolder?: boolean;
  /** Dấu của các tệp tự chạy lệnh mà Owner đã xem và đồng ý. */
  trusted: string;
  /** Luật "luôn cho" của riêng dự án này. */
  grants: { rule: string; label: string; at: number }[];
  /** Cuộc trò chuyện đang mở. */
  talk: string;
  /** Mã cuộc trò chuyện bên Antigravity theo từng cuộc của Z. */
  talks: Record<string, string>;
  /** Ngày ghi và ai ghi từng điều nhớ. Nội dung thật nằm trong tệp của dự án. */
  notes: { text: string; at: number; by: 'z' | 'me' }[];
}
export type State = 'queued' | 'running' | 'asking' | 'done' | 'failed' | 'cancelled' | 'interrupted';
export interface Turn {
  id: string;
  link: string;
  talk: string;
  kind: 'work' | 'go' | 'tidy';
  text: string;
  at: number;
  ended?: number;
  state: State;
  steps: string[];
  answer?: string;
  error?: string;
  /** Cần đăng nhập lại trên PC. */
  login?: boolean;
  wants?: (Want & { pick?: 'once' | 'always' | 'no' })[];
  /** Luật chỉ dùng cho lượt này. */
  once?: string[];
  /** Tên các điều vừa bị từ chối, báo cho trợ lý ở lượt sau. */
  refused?: string[];
  changes?: Change[];
  /** Số tệp đã đổi. `changes` chỉ giữ phần đầu để hiện. */
  files?: number;
  /** Điều cần biết về danh sách tệp. */
  filesNote?: string;
  undone?: number;
  /** Tệp dặn dò mà trợ lý tự sửa, Z đã trả bản cũ. */
  held?: string[];
  note?: { text: string; state: 'saved' | 'ask' | 'dropped' };
  skill?: SkillText & { state: 'draft' | 'saved' | 'dropped'; replaces: boolean };
  tidy?: { items: string[]; was: string[]; state: 'draft' | 'saved' | 'dropped' };
  seen?: boolean;
}
export interface TeamBook {
  v: 1;
  links: Link[];
  turns: Turn[];
  limits: { perDay: number; minutes: number };
  used: { day: string; count: number };
}
export const live = (t: Turn) => t.state === 'queued' || t.state === 'running';

export class TeamStore extends Sealed<TeamBook> {
  constructor(file: string, protection?: Protector) {
    super(file, () => ({ v: 1, links: [], turns: [], limits: { perDay: 30, minutes: 30 }, used: { day: '', count: 0 } }), protection);
  }
}
