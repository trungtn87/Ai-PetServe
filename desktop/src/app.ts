import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { ConfigError, loadConfig, resolveConfigPath, type ServerConfig, type ZDeskConfig } from './config.js';
import { McpConnection, ZDeskError } from './mcpHost.js';
import { listDevices, pair, remoteCheck, RemoteSetupError, serve, unpair, type RemoteIo } from './remote/commands.js';

export interface Io extends Partial<Omit<RemoteIo, 'out' | 'err'>> {
  out: (line: string) => void;
  err: (line: string) => void;
  env?: NodeJS.ProcessEnv;
  cwd?: string;
}

/** Mã thoát: 0 xong, 1 server hoặc công cụ lỗi, 2 lệnh hoặc cấu hình sai. */
export const EXIT_OK = 0;
export const EXIT_FAILED = 1;
export const EXIT_USAGE = 2;

const HELP = `Z Desk 0.2 · gọi MCP server của bạn và nhận lệnh từ điện thoại

Cách dùng:
  zdesk servers                          Liệt kê MCP server trong cấu hình
  zdesk check                            Thử kết nối từng server
  zdesk tools <server>                   Liệt kê công cụ của một server
  zdesk call <server> <tool> [JSON]      Gọi một công cụ, tham số dạng JSON

Điều khiển từ xa (cần mục "remote" trong cấu hình và Tailscale):
  zdesk serve                            Nghe lệnh từ điện thoại đã ghép cặp
  zdesk pair                             Hiện mã QR để ghép cặp điện thoại
  zdesk devices                          Liệt kê điện thoại đã ghép cặp
  zdesk unpair <id>                      Gỡ một điện thoại
  zdesk remote-check                     Thử đọc ID và mật khẩu UltraViewer

Tùy chọn:
  --config <tệp>      Tệp cấu hình (mặc định: ZDESK_CONFIG hoặc ./zdesk.config.json)
  --args-file <tệp>   Đọc tham số JSON từ tệp thay vì gõ trên dòng lệnh
  --json              In kết quả gốc dạng JSON
  -h, --help          Hiện hướng dẫn này

Chỉ công cụ mà server khai báo là chỉ đọc mới được gọi. Công cụ khác cần
ghi tên vào allowWriteTools của server đó.`;

interface Parsed {
  command?: string;
  positionals: string[];
  config?: string;
  argsFile?: string;
  json: boolean;
  help: boolean;
}

export function parseArgs(argv: string[]): Parsed {
  const parsed: Parsed = { positionals: [], json: false, help: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i]!;
    if (arg === '-h' || arg === '--help') parsed.help = true;
    else if (arg === '--json') parsed.json = true;
    else if (arg === '--config' || arg === '--args-file') {
      const value = argv[++i];
      if (value === undefined) throw new UsageError(`${arg} cần một đường dẫn tệp.`);
      if (arg === '--config') parsed.config = value;
      else parsed.argsFile = value;
    } else if (arg.startsWith('--')) {
      throw new UsageError(`Không có tùy chọn ${arg}.`);
    } else if (parsed.command === undefined) {
      parsed.command = arg;
    } else {
      parsed.positionals.push(arg);
    }
  }
  return parsed;
}

class UsageError extends Error {}

export async function main(argv: string[], io: Io): Promise<number> {
  try {
    const parsed = parseArgs(argv);
    if (parsed.help || parsed.command === undefined) {
      io.out(HELP);
      return parsed.help ? EXIT_OK : EXIT_USAGE;
    }
    const cwd = io.cwd ?? process.cwd();
    const config = await loadConfig(resolveConfigPath(parsed.config, io.env ?? process.env, cwd));
    switch (parsed.command) {
      case 'servers':
        return listServers(config, io);
      case 'check':
        return await checkServers(config, io);
      case 'tools':
        return await listTools(config, expectArgs(parsed, 1, 'zdesk tools <server>')[0]!, io);
      case 'call': {
        if (parsed.positionals.length < 2 || parsed.positionals.length > 3) {
          throw new UsageError('Cách dùng: zdesk call <server> <tool> [JSON]');
        }
        const [server, tool, inline] = parsed.positionals as [string, string, string | undefined];
        if (inline !== undefined && parsed.argsFile !== undefined) {
          throw new UsageError('Chỉ dùng một trong hai: JSON trên dòng lệnh hoặc --args-file.');
        }
        const text = parsed.argsFile !== undefined
          ? await readArgsFile(path.resolve(cwd, parsed.argsFile))
          : inline;
        return await callTool(config, server, tool, parseToolArgs(text), parsed.json, io);
      }
      case 'serve':
        expectArgs(parsed, 0, 'zdesk serve');
        await serve(requireRemote(config), io);
        return EXIT_OK;
      case 'pair':
        expectArgs(parsed, 0, 'zdesk pair');
        await pair(requireRemote(config), io);
        return EXIT_OK;
      case 'devices':
        expectArgs(parsed, 0, 'zdesk devices');
        await listDevices(requireRemote(config), io);
        return EXIT_OK;
      case 'unpair':
        return (await unpair(requireRemote(config), expectArgs(parsed, 1, 'zdesk unpair <id>')[0]!, io)) ? EXIT_OK : EXIT_FAILED;
      case 'remote-check':
        expectArgs(parsed, 0, 'zdesk remote-check');
        return (await remoteCheck(requireRemote(config), io)) ? EXIT_OK : EXIT_FAILED;
      default:
        throw new UsageError(`Không có lệnh "${parsed.command}". Gõ zdesk --help để xem lệnh.`);
    }
  } catch (error) {
    if (error instanceof RemoteSetupError) {
      io.err(error.message);
      return EXIT_FAILED;
    }
    if (error instanceof UsageError || error instanceof ConfigError) {
      io.err(error.message);
      return EXIT_USAGE;
    }
    if (error instanceof ZDeskError) {
      reportError(error, io);
      return EXIT_FAILED;
    }
    io.err(`Lỗi không mong đợi: ${(error as Error).stack ?? String(error)}`);
    return EXIT_FAILED;
  }
}

function expectArgs(parsed: Parsed, count: number, usage: string): string[] {
  if (parsed.positionals.length !== count) throw new UsageError(`Cách dùng: ${usage}`);
  return parsed.positionals;
}

function requireRemote(config: ZDeskConfig) {
  if (!config.remote) {
    throw new UsageError(`Cấu hình ${config.file} chưa có mục "remote". Thêm "remote": {} để bật điều khiển từ xa.`);
  }
  return config.remote;
}

function pickServer(config: ZDeskConfig, name: string): ServerConfig {
  const server = config.servers.get(name);
  if (!server) {
    throw new UsageError(`Không có server "${name}" trong ${config.file}. Có: ${[...config.servers.keys()].join(', ')}.`);
  }
  return server;
}

function listServers(config: ZDeskConfig, io: Io): number {
  for (const server of config.servers.values()) {
    const line = [server.command, ...server.args].join(' ');
    io.out(`${server.name}\t${line}`);
  }
  return EXIT_OK;
}

/** Kết nối lần lượt từng server; một server lỗi không làm dừng việc kiểm tra các server còn lại. */
async function checkServers(config: ZDeskConfig, io: Io): Promise<number> {
  let failed = 0;
  for (const server of config.servers.values()) {
    let connection: McpConnection | undefined;
    try {
      connection = await McpConnection.open(server);
      const tools = await connection.listTools();
      const readOnly = tools.filter((t) => t.readOnly).length;
      io.out(`OK   ${server.name}: ${tools.length} công cụ, ${readOnly} chỉ đọc`);
    } catch (error) {
      if (!(error instanceof ZDeskError)) throw error;
      failed++;
      io.out(`LỖI  ${server.name}: ${error.message}`);
      if (error.detail) io.err(indent(error.detail));
    } finally {
      await connection?.close();
    }
  }
  return failed === 0 ? EXIT_OK : EXIT_FAILED;
}

async function listTools(config: ZDeskConfig, name: string, io: Io): Promise<number> {
  const connection = await McpConnection.open(pickServer(config, name));
  try {
    const tools = await connection.listTools();
    if (tools.length === 0) io.out('(server không có công cụ nào)');
    for (const tool of tools) {
      const mark = tool.readOnly ? 'chỉ đọc' : tool.allowed ? 'ghi, đã cho phép' : 'ghi, chưa cho phép';
      const summary = tool.description.split('\n')[0] ?? '';
      io.out(`${tool.name}\t[${mark}]${summary ? `\t${summary}` : ''}`);
    }
    return EXIT_OK;
  } finally {
    await connection.close();
  }
}

async function callTool(
  config: ZDeskConfig,
  serverName: string,
  toolName: string,
  args: Record<string, unknown>,
  json: boolean,
  io: Io,
): Promise<number> {
  const connection = await McpConnection.open(pickServer(config, serverName));
  try {
    const result = await connection.callTool(toolName, args);
    if (json) io.out(JSON.stringify(result.raw, null, 2));
    else if (result.isError) io.err(`Công cụ "${toolName}" báo lỗi: ${result.text}`);
    else io.out(result.text);
    return result.isError ? EXIT_FAILED : EXIT_OK;
  } finally {
    await connection.close();
  }
}

async function readArgsFile(file: string): Promise<string> {
  try {
    return await readFile(file, 'utf8');
  } catch (error) {
    throw new UsageError(`Không đọc được ${file}: ${(error as NodeJS.ErrnoException).code ?? (error as Error).message}`);
  }
}

export function parseToolArgs(text: string | undefined): Record<string, unknown> {
  if (text === undefined || text.trim() === '') return {};
  let value: unknown;
  try {
    value = JSON.parse(text.replace(/^﻿/, ''));
  } catch (error) {
    throw new UsageError(`Tham số không phải JSON hợp lệ: ${(error as Error).message}`);
  }
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    throw new UsageError('Tham số phải là đối tượng JSON, ví dụ {"q": "abc"}.');
  }
  return value as Record<string, unknown>;
}

function reportError(error: ZDeskError, io: Io): void {
  io.err(`[${error.code}] ${error.message}`);
  if (error.detail) io.err(`Dòng cuối server in ra:\n${indent(error.detail)}`);
}

function indent(text: string): string {
  return text.split('\n').map((line) => `    ${line}`).join('\n');
}
