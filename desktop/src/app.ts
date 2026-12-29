import { maskedLog } from './log.js';
import { ConfigError, loadConfig, resolveConfigPath, type ZDeskConfig } from './config.js';
import { AutostartError } from './autostart.js';
import { FEATURES, findCommand } from './features/index.js';
import { indent } from './features/mcp.js';
import { EXIT_FAILED, EXIT_OK, EXIT_USAGE, UsageError, type Feature, type Io } from './features/types.js';
import { ZDeskError } from './mcpHost.js';
import { VERSION } from './version.js';
import { RemoteSetupError } from './remote/commands.js';

export { EXIT_FAILED, EXIT_OK, EXIT_USAGE, type Io } from './features/types.js';
export { parseToolArgs } from './features/mcp.js';

export { VERSION } from './version.js';

export function helpText(features: readonly Feature[] = FEATURES): string {
  const lines = [`Z Desk ${VERSION} · trợ lý PetServe Z trên máy tính`, ''];
  const width = Math.max(...features.flatMap((f) => f.commands.map((c) => c.usage.length))) + 8;
  for (const feature of features) {
    lines.push(`${feature.title}:`);
    if (feature.ui && !feature.commands.length) lines.push('  Mở bằng zdesk ui trên máy tính.');
    for (const command of feature.commands) lines.push(`  ${`zdesk ${command.usage}`.padEnd(width)} ${command.summary}`);
    lines.push('');
  }
  lines.push(
    'Tùy chọn:',
    '  --config <tệp>      Tệp cấu hình (mặc định: ZDESK_CONFIG hoặc ./zdesk.config.json)',
    '  --args-file <tệp>   Đọc tham số JSON từ tệp thay vì gõ trên dòng lệnh',
    '  --json              In kết quả gốc dạng JSON',
    '  -h, --help          Hiện hướng dẫn này',
    '',
    'Chỉ công cụ MCP mà server khai báo là chỉ đọc mới được gọi. Công cụ khác cần',
    'ghi tên vào allowWriteTools của server đó.',
  );
  return lines.join('\n');
}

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
    } else if (parsed.command === 'notify' && arg.startsWith('--')) {
      // zdesk notify có tùy chọn riêng; --config, --json, --help ở trên vẫn dùng chung.
      parsed.positionals.push(arg);
      if (arg !== '--gap') {
        const value = argv[++i];
        if (value !== undefined) parsed.positionals.push(value);
      }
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

export async function main(argv: string[], io: Io): Promise<number> {
  let log: ReturnType<typeof maskedLog> | undefined;
  try {
    const parsed = parseArgs(argv);
    if (parsed.help || parsed.command === undefined) {
      io.out(helpText());
      return parsed.help ? EXIT_OK : EXIT_USAGE;
    }
    if (parsed.command === 'version') {
      io.out(`Z Desk ${VERSION}`);
      return EXIT_OK;
    }
    const command = findCommand(parsed.command);
    if (!command) throw new UsageError(`Không có lệnh "${parsed.command}". Gõ zdesk --help để xem lệnh.`);
    const cwd = io.cwd ?? process.cwd();
    const configPath = resolveConfigPath(parsed.config, io.env ?? process.env, cwd);
    // Bản cửa sổ ghi trực tiếp, còn serve được chuyển cả stdout và stderr vào zdesk.log.
    if (parsed.command === 'serve' || parsed.command === 'ui') {
      log = maskedLog(configPath, io);
      io = { ...io, out: log.out, err: log.err };
    }
    let loaded: Promise<ZDeskConfig> | undefined;
    return await command.run({
      args: parsed.positionals,
      argsFile: parsed.argsFile,
      json: parsed.json,
      cwd,
      io,
      configPath,
      config: () => (loaded ??= loadConfig(configPath)),
    });
  } catch (error) {
    if (error instanceof RemoteSetupError || error instanceof AutostartError) {
      io.err(error.message);
      return EXIT_FAILED;
    }
    if (error instanceof UsageError || error instanceof ConfigError) {
      io.err(error.message);
      return EXIT_USAGE;
    }
    if (error instanceof ZDeskError) {
      io.err(`[${error.code}] ${error.message}`);
      if (error.detail) io.err(`Dòng cuối server in ra:\n${indent(error.detail)}`);
      return EXIT_FAILED;
    }
    io.err(`Lỗi không mong đợi: ${(error as Error).stack ?? String(error)}`);
    return EXIT_FAILED;
  } finally {
    await log?.flush();
  }
}
