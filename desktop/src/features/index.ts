import { officeFeature } from './office.js';
import { agentFeature } from './agent.js';
import { memoryFeature } from './memory.js';
import { talkFeature } from './talk.js';
import { mcpFeature } from './mcp.js';
import { noticesFeature } from './notices.js';
import { remoteFeature } from './remote.js';
import { startupFeature } from './startup.js';
import { uiFeature } from './ui.js';
import type { Command, Feature } from './types.js';

/** Mọi chức năng của Z Desk, theo thứ tự hiện trong hướng dẫn. Thêm chức năng mới ở đây. */
export const FEATURES: readonly Feature[] = [uiFeature, mcpFeature, remoteFeature, noticesFeature, agentFeature, talkFeature, memoryFeature, startupFeature, officeFeature];

export function findCommand(name: string, features: readonly Feature[] = FEATURES): Command | undefined {
  for (const feature of features) {
    const command = feature.commands.find((c) => c.name === name);
    if (command) return command;
  }
  return undefined;
}

/** Báo lỗi sớm nếu hai chức năng khai báo trùng tên lệnh. */
export function assertUniqueCommands(features: readonly Feature[] = FEATURES): void {
  const seen = new Map<string, string>();
  for (const feature of features) {
    for (const command of feature.commands) {
      const owner = seen.get(command.name);
      if (owner) throw new Error(`Lệnh "${command.name}" bị khai báo ở cả ${owner} và ${feature.id}.`);
      seen.set(command.name, feature.id);
    }
  }
}
