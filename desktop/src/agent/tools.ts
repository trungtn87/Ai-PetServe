import type { ServerConfig } from '../config.js';
import { McpConnection, ZDeskError } from '../mcpHost.js';
import { label, type PowerController, type PowerKind } from '../remote/power.js';
import { RemoteError } from '../remote/errors.js';
import type { ToolSpec } from './types.js';

/** read: chạy ngay. write và power: chờ Owner duyệt. */
export type ToolKind = 'read' | 'write' | 'power';

export interface ToolRun {
  output: string;
  isError: boolean;
  /** Ghi chú riêng cho Owner, hiện trên thẻ việc nhưng không đưa cho AI (ví dụ ID UltraViewer). */
  ownerNote?: string;
}

export interface AgentTool {
  spec: ToolSpec;
  kind: ToolKind;
  /** Chỉ Claude được nhận mô tả, tham số và kết quả của công cụ riêng tư. */
  private: boolean;
  /** Tên hiển thị cho Owner, ví dụ "notes › add_note" hoặc "Tắt máy". */
  title: string;
  run: (args: Record<string, unknown>, signal: AbortSignal) => Promise<ToolRun>;
}

export const MAX_TOOL_OUTPUT = 8000;
const NAME_PATTERN = /^[A-Za-z][A-Za-z0-9_-]{0,63}$/;

/** Cắt kết quả dài, đánh dấu rõ là đã cắt để AI không tưởng là đủ. */
export function truncate(text: string, max = MAX_TOOL_OUTPUT): string {
  if (text.length <= max) return text;
  return `${text.slice(0, max)}\n[Z Desk đã cắt bớt: kết quả dài ${text.length} ký tự, chỉ giữ ${max} ký tự đầu.]`;
}

/** Tên công cụ hợp lệ cho cả Gemini và Claude: chữ, số, "_" và "-", tối đa 64 ký tự. */
export function toolName(server: string, tool: string, taken: Set<string>): string {
  const clean = (s: string) => s.replace(/[^A-Za-z0-9_-]/g, '_');
  let name = `${clean(server)}__${clean(tool)}`;
  if (!/^[A-Za-z]/.test(name)) name = `t_${name}`;
  if (!NAME_PATTERN.test(name) || taken.has(name)) {
    let n = taken.size + 1;
    const base = clean(tool).replace(/^[^A-Za-z]+/, '').slice(0, 50) || 'tool';
    do name = `t${n++}_${base}`; while (taken.has(name));
  }
  taken.add(name);
  return name;
}

function schemaOf(input: Record<string, unknown>): Record<string, unknown> {
  const { $schema: _ignored, ...rest } = input;
  return rest.type === 'object' ? rest : { type: 'object', properties: {} };
}

export interface BuiltinDeps {
  power: PowerController;
  /** Mở UltraViewer và đọc ID. Không đọc mật khẩu. */
  openRemote: () => Promise<{ provider: string; id: string }>;
  deskName: string;
  now?: () => number;
  /** Xếp một tin sang điện thoại. Không có thì không có công cụ desk_notify_phone. */
  notify?: (input: { tieuDe: string; noiDung: string; gap: boolean }) => Promise<'moi' | 'gop' | 'gioi-han'>;
}

/** Công cụ có sẵn của Z Desk, không cần MCP server. */
export function builtinTools(deps: BuiltinDeps): AgentTool[] {
  const now = deps.now ?? Date.now;
  const empty = { type: 'object', properties: {} };
  const powerTool = (kind: PowerKind, title: string): AgentTool => ({
    spec: { name: `desk_power_${kind}`, description: `${title} sau một phút chờ (hủy được). Owner phải duyệt trước khi chạy.`, schema: empty },
    kind: 'power',
    private: false,
    title,
    run: async () => {
      try {
        const pending = await deps.power.schedule(kind);
        return { output: `Đã hẹn ${label(kind)} lúc ${new Date(pending.at).toLocaleTimeString('vi-VN')}.`, isError: false };
      } catch (error) {
        if (error instanceof RemoteError) return { output: error.message, isError: true };
        throw error;
      }
    },
  });
  return [
    {
      spec: { name: 'desk_info', description: 'Xem tên máy, giờ trên máy và lệnh tắt/khởi động lại đang chờ (nếu có).', schema: empty },
      kind: 'read',
      private: false,
      title: 'Xem thông tin máy',
      run: async () => {
        const pending = deps.power.pending();
        const lines = [
          `Tên máy: ${deps.deskName}`,
          `Giờ trên máy: ${new Date(now()).toLocaleString('vi-VN')}`,
          pending ? `Đang chờ ${label(pending.kind)} lúc ${new Date(pending.at).toLocaleTimeString('vi-VN')}.` : 'Không có lệnh nguồn nào đang chờ.',
        ];
        return { output: lines.join('\n'), isError: false };
      },
    },
    {
      spec: {
        name: 'desk_open_remote',
        description: 'Mở UltraViewer trên máy để Owner kết nối từ xa. ID được gửi riêng cho Owner, công cụ này không trả ID.',
        schema: empty,
      },
      kind: 'write',
      private: false,
      title: 'Mở UltraViewer',
      run: async () => {
        try {
          const opened = await deps.openRemote();
          const name = opened.provider === 'rustdesk' ? 'RustDesk' : 'UltraViewer';
          return { output: `Đã mở ${name}. ID đã được gửi riêng cho Owner.`, isError: false, ownerNote: `ID ${name}: ${opened.id}` };
        } catch (error) {
          if (error instanceof RemoteError) return { output: error.message, isError: true };
          throw error;
        }
      },
    },
    ...(deps.notify ? [notifyTool(deps.notify)] : []),
    powerTool('shutdown', 'Tắt máy'),
    powerTool('restart', 'Khởi động lại máy'),
    powerTool('sleep', 'Cho máy ngủ'),
    {
      spec: { name: 'desk_power_cancel', description: 'Hủy lệnh tắt, khởi động lại hoặc ngủ đang chờ.', schema: empty },
      kind: 'read',
      private: false,
      title: 'Hủy lệnh nguồn',
      run: async () => {
        try {
          const kind = await deps.power.cancel();
          return { output: `Đã hủy lệnh ${label(kind)}.`, isError: false };
        } catch (error) {
          if (error instanceof RemoteError) return { output: error.message, isError: true };
          throw error;
        }
      },
    },
  ];
}

function notifyTool(notify: NonNullable<BuiltinDeps['notify']>): AgentTool {
  return {
    spec: {
      name: 'desk_notify_phone',
      description:
        'Gửi một thông báo chữ sang điện thoại của Owner (hiện trong tối đa 15 phút). Dùng khi Owner dặn "xong thì báo mình". ' +
        'Chỉ là chữ thường, không kèm link hay lệnh; không đưa số tài khoản, mật khẩu, mã OTP vào tin. Đặt gap chỉ khi thật sự khẩn.',
      schema: {
        type: 'object',
        properties: {
          tieu_de: { type: 'string', description: 'Tiêu đề, tối đa 60 ký tự.' },
          noi_dung: { type: 'string', description: 'Nội dung, tối đa 300 ký tự.' },
          gap: { type: 'boolean', description: 'true: báo gấp, đi cả trong giờ yên lặng 22:00–7:00.' },
        },
        required: ['tieu_de'],
      },
    },
    kind: 'read',
    private: false,
    title: 'Báo điện thoại',
    run: async (args) => {
      const tieuDe = typeof args.tieu_de === 'string' ? args.tieu_de : '';
      if (!tieuDe.trim()) return { output: 'Thiếu tieu_de.', isError: true };
      try {
        const status = await notify({ tieuDe, noiDung: typeof args.noi_dung === 'string' ? args.noi_dung : '', gap: args.gap === true });
        const text = status === 'gioi-han' ? 'Chưa gửi: nguồn này đã gửi đủ 6 tin trong một giờ.' : 'Đã xếp tin chờ điện thoại lấy (tối đa 15 phút).';
        return { output: text, isError: status === 'gioi-han' };
      } catch (error) {
        return { output: error instanceof Error ? error.message : String(error), isError: true };
      }
    },
  };
}

export interface ToolBox {
  tools: AgentTool[];
  /** Kể cả khi server riêng tư chỉ để lại thông báo lỗi trong notes. */
  hasPrivateServer: boolean;
  /** Server không mở được, báo cho AI và Owner. */
  notes: string[];
  close: () => Promise<void>;
}

export type Opener = (config: ServerConfig, signal?: AbortSignal) => Promise<McpConnection>;

/**
 * Mở các MCP server cho một việc, lấy công cụ được phép:
 * - công cụ server khai báo chỉ đọc: AI gọi thẳng;
 * - công cụ Owner ghi trong allowWriteTools: AI gọi được nhưng phải chờ Owner duyệt;
 * - công cụ còn lại: AI không thấy.
 * Server không mở được thì bỏ qua và ghi chú, việc vẫn chạy với công cụ còn lại.
 */
export async function openToolBox(servers: Iterable<ServerConfig>, builtins: AgentTool[], open: Opener = McpConnection.open, signal?: AbortSignal): Promise<ToolBox> {
  const taken = new Set(builtins.map((t) => t.spec.name));
  const tools: AgentTool[] = [...builtins];
  const notes: string[] = [];
  const connections: McpConnection[] = [];
  const close = async () => {
    await Promise.all(connections.map((c) => c.close()));
  };
  let hasPrivateServer = false;
  for (const server of servers) {
    if (signal?.aborted) break;
    if (server.private) hasPrivateServer = true;
    let connection: McpConnection;
    try {
      connection = await open(server, signal);
    } catch (error) {
      notes.push(`Không mở được MCP server "${server.name}": ${error instanceof Error ? error.message : String(error)}`);
      continue;
    }
    connections.push(connection);
    let infos;
    try {
      infos = await connection.listTools(signal);
    } catch (error) {
      notes.push(`MCP server "${server.name}" không liệt kê được công cụ: ${error instanceof Error ? error.message : String(error)}`);
      continue;
    }
    for (const info of infos) {
      if (!info.allowed) continue;
      const name = toolName(server.name, info.name, taken);
      tools.push({
        spec: { name, description: (info.description || info.name).slice(0, 1000), schema: schemaOf(info.inputSchema) },
        kind: info.readOnly ? 'read' : 'write',
        private: server.private,
        title: `${server.name} › ${info.name}`,
        run: async (args, signal) => {
          try {
            const result = await connection.callTool(info.name, args, signal);
            return { output: result.text || (result.isError ? 'Công cụ báo lỗi, không kèm nội dung.' : '(trống)'), isError: result.isError };
          } catch (error) {
            if (error instanceof ZDeskError) return { output: error.message, isError: true };
            throw error;
          }
        },
      });
    }
  }
  if (signal?.aborted) {
    await close();
    signal.throwIfAborted();
  }
  return { tools, hasPrivateServer, notes, close };
}
