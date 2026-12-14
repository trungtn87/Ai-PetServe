import { readFile } from 'node:fs/promises';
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
}

export interface ZDeskConfig {
  file: string;
  servers: Map<string, ServerConfig>;
}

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
  const rawServers = raw.servers;
  if (!isObject(rawServers)) {
    throw new ConfigError(file, ['thiếu "servers", hoặc "servers" không phải đối tượng { "tên": { ... } }.']);
  }
  const entries = Object.entries(rawServers);
  if (entries.length === 0) {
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
    for (const key of Object.keys(value)) {
      if (!['command', 'args', 'env', 'cwd', 'allowWriteTools', 'timeoutMs'].includes(key)) {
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
      });
    }
  }

  if (problems.length > 0) throw new ConfigError(file, problems);
  return { file, servers };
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
