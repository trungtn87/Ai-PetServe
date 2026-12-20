import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';
import { ErrorCode, McpError } from '@modelcontextprotocol/sdk/types.js';
import type { ServerConfig } from './config.js';

export type ZDeskErrorCode =
  | 'SERVER_START_FAILED'
  | 'SERVER_CRASHED'
  | 'SERVER_TIMEOUT'
  | 'TOOL_NOT_FOUND'
  | 'TOOL_NOT_ALLOWED'
  | 'TOOL_TIMEOUT'
  | 'BAD_ARGUMENTS'
  | 'MCP_ERROR';

/** Lỗi khi làm việc với một MCP server. Z Desk bắt lỗi này, không để cả chương trình sập. */
export class ZDeskError extends Error {
  constructor(
    readonly code: ZDeskErrorCode,
    message: string,
    readonly detail?: string,
  ) {
    super(message);
    this.name = 'ZDeskError';
  }
}

export interface ToolInfo {
  name: string;
  description: string;
  /** Server tự khai báo công cụ chỉ đọc (annotations.readOnlyHint). */
  readOnly: boolean;
  /** Z Desk cho gọi: chỉ đọc, hoặc Owner ghi tên trong allowWriteTools. */
  allowed: boolean;
  /** JSON Schema tham số, server khai báo. */
  inputSchema: Record<string, unknown>;
}

export interface ToolResult {
  isError: boolean;
  /** Nội dung chữ server trả về, gộp từ các khối text. */
  text: string;
  /** Kết quả gốc, để in dạng JSON khi cần. */
  raw: unknown;
}

const STDERR_LINES_KEPT = 20;

/** Kết nối tới một MCP server qua stdio. Mỗi lệnh CLI mở một kết nối rồi đóng. */
export class McpConnection {
  private closedByUs = false;
  private crashed = false;
  private toolCache: ToolInfo[] | undefined;
  private readonly stderrTail: string[] = [];

  private constructor(
    readonly config: ServerConfig,
    private readonly client: Client,
    private readonly transport: StdioClientTransport,
  ) {}

  static async open(config: ServerConfig, signal?: AbortSignal): Promise<McpConnection> {
    signal?.throwIfAborted();
    const transport = new StdioClientTransport({
      command: config.command,
      args: config.args,
      env: config.env,
      cwd: config.cwd,
      stderr: 'pipe',
    });
    const client = new Client({ name: 'zdesk', version: '0.1.0' }, { capabilities: {} });
    const connection = new McpConnection(config, client, transport);
    transport.stderr?.on('data', (chunk: Buffer) => connection.keepStderr(chunk));
    // Lỗi đường ống sau khi server sập chỉ được ghi nhận, không ném ra ngoài.
    client.onerror = () => {};
    client.onclose = () => {
      if (!connection.closedByUs) connection.crashed = true;
    };

    try {
      await withTimeout(client.connect(transport, { signal, timeout: config.timeoutMs }), config.timeoutMs);
      signal?.throwIfAborted();
    } catch (error) {
      await connection.close();
      signal?.throwIfAborted();
      if (error instanceof TimeoutError || isMcpCode(error, ErrorCode.RequestTimeout)) {
        throw new ZDeskError(
          'SERVER_TIMEOUT',
          `MCP server "${config.name}" không trả lời trong ${config.timeoutMs} ms khi khởi động.`,
          connection.stderrSummary(),
        );
      }
      const notFoundHint = ` Không tìm thấy lệnh "${config.command}". Trên Windows, lệnh như npx cần ghi là "npx.cmd".`;
      if (isMcpCode(error, ErrorCode.ConnectionClosed)) {
        // Trên Windows, lệnh không có thật được cmd báo qua stderr thay vì lỗi ENOENT.
        const missing = /is not recognized as an internal or external command/i.test(connection.stderrSummary() ?? '');
        throw new ZDeskError(
          'SERVER_START_FAILED',
          `MCP server "${config.name}" dừng ngay khi khởi động.${missing ? notFoundHint : ' Xem các dòng nó in ra bên dưới.'}`,
          connection.stderrSummary(),
        );
      }
      const errno = (error as NodeJS.ErrnoException).code;
      const hint = errno === 'ENOENT' ? notFoundHint : '';
      throw new ZDeskError(
        'SERVER_START_FAILED',
        `Không khởi động được MCP server "${config.name}": ${(error as Error).message}.${hint}`,
        connection.stderrSummary(),
      );
    }
    return connection;
  }

  async listTools(signal?: AbortSignal): Promise<ToolInfo[]> {
    signal?.throwIfAborted();
    if (this.toolCache) return this.toolCache;
    const tools: ToolInfo[] = [];
    let cursor: string | undefined;
    do {
      const page = await this.request(
        (signal) => this.client.listTools(cursor ? { cursor } : undefined, { signal, timeout: this.config.timeoutMs }),
        'liệt kê công cụ',
        signal,
      );
      for (const tool of page.tools) {
        const readOnly = tool.annotations?.readOnlyHint === true;
        tools.push({
          name: tool.name,
          description: (tool.description ?? '').trim(),
          readOnly,
          allowed: readOnly || this.config.allowWriteTools.includes(tool.name),
          inputSchema: (tool.inputSchema ?? { type: 'object' }) as Record<string, unknown>,
        });
      }
      cursor = page.nextCursor;
    } while (cursor);
    this.toolCache = tools;
    return tools;
  }

  async callTool(name: string, args: Record<string, unknown>, signal?: AbortSignal): Promise<ToolResult> {
    const tools = await this.listTools(signal);
    const tool = tools.find((t) => t.name === name);
    if (!tool) {
      throw new ZDeskError(
        'TOOL_NOT_FOUND',
        `MCP server "${this.config.name}" không có công cụ "${name}". Có: ${tools.map((t) => t.name).join(', ') || '(trống)'}.`,
      );
    }
    if (!tool.allowed) {
      throw new ZDeskError(
        'TOOL_NOT_ALLOWED',
        `Công cụ "${name}" không khai báo là chỉ đọc nên Z Desk chưa gọi. ` +
          `Nếu bạn chắc muốn cho gọi, thêm "${name}" vào servers.${this.config.name}.allowWriteTools.`,
      );
    }
    const result = await this.request(
      (signal) => this.client.callTool({ name, arguments: args }, undefined, { signal, timeout: this.config.timeoutMs }),
      `gọi công cụ "${name}"`,
      signal,
      'TOOL_TIMEOUT',
    );
    const content = Array.isArray(result.content) ? result.content : [];
    const text = content
      .map((block) => (isTextBlock(block) ? block.text : `[${String((block as { type?: unknown }).type ?? 'khác')}]`))
      .join('\n');
    return { isError: result.isError === true, text, raw: result };
  }

  async close(): Promise<void> {
    this.closedByUs = true;
    try {
      await this.client.close();
    } catch {
      // Server đã tắt thì không còn gì để đóng.
    }
  }

  /** Vài dòng cuối server in ra stderr, giúp xem vì sao nó sập. */
  stderrSummary(): string | undefined {
    return this.stderrTail.length > 0 ? this.stderrTail.join('\n') : undefined;
  }

  private keepStderr(chunk: Buffer): void {
    for (const line of chunk.toString('utf8').split(/\r?\n/)) {
      if (line.trim() === '') continue;
      this.stderrTail.push(line);
      if (this.stderrTail.length > STDERR_LINES_KEPT) this.stderrTail.shift();
    }
  }

  private async request<T>(
    run: (signal: AbortSignal) => Promise<T>,
    what: string,
    signal?: AbortSignal,
    timeoutCode: ZDeskErrorCode = 'SERVER_TIMEOUT',
  ): Promise<T> {
    signal?.throwIfAborted();
    if (this.crashed) throw this.crashError(what);
    const controller = new AbortController();
    const combined = signal ? AbortSignal.any([signal, controller.signal]) : controller.signal;
    try {
      return await withTimeout(run(combined), this.config.timeoutMs, () => controller.abort());
    } catch (error) {
      signal?.throwIfAborted();
      if (this.crashed || isMcpCode(error, ErrorCode.ConnectionClosed)) throw this.crashError(what);
      if (error instanceof TimeoutError || isMcpCode(error, ErrorCode.RequestTimeout)) {
        throw new ZDeskError(timeoutCode, `Hết ${this.config.timeoutMs} ms khi ${what} trên "${this.config.name}".`);
      }
      if (isMcpCode(error, ErrorCode.InvalidParams)) {
        throw new ZDeskError('BAD_ARGUMENTS', `Tham số không hợp lệ khi ${what}: ${(error as Error).message}`);
      }
      if (error instanceof McpError) {
        throw new ZDeskError('MCP_ERROR', `MCP server "${this.config.name}" báo lỗi khi ${what}: ${error.message}`);
      }
      throw error;
    }
  }

  private crashError(what: string): ZDeskError {
    this.crashed = true;
    return new ZDeskError(
      'SERVER_CRASHED',
      `MCP server "${this.config.name}" đã dừng giữa chừng khi ${what}. Z Desk vẫn chạy.`,
      this.stderrSummary(),
    );
  }
}

class TimeoutError extends Error {}

function withTimeout<T>(promise: Promise<T>, ms: number, onTimeout?: () => void): Promise<T> {
  let timer: NodeJS.Timeout | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => {
      onTimeout?.();
      reject(new TimeoutError(`timeout ${ms} ms`));
    }, ms);
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

function isMcpCode(error: unknown, code: number): boolean {
  return error instanceof McpError && error.code === code;
}

function isTextBlock(block: unknown): block is { type: 'text'; text: string } {
  return typeof block === 'object' && block !== null && (block as { type?: unknown }).type === 'text'
    && typeof (block as { text?: unknown }).text === 'string';
}
