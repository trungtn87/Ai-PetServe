import { readFile } from 'node:fs/promises';
import path from 'node:path';
import type { ServerConfig, ZDeskConfig } from '../config.js';
import { McpConnection, ZDeskError } from '../mcpHost.js';
import { mcpUi } from './mcp.ui.js';
import { EXIT_FAILED, EXIT_OK, expectArgs, UsageError, type Feature, type Io } from './types.js';

/** Chức năng D1: gọi MCP server của Owner trên máy tính. */
export const mcpFeature: Feature = {
  id: 'mcp',
  title: 'MCP server trên máy tính',
  ui: mcpUi,
  commands: [
    {
      name: 'servers',
      usage: 'servers',
      summary: 'Liệt kê MCP server trong cấu hình',
      run: async (ctx) => {
        expectArgs(ctx, 0, 'servers');
        return listServers(await ctx.config(), ctx.io);
      },
    },
    {
      name: 'check',
      usage: 'check',
      summary: 'Thử kết nối từng server',
      run: async (ctx) => {
        expectArgs(ctx, 0, 'check');
        return checkServers(await ctx.config(), ctx.io);
      },
    },
    {
      name: 'tools',
      usage: 'tools <server>',
      summary: 'Liệt kê công cụ của một server',
      run: async (ctx) => listTools(await ctx.config(), expectArgs(ctx, 1, 'tools <server>')[0]!, ctx.io),
    },
    {
      name: 'call',
      usage: 'call <server> <tool> [JSON]',
      summary: 'Gọi một công cụ, tham số dạng JSON',
      run: async (ctx) => {
        if (ctx.args.length < 2 || ctx.args.length > 3) {
          throw new UsageError('Cách dùng: zdesk call <server> <tool> [JSON]');
        }
        const [server, tool, inline] = ctx.args as [string, string, string | undefined];
        if (inline !== undefined && ctx.argsFile !== undefined) {
          throw new UsageError('Chỉ dùng một trong hai: JSON trên dòng lệnh hoặc --args-file.');
        }
        const text = ctx.argsFile !== undefined ? await readArgsFile(path.resolve(ctx.cwd, ctx.argsFile)) : inline;
        return callTool(await ctx.config(), server, tool, parseToolArgs(text), ctx.json, ctx.io);
      },
    },
  ],
};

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

export function indent(text: string): string {
  return text.split('\n').map((line) => `    ${line}`).join('\n');
}
