import { readFile, rename, writeFile } from 'node:fs/promises';
import path from 'node:path';

/** Một MCP server của Owner, chạy bằng stdio trên máy tính. */
export interface ServerConfig {
  name: string;
  command: string;
  args: string[];
  env: Record<string, string>;
  cwd?: string;
  /** Công cụ không tự khai báo chỉ đọc nhưng Owner cho phép gọi. */
  allowWriteTools: string[];
  /** Giới hạn thời gian cho mỗi lần kết nối hoặc gọi công cụ. */
  timeoutMs: number;
  /**
   * Dữ liệu riêng tư: việc nào gọi công cụ của server này thì từ bước đó chỉ gửi cho Claude,
   * không gửi cho Gemini gói miễn phí.
   */
  private: boolean;
}

/** Phần điều khiển từ xa (R1): Z Desk nhận lệnh có chữ ký từ điện thoại qua Tailscale. */
export interface RemoteConfig {
  /** Địa chỉ IP để lắng nghe. Bỏ trống thì tự tìm địa chỉ Tailscale (100.64.0.0/10). */
  listen?: string;
  port: number;
  /** Tệp giữ khóa của Z Desk và danh sách điện thoại đã ghép cặp. */
  stateFile: string;
  provider: RemoteProvider;
  /** Thư mục cài UltraViewer hoặc chính tệp UltraViewer_Desktop.exe. Bỏ trống thì tự tìm. */
  ultraviewerPath?: string;
  rustdeskPath?: string;
  /** Địa chỉ MAC card mạng dây để điện thoại phụ gửi Wake-on-LAN. Bỏ trống thì tự đoán. */
  wakeMac?: string;
  /** Hàng thông báo từ máy tính (7 ngày, tối đa 200 tin). Bỏ trống thì zdesk.notices.json cạnh cấu hình. */
  noticesFile?: string;
  /** Cổng nội bộ 127.0.0.1 cho zdesk notify. Bỏ trống thì port + 1. */
  noticePort?: number;
  /** Z Desk tự báo việc chờ duyệt, xong hoặc lỗi. Mặc định bật. */
  noticeAuto?: boolean;
  /** Số giây chờ trước khi tắt, khởi động lại hoặc cho máy ngủ. */
  powerDelaySeconds: number;
}

export type RemoteProvider = 'auto' | 'ultraviewer' | 'rustdesk';

/** Phần AI trên máy tính (D2): model, trần và nơi giữ khóa, việc. */
export interface AgentConfig {
  primaryModel: string;
  fallbackModel: string;
  claudeModel: string;
  /** Số lượt gọi Claude tối đa mỗi ngày trên Z Desk. 0 là không dùng Claude. */
  claudeDailyLimit: number;
  /** Số lượt gọi model tối đa cho một việc. */
  maxSteps: number;
  /** Thời gian làm việc tối đa cho một việc, không tính lúc chờ duyệt. */
  maxMinutes: number;
  /** Chờ duyệt quá chừng này phút thì việc dừng. */
  approvalMinutes: number;
  /** Tệp giữ khóa AI (đã mã hóa trên Windows), ngoài Git. */
  secretsFile: string;
  /** Tệp giữ danh sách việc gần đây, ngoài Git. */
  jobsFile: string;
}

/** Bộ nhớ trên Drive (M1 + M2): thư mục "PetServe Z" do Google Drive cho máy tính đồng bộ. */
export interface MemoryConfig {
  /** Thư mục "PetServe Z" trên ổ đĩa. Bỏ trống thì Z Desk không đọc quy tắc và không ghi nhật ký việc. */
  driveFolder?: string;
}

export interface ZDeskConfig {
  file: string;
  servers: Map<string, ServerConfig>;
  remote?: RemoteConfig;
  agent: AgentConfig;
  memory?: MemoryConfig;
}

export const DEFAULT_AGENT = {
  primaryModel: 'gemini-3.6-flash',
  fallbackModel: 'gemini-3.5-flash-lite',
  claudeModel: 'claude-haiku-5-5',
  claudeDailyLimit: 50,
  maxSteps: 12,
  maxMinutes: 5,
  approvalMinutes: 10,
} as const;
const MODEL_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$/;

export const DEFAULT_REMOTE_PORT = 47231;
export const DEFAULT_POWER_DELAY_SECONDS = 60;
const MAC_PATTERN = /^[0-9A-Fa-f]{2}([:-][0-9A-Fa-f]{2}){5}$/;

export const DEFAULT_TIMEOUT_MS = 30_000;
const NAME_PATTERN = /^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/;

/** Lỗi cấu hình: mỗi dòng trong `problems` chỉ ra đúng chỗ sai. */
export class ConfigError extends Error {
  constructor(
    readonly file: string,
    readonly problems: string[],
  ) {
    super(`Cấu hình ${file} chưa đúng:\n${problems.map((p) => `  - ${p}`).join('\n')}`);
    this.name = 'ConfigError';
  }
}

/** Đường dẫn cấu hình: tham số --config, rồi biến ZDESK_CONFIG, rồi ./zdesk.config.json. */
export function resolveConfigPath(flag: string | undefined, env = process.env, cwd = process.cwd()): string {
  const chosen = flag ?? env.ZDESK_CONFIG ?? 'zdesk.config.json';
  return path.resolve(cwd, chosen);
}

export async function loadConfig(file: string): Promise<ZDeskConfig> {
  let text: string;
  try {
    text = await readFile(file, 'utf8');
  } catch (error) {
    const code = (error as NodeJS.ErrnoException).code;
    const reason = code === 'ENOENT' ? 'không tìm thấy tệp' : `không đọc được tệp (${code ?? 'lỗi lạ'})`;
    throw new ConfigError(file, [`${reason}. Chép zdesk.config.example.json thành tệp này rồi sửa.`]);
  }
  let raw: unknown;
  try {
    raw = JSON.parse(text.replace(/^﻿/, ''));
  } catch (error) {
    throw new ConfigError(file, [`không phải JSON hợp lệ: ${(error as Error).message}`]);
  }
  return parseConfig(raw, file);
}

export function parseConfig(raw: unknown, file = '<bộ nhớ>'): ZDeskConfig {
  const problems: string[] = [];
  const servers = new Map<string, ServerConfig>();
  const baseDir = path.dirname(path.resolve(file));

  if (!isObject(raw)) {
    throw new ConfigError(file, ['nội dung phải là một đối tượng JSON có khóa "servers".']);
  }
  for (const key of Object.keys(raw)) {
    if (key !== 'servers' && key !== 'remote' && key !== 'agent' && key !== 'memory') problems.push(`${key}: khóa không được hỗ trợ.`);
  }
  const agent = parseAgent(raw.agent, baseDir, problems);
  const remote = raw.remote === undefined ? undefined : parseRemote(raw.remote, baseDir, problems);
  const memory = raw.memory === undefined ? undefined : parseMemory(raw.memory, baseDir, problems);
  const rawServers = raw.servers ?? (raw.remote !== undefined ? {} : undefined);
  if (!isObject(rawServers)) {
    throw new ConfigError(file, ['thiếu "servers", hoặc "servers" không phải đối tượng { "tên": { ... } }.']);
  }
  const entries = Object.entries(rawServers);
  if (entries.length === 0 && raw.remote === undefined) {
    throw new ConfigError(file, ['"servers" đang trống, cần ít nhất một MCP server.']);
  }

  for (const [name, value] of entries) {
    const at = `servers.${name}`;
    if (!NAME_PATTERN.test(name)) {
      problems.push(`${at}: tên chỉ gồm chữ không dấu, số, "-" hoặc "_" (tối đa 64 ký tự).`);
      continue;
    }
    if (!isObject(value)) {
      problems.push(`${at}: phải là đối tượng có "command".`);
      continue;
    }
    const before = problems.length;
    const command = value.command;
    if (typeof command !== 'string' || command.trim() === '') {
      problems.push(`${at}.command: cần lệnh chạy server, ví dụ "node".`);
    }
    const args = optionalStringArray(value.args, `${at}.args`, problems);
    const allowWriteTools = optionalStringArray(value.allowWriteTools, `${at}.allowWriteTools`, problems);
    const env: Record<string, string> = {};
    if (value.env !== undefined) {
      if (!isObject(value.env)) {
        problems.push(`${at}.env: phải là đối tượng { "TÊN_BIẾN": "giá trị" }.`);
      } else {
        for (const [key, v] of Object.entries(value.env)) {
          if (typeof v !== 'string') problems.push(`${at}.env.${key}: giá trị phải là chuỗi.`);
          else env[key] = v;
        }
      }
    }
    let cwd: string | undefined;
    if (value.cwd !== undefined) {
      if (typeof value.cwd !== 'string' || value.cwd === '') problems.push(`${at}.cwd: phải là đường dẫn thư mục.`);
      else cwd = path.resolve(baseDir, value.cwd);
    }
    let timeoutMs = DEFAULT_TIMEOUT_MS;
    if (value.timeoutMs !== undefined) {
      if (typeof value.timeoutMs !== 'number' || !Number.isInteger(value.timeoutMs) || value.timeoutMs < 100 || value.timeoutMs > 600_000) {
        problems.push(`${at}.timeoutMs: số nguyên từ 100 đến 600000 (mili giây).`);
      } else {
        timeoutMs = value.timeoutMs;
      }
    }
    let isPrivate = false;
    if (value.private !== undefined) {
      if (typeof value.private !== 'boolean') problems.push(`${at}.private: true hoặc false.`);
      else isPrivate = value.private;
    }
    for (const key of Object.keys(value)) {
      if (!['command', 'args', 'env', 'cwd', 'allowWriteTools', 'timeoutMs', 'private'].includes(key)) {
        problems.push(`${at}.${key}: khóa không được hỗ trợ.`);
      }
    }
    if (problems.length === before) {
      servers.set(name, {
        name,
        command: (command as string).trim(),
        args,
        env,
        cwd,
        allowWriteTools,
        timeoutMs,
        private: isPrivate,
      });
    }
  }

  if (problems.length > 0) throw new ConfigError(file, problems);
  return { file, servers, ...(remote ? { remote } : {}), agent, ...(memory ? { memory } : {}) };
}

function parseMemory(value: unknown, baseDir: string, problems: string[]): MemoryConfig | undefined {
  if (!isObject(value)) {
    problems.push('memory: phải là đối tượng, ví dụ { "driveFolder": "G:\\\\My Drive\\\\PetServe Z" }.');
    return undefined;
  }
  const memory: MemoryConfig = {};
  for (const [key, v] of Object.entries(value)) {
    if (key === 'driveFolder') {
      if (typeof v !== 'string' || v.trim().length === 0) problems.push('memory.driveFolder: phải là đường dẫn thư mục.');
      else memory.driveFolder = path.resolve(baseDir, v.trim());
    } else problems.push(`memory.${key}: khóa không được hỗ trợ.`);
  }
  return memory;
}

function parseAgent(value: unknown, baseDir: string, problems: string[]): AgentConfig {
  const agent: AgentConfig = {
    ...DEFAULT_AGENT,
    secretsFile: path.resolve(baseDir, 'zdesk.secrets.json'),
    jobsFile: path.resolve(baseDir, 'zdesk.jobs.json'),
  };
  if (value === undefined) return agent;
  if (!isObject(value)) {
    problems.push('agent: phải là đối tượng, ví dụ { "claudeDailyLimit": 50 }.');
    return agent;
  }
  const ints: Record<string, [number, number]> = {
    claudeDailyLimit: [0, 1000],
    maxSteps: [1, 40],
    maxMinutes: [1, 30],
    approvalMinutes: [1, 60],
  };
  for (const [key, v] of Object.entries(value)) {
    const at = `agent.${key}`;
    if (key === 'primaryModel' || key === 'fallbackModel' || key === 'claudeModel') {
      if (typeof v !== 'string' || !MODEL_PATTERN.test(v)) problems.push(`${at}: tên model, ví dụ "${DEFAULT_AGENT[key]}".`);
      else if (key === 'claudeModel' ? !v.startsWith('claude-') : !v.startsWith('gemini-')) {
        problems.push(`${at}: ${key === 'claudeModel' ? 'cần model Claude (bắt đầu bằng "claude-")' : 'cần model Gemini (bắt đầu bằng "gemini-")'}.`);
      } else agent[key] = v;
    } else if (key in ints) {
      const [min, max] = ints[key]!;
      if (typeof v !== 'number' || !Number.isInteger(v) || v < min || v > max) problems.push(`${at}: số nguyên từ ${min} đến ${max}.`);
      else (agent as unknown as Record<string, number>)[key] = v;
    } else if (key === 'secretsFile' || key === 'jobsFile') {
      if (typeof v !== 'string' || v === '') problems.push(`${at}: phải là đường dẫn tệp.`);
      else agent[key] = path.resolve(baseDir, v);
    } else {
      problems.push(`${at}: khóa không được hỗ trợ.`);
    }
  }
  return agent;
}

function parseRemote(value: unknown, baseDir: string, problems: string[]): RemoteConfig | undefined {
  if (!isObject(value)) {
    problems.push('remote: phải là đối tượng, ví dụ { "port": 47231 }.');
    return undefined;
  }
  const before = problems.length;
  const remote: RemoteConfig = {
    port: DEFAULT_REMOTE_PORT,
    stateFile: path.resolve(baseDir, 'zdesk.remote-state.json'),
    provider: 'auto',
    powerDelaySeconds: DEFAULT_POWER_DELAY_SECONDS,
  };
  for (const [key, v] of Object.entries(value)) {
    const at = `remote.${key}`;
    switch (key) {
      case 'listen':
        if (typeof v !== 'string' || !/^[0-9a-fA-F:.]+$/.test(v)) problems.push(`${at}: cần một địa chỉ IP, ví dụ "100.64.1.2".`);
        else remote.listen = v;
        break;
      case 'port':
        if (typeof v !== 'number' || !Number.isInteger(v) || v < 1024 || v > 65535) problems.push(`${at}: số nguyên từ 1024 đến 65535.`);
        else remote.port = v;
        break;
      case 'stateFile':
        if (typeof v !== 'string' || v === '') problems.push(`${at}: phải là đường dẫn tệp.`);
        else remote.stateFile = path.resolve(baseDir, v);
        break;
      case 'provider':
        if (v !== 'auto' && v !== 'ultraviewer' && v !== 'rustdesk') problems.push(`${at}: chọn "auto", "ultraviewer" hoặc "rustdesk".`);
        else remote.provider = v;
        break;
      case 'ultraviewerPath':
        if (typeof v !== 'string' || v.trim() === '') problems.push(`${at}: phải là thư mục cài hoặc đường dẫn UltraViewer_Desktop.exe.`);
        else remote.ultraviewerPath = v.trim();
        break;
      case 'rustdeskPath':
        if (typeof v !== 'string' || v === '') problems.push(`${at}: phải là đường dẫn tệp chạy.`);
        else remote.rustdeskPath = v;
        break;
      case 'wakeMac':
        if (typeof v !== 'string' || !MAC_PATTERN.test(v)) problems.push(`${at}: dạng AA:BB:CC:DD:EE:FF.`);
        else remote.wakeMac = v.toUpperCase().replace(/-/g, ':');
        break;
      case 'powerDelaySeconds':
        if (typeof v !== 'number' || !Number.isInteger(v) || v < 10 || v > 600) problems.push(`${at}: số nguyên từ 10 đến 600 (giây).`);
        else remote.powerDelaySeconds = v;
        break;
      case 'noticesFile':
        if (typeof v !== 'string' || v === '') problems.push(`${at}: phải là đường dẫn tệp.`);
        else remote.noticesFile = path.resolve(baseDir, v);
        break;
      case 'noticePort':
        if (typeof v !== 'number' || !Number.isInteger(v) || v < 1024 || v > 65535) problems.push(`${at}: số nguyên từ 1024 đến 65535.`);
        else remote.noticePort = v;
        break;
      case 'noticeAuto':
        if (typeof v !== 'boolean') problems.push(`${at}: phải là true hoặc false.`);
        else remote.noticeAuto = v;
        break;
      default:
        problems.push(`${at}: khóa không được hỗ trợ.`);
    }
  }
  return problems.length === before ? remote : undefined;
}

function optionalStringArray(value: unknown, at: string, problems: string[]): string[] {
  if (value === undefined) return [];
  if (!Array.isArray(value) || value.some((item) => typeof item !== 'string')) {
    problems.push(`${at}: phải là danh sách chuỗi.`);
    return [];
  }
  return value as string[];
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * Ghi một khóa trong mục "remote" của tệp cấu hình (undefined để xóa khóa), giữ nguyên phần còn lại.
 * Kiểm tra lại toàn bộ cấu hình trước khi ghi, để không bao giờ để lại tệp hỏng.
 */
export async function setRemoteSetting(file: string, key: 'ultraviewerPath', value: string | undefined): Promise<ZDeskConfig> {
  const raw = JSON.parse((await readFile(file, 'utf8')).replace(/^\uFEFF/, '')) as unknown;
  if (!isObject(raw) || !isObject(raw.remote)) {
    throw new ConfigError(file, ['chưa có mục "remote". Thêm "remote": {} để bật điều khiển từ xa.']);
  }
  if (value === undefined) delete raw.remote[key];
  else raw.remote[key] = value;
  return writeChecked(file, raw);
}

/** Ghi thư mục Drive của bộ nhớ (undefined để bỏ), tạo mục "memory" nếu chưa có. */
export async function setMemorySetting(file: string, key: 'driveFolder', value: string | undefined): Promise<ZDeskConfig> {
  const raw = JSON.parse((await readFile(file, 'utf8')).replace(/^\uFEFF/, '')) as unknown;
  if (!isObject(raw)) throw new ConfigError(file, ['nội dung phải là một đối tượng JSON.']);
  const memory = isObject(raw.memory) ? raw.memory : {};
  if (value === undefined) delete memory[key];
  else memory[key] = value;
  if (Object.keys(memory).length === 0) delete raw.memory;
  else raw.memory = memory;
  return writeChecked(file, raw);
}

/** Ghi các khóa trong mục "agent" (tạo mục nếu chưa có), kiểm tra toàn bộ cấu hình trước khi ghi. */
export async function setAgentSettings(file: string, values: Partial<Record<'primaryModel' | 'fallbackModel' | 'claudeModel' | 'claudeDailyLimit', string | number>>): Promise<ZDeskConfig> {
  const raw = JSON.parse((await readFile(file, 'utf8')).replace(/^\uFEFF/, '')) as unknown;
  if (!isObject(raw)) throw new ConfigError(file, ['nội dung phải là một đối tượng JSON.']);
  const agent = isObject(raw.agent) ? raw.agent : {};
  for (const [key, value] of Object.entries(values)) if (value !== undefined) agent[key] = value;
  raw.agent = agent;
  return writeChecked(file, raw);
}

async function writeChecked(file: string, raw: Record<string, unknown>): Promise<ZDeskConfig> {
  const parsed = parseConfig(raw, file);
  const tmp = `${file}.${process.pid}.tmp`;
  await writeFile(tmp, `${JSON.stringify(raw, null, 2)}\n`, 'utf8');
  await rename(tmp, file);
  return parsed;
}

/** Đánh dấu một MCP server là riêng tư (kết quả của nó chỉ gửi cho Claude) hoặc bỏ đánh dấu. */
export async function setServerPrivate(file: string, name: string, value: boolean): Promise<ZDeskConfig> {
  const raw = JSON.parse((await readFile(file, 'utf8')).replace(/^﻿/, '')) as unknown;
  if (!isObject(raw) || !isObject(raw.servers) || !isObject(raw.servers[name])) {
    throw new ConfigError(file, [`không có server "${name}".`]);
  }
  const server = raw.servers[name] as Record<string, unknown>;
  if (value) server.private = true;
  else delete server.private;
  return writeChecked(file, raw);
}
