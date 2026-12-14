import { McpConnection, ZDeskError } from '../mcpHost.js';
import { UsageError, type FeatureUi, type UiContext } from './types.js';

async function serverOf(ctx: UiContext, name: unknown) {
  const config = await ctx.config();
  const server = typeof name === 'string' ? config.servers.get(name) : undefined;
  if (!server) throw new UsageError(`Không có server "${String(name)}" trong tệp cấu hình.`);
  return server;
}

export const mcpUi: FeatureUi = {
  label: 'MCP server',
  actions: (ctx) => ({
    servers: async () => {
      const config = await ctx.config();
      return [...config.servers.values()].map((s) => ({ name: s.name, command: [s.command, ...s.args].join(' '), allowWriteTools: s.allowWriteTools }));
    },
    check: async (body) => {
      const server = await serverOf(ctx, body.server);
      let connection: McpConnection | undefined;
      try {
        connection = await McpConnection.open(server);
        const tools = await connection.listTools();
        return { ok: true, tools: tools.length, readOnly: tools.filter((t) => t.readOnly).length };
      } catch (error) {
        if (!(error instanceof ZDeskError)) throw error;
        return { ok: false, error: error.message, detail: error.detail ?? '' };
      } finally {
        await connection?.close();
      }
    },
    tools: async (body) => {
      const connection = await McpConnection.open(await serverOf(ctx, body.server));
      try {
        return (await connection.listTools()).map((t) => ({
          name: t.name,
          access: t.readOnly ? 'read' : t.allowed ? 'allowed' : 'blocked',
          description: t.description.split('\n')[0] ?? '',
        }));
      } finally {
        await connection.close();
      }
    },
  }),
  script: String.raw`
ZDesk.panel('mcp', async function (el, kit) {
  const servers = await kit.call('servers');
  if (servers.length === 0) {
    el.append(kit.message('Chưa có MCP server nào trong tệp cấu hình. Thêm vào mục "servers" rồi bấm Làm mới.', 'warn'));
    return;
  }
  const marks = { read: ['chỉ đọc', 'good'], allowed: ['ghi, đã cho phép', 'warn'], blocked: ['ghi, chưa cho phép', ''] };
  servers.forEach(function (s) {
    const c = kit.card(s.name);
    const state = kit.h('span');
    c.head.append(state);
    c.body.append(kit.h('p', { class: 'mono sub' }, s.command));
    const result = kit.h('div');
    async function check() {
      state.replaceChildren(kit.badge('Đang kiểm tra…'));
      const r = await kit.call('check', { server: s.name });
      if (r.ok) {
        state.replaceChildren(kit.badge('Chạy được', 'good'));
        result.replaceChildren(kit.message(r.tools + ' công cụ, ' + r.readOnly + ' chỉ đọc.', 'good'));
      } else {
        state.replaceChildren(kit.badge('Lỗi', 'bad'));
        result.replaceChildren(kit.message(r.error + (r.detail ? '\n' + r.detail : ''), 'bad'));
      }
    }
    const actions = kit.h('div', { class: 'actions' },
      kit.button('Kiểm tra', check),
      kit.button('Xem công cụ', async function () {
        const tools = await kit.call('tools', { server: s.name });
        const rows = tools.map(function (t) {
          const m = marks[t.access];
          return kit.h('tr', null, kit.h('td', { class: 'mono' }, t.name), kit.h('td', null, kit.badge(m[0], m[1])), kit.h('td', null, t.description));
        });
        result.replaceChildren(tools.length === 0 ? kit.message('Server không có công cụ nào.') :
          kit.h('table', null, kit.h('tr', null, kit.h('th', null, 'Công cụ'), kit.h('th', null, 'Quyền'), kit.h('th', null, 'Mô tả')), rows));
      }, 'ghost'));
    c.body.append(actions, result);
    el.append(c.el);
    check().catch(function (e) { state.replaceChildren(kit.badge('Lỗi', 'bad')); result.replaceChildren(kit.message(e.message, 'bad')); });
  });
  el.append(kit.message('Công cụ ghi chỉ gọi được khi bạn thêm tên nó vào allowWriteTools của server trong tệp cấu hình.'));
});
`,
};
