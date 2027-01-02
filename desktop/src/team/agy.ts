import { realpathSync } from 'node:fs';
import path from 'node:path';
import { launch, type Launch, type Ran } from '../assistants/cli.js';

/** Gọi Antigravity CLI cho một dự án. Nhánh này có công cụ, tách hẳn nhánh hỏi đáp không công cụ ở assistants/cli.ts. */
export type Run = (exe: string, args: string[], input: string, options: Omit<Launch, 'env' | 'limit'>) => Promise<Ran>;

/** Script của dự án cần PATH và cấu hình của người dùng, nhưng không cần khóa của chương trình khác. */
export function projectEnv(source: NodeJS.ProcessEnv = process.env): NodeJS.ProcessEnv {
  return Object.fromEntries(Object.entries(source).filter(([k]) => !/key|token|secret|passw|credential/i.test(k) && !/^(?:ZDESK|NODE_OPTIONS)/i.test(k)));
}
export const runAgy: Run = (exe, args, input, options) =>
  launch(exe, args, input, { ...options, env: projectEnv(), limit: 64 * 1024 * 1024 });

/** Tệp quyết định trợ lý được dặn gì và được làm gì. Trợ lý chỉ được đề nghị, Owner mới sửa. */
export const PROTECTED = ['AGENTS.md', 'GEMINI.md', '.agents', '.agent', '.gemini', '.antigravity'];
export const isProtected = (rel: string) => {
  const parts = rel.toLowerCase().split('/');
  return PROTECTED.some((p) => parts.includes(p.toLowerCase()));
};

/** Quyền của từng lượt. Lệnh nào chưa có trong `allow` thì CLI từ chối và Z hiện thẻ xin. */
export function projectRules(allow: string[] = []) {
  return JSON.stringify({
    agentMode: 'accept-edits',
    toolPermission: 'request-review',
    // Lớp cách ly tự cho lệnh chạy mà không hỏi, nên tắt để mọi lệnh đều phải xin.
    enableTerminalSandbox: false,
    allowNonWorkspaceAccess: false,
    permissions: { allow, ask: [], deny: PROTECTED.map((p) => `write_file(${p})`) },
  });
}
export type Where = { project: string } | { create: string } | { dir: string };
export function projectArgs(where: Where, allow: string[] = [], conversation?: string) {
  return [
    '--no-server',
    '--settings',
    projectRules(allow),
    ...('project' in where ? ['--project', where.project] : 'create' in where ? ['--new-project', '--add-dir', where.create] : ['--add-dir', where.dir]),
    ...(conversation ? ['--conversation', conversation] : []),
    '--input-format',
    'stream-json',
    '--output-format',
    'stream-json',
  ];
}
export const userLine = (text: string) => JSON.stringify({ event: 'user', message: { content: text } }) + '\n';

export interface Want {
  kind: 'command' | 'web' | 'mcp' | 'outside' | 'protected' | 'other';
  /** Luật đúng dạng của Antigravity. Trống nghĩa là không cho được từ Z. */
  rule: string;
  label: string;
}

const real = (p: string) => {
  try {
    return realpathSync.native(p);
  } catch {
    return path.resolve(p);
  }
};
export const samePath = (a: string, b: string) => {
  const [x, y] = [real(a), real(b)];
  return process.platform === 'win32' ? x.toLowerCase() === y.toLowerCase() : x === y;
};
/** Đường dẫn trong dự án, viết bằng dấu /. Ngoài dự án thì trả undefined. */
export function inside(folder: string, target: string): string | undefined {
  const full = path.resolve(folder, target.replace(/^file:\/\/\/?(?=[a-z]:|\/)/i, ''));
  for (const [root, file] of [[path.resolve(folder), full], [real(folder), real(full)]] as const) {
    const rel = path.relative(root, file);
    if (!rel) return '.';
    if (rel !== '..' && !rel.startsWith('..' + path.sep) && !path.isAbsolute(rel)) return rel.split(path.sep).join('/');
  }
  return undefined;
}

const cut = (s: string, n = 160) => (s.length > n ? s.slice(0, n - 1) + '…' : s);
type Params = Record<string, unknown>;
const param = (p: Params, name: RegExp) => {
  for (const [k, v] of Object.entries(p)) if (name.test(k) && typeof v === 'string' && v.trim()) return v;
  return '';
};
const isCommand = (name: string) => /command|shell|terminal|bash|powershell/i.test(name);
const isWeb = (name: string) => /url|browser|web|navigate/i.test(name);
const isWrite = (name: string) => /write|edit|replace|create|patch|delete|move|rename|sed_/i.test(name);
const host = (url: string) => {
  try {
    return new URL(/^[a-z]+:\/\//i.test(url) ? url : 'https://' + url).host.toLowerCase();
  } catch {
    return '';
  }
};

/** Câu ngắn cho dòng tiến độ. */
export function stepLabel(folder: string, name: string, p: Params) {
  const file = param(p, /path|file|uri|directory|target/i);
  const rel = file && (inside(folder, file) ?? path.basename(file) + ' ngoài dự án');
  if (isCommand(name)) return 'Chạy lệnh ' + cut(param(p, /command|cmd/i).replace(/\s+/g, ' '), 90);
  if (isWeb(name)) return 'Mở trang ' + (host(param(p, /url|uri/i)) || '');
  if (/list_dir|find_|grep|glob|codebase/i.test(name)) return 'Tìm trong dự án';
  if (isWrite(name)) return 'Ghi ' + (rel || 'tệp');
  if (/view|read|open/i.test(name)) return 'Đọc ' + (rel || 'tệp');
  return 'Dùng ' + cut(name, 60);
}

/** Luật cho đúng một lệnh. Lệnh nhiều dòng hoặc trùng ký hiệu mẫu của Antigravity thì không cho được, để khỏi mở rộng hơn ý Owner. */
export function commandRule(command: string) {
  const c = command.trim();
  return !c || c.length > 2000 || /[\r\n\0]/.test(c) || /^(?:\*|regex:)/i.test(c) ? '' : `command(${c})`;
}

/** Từ một bước bị từ chối, dựng yêu cầu để Owner bấm cho hoặc không. */
export function wantOf(folder: string, name: string, p: Params): Want {
  if (isCommand(name)) {
    const command = param(p, /command|cmd/i).trim();
    return { kind: 'command', rule: commandRule(command), label: cut(command || name, 2000) };
  }
  if (/mcp/i.test(name) || param(p, /server/i)) {
    const server = param(p, /server/i), tool = param(p, /tool/i);
    const ok = /^[\w.-]+$/.test(server) && /^[\w.-]+$/.test(tool);
    return { kind: 'mcp', rule: ok ? `mcp(${server}/${tool})` : '', label: ok ? server + ' · ' + tool : cut(name) };
  }
  if (isWeb(name)) {
    const h = host(param(p, /url|uri/i));
    const action = /download/i.test(name) ? 'download_url' : /browser|execute|navigate/i.test(name) ? 'execute_url' : 'read_url';
    return { kind: 'web', rule: /^[\w.:-]+$/.test(h) ? `${action}(${h})` : '', label: h || cut(name) };
  }
  const file = param(p, /path|file|uri|directory|target/i);
  if (file) {
    const rel = inside(folder, file);
    if (!rel) return { kind: 'outside', rule: '', label: cut(file, 400) };
    if (isProtected(rel)) return { kind: 'protected', rule: '', label: rel };
    return { kind: 'other', rule: '', label: rel };
  }
  return { kind: 'other', rule: '', label: cut(name) };
}

const NO = /denied|not (?:allowed|permitted)|permission|blocked|rejected|requires? (?:approval|confirmation)|unapproved/i;
/** Nội dung tệp cũng có thể có chữ "permission", nên với kết quả công cụ chỉ tin câu báo ngắn và rõ. */
const NO_OUTPUT = /permission (?:was )?denied|denied by|not (?:allowed|permitted) (?:by|to)|requires? (?:user )?(?:approval|permission)|auto-?denied/i;
const RULE = /\b(command|read_url|execute_url|download_url|mcp)\(((?:[^()\r\n]|\([^()\r\n]*\))+)\)/g;

interface Step { name: string; params: Params; denied: boolean }

/** Đọc từng dòng sự kiện của một lượt. Dòng lạ thì bỏ qua, vì bản CLI mới có thể thêm loại sự kiện. */
export class Reader {
  conversation = '';
  response = '';
  status = '';
  error = '';
  started = false;
  /** Lý do phải dừng ngay: sai thư mục hoặc CLI tự duyệt mọi quyền. */
  stop = '';
  private steps = new Map<string, Step>();
  constructor(private readonly folder: string, private readonly onStep: (label: string) => void = () => {}) {}

  readonly line = (raw: string) => {
    let item: any;
    try {
      item = JSON.parse(raw);
    } catch {
      return;
    }
    const body = item?.[item?.event];
    if (!body || typeof body !== 'object') return;
    const id = body.conversation_id ?? item.conversation_id;
    if (typeof id === 'string' && id) this.conversation = id;
    if (item.event === 'init') {
      this.started = true;
      if (/always|skip|turbo/i.test(String(body.permission_mode ?? ''))) this.stop = 'Antigravity đang tự duyệt mọi quyền. Z đã dừng việc này.';
      else if (typeof body.cwd === 'string' && !samePath(body.cwd, this.folder)) this.stop = 'Antigravity mở sai thư mục dự án. Z đã dừng việc này.';
    } else if (item.event === 'step_update' && body.tool_name) {
      const info = body.tool_info ?? {};
      const key = String(body.step_index ?? this.steps.size);
      const old = this.steps.get(key);
      const params: Params = info.parameters && typeof info.parameters === 'object' ? info.parameters : (old?.params ?? {});
      const name = String(body.tool_name);
      const output = typeof info.output === 'string' ? info.output : JSON.stringify(info.output ?? '');
      const denied = Boolean(info.error && NO.test(JSON.stringify(info.error))) || (output.length < 600 && NO_OUTPUT.test(output));
      this.steps.set(key, { name, params, denied: denied || Boolean(old?.denied) });
      if (!old || (!Object.keys(old.params).length && Object.keys(params).length)) this.onStep(stepLabel(this.folder, name, params));
    } else if (item.event === 'result') {
      this.status = String(body.status ?? '');
      this.response = typeof body.response === 'string' ? body.response : '';
      this.error = body.error ? (typeof body.error === 'string' ? body.error : JSON.stringify(body.error)) : '';
    }
  };

  get used() {
    return [...this.steps.values()];
  }
  /** Những gì bị từ chối, gộp từ sự kiện và lời báo ở stderr. */
  wants(err = ''): Want[] {
    const notices = err.split(/\r?\n/).filter((l) => NO.test(l));
    const found = this.used.filter((s) => s.denied || notices.some((l) => l.includes(s.name))).map((s) => wantOf(this.folder, s.name, s.params));
    for (const line of notices)
      for (const m of line.matchAll(RULE)) {
        const kind = m[1] === 'command' ? 'command' : m[1] === 'mcp' ? 'mcp' : 'web';
        const target = m[2]!.trim();
        // Gợi ý mở cả nhóm như command(*) thì rộng hơn việc đang cần, còn command(<target>) chỉ là câu mẫu.
        if (/[*<]/.test(target) || /^regex:/i.test(target) || found.some((w) => w.kind === kind)) continue;
        found.push({ kind, rule: kind === 'command' ? commandRule(target) : m[0], label: target });
      }
    return [...new Map(found.map((w) => [w.kind + w.label, w])).values()].slice(0, 8);
  }
}

export const needsLogin = (text: string) => /not (?:signed|logged) in|unauthenticated|please (?:sign|log) ?in|login required|re-?authenticate|invalid_grant/i.test(text);
export const noSession = (text: string) => /empty conversation id/i.test(text);
export const wrongProject = (err: string) => err.split(/\r?\n/).some((l) => /project/i.test(l) && /not found|no such|unknown|mismatch|does(?: not|n't) match|differs|ignor/i.test(l));
