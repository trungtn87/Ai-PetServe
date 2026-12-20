import { isIPv4 } from 'node:net';
import os from 'node:os';

type Interfaces = NodeJS.Dict<os.NetworkInterfaceInfo[]>;

/** Địa chỉ Tailscale nằm trong dải 100.64.0.0/10. */
export function isTailscaleAddress(ip: string): boolean {
  if (!isIPv4(ip)) return false;
  const [first, second] = ip.split('.');
  return first === '100' && Number(second) >= 64 && Number(second) <= 127;
}

export function findTailscaleAddress(interfaces: Interfaces = os.networkInterfaces()): string | undefined {
  for (const list of Object.values(interfaces)) {
    for (const info of list ?? []) {
      if (info.family === 'IPv4' && !info.internal && isTailscaleAddress(info.address)) return info.address;
    }
  }
  return undefined;
}

export interface WakeTarget {
  mac: string;
  broadcast: string;
  interfaceName: string;
}

/**
 * Đoán card mạng dây để Wake-on-LAN: bỏ Tailscale, Wi-Fi và card ảo,
 * ưu tiên tên có "Ethernet". Owner ghi remote.wakeMac nếu đoán sai.
 */
export function guessWakeTarget(interfaces: Interfaces = os.networkInterfaces(), macOverride?: string): WakeTarget | undefined {
  const candidates: (WakeTarget & { score: number })[] = [];
  for (const [name, list] of Object.entries(interfaces)) {
    for (const info of list ?? []) {
      if (info.family !== 'IPv4' || info.internal || isTailscaleAddress(info.address)) continue;
      if (/wi-?fi|wlan|wireless|vethernet|virtual|vmware|virtualbox|hyper-v|docker|tailscale|loopback/i.test(name)) continue;
      if (!info.mac || info.mac === '00:00:00:00:00:00') continue;
      const score = /ethernet|^eth|^en/i.test(name) ? 2 : 1;
      candidates.push({ mac: info.mac.toUpperCase(), broadcast: broadcastOf(info.address, info.netmask), interfaceName: name, score });
    }
  }
  candidates.sort((a, b) => b.score - a.score);
  const best = candidates[0];
  if (macOverride) {
    const match = candidates.find((c) => c.mac === macOverride);
    return { mac: macOverride, broadcast: match?.broadcast ?? best?.broadcast ?? '255.255.255.255', interfaceName: match?.interfaceName ?? 'remote.wakeMac' };
  }
  if (!best) return undefined;
  const { score: _score, ...target } = best;
  return target;
}

export function broadcastOf(ip: string, netmask: string): string {
  const a = ip.split('.').map(Number);
  const m = netmask.split('.').map(Number);
  if (a.length !== 4 || m.length !== 4) return '255.255.255.255';
  return a.map((part, i) => (part | (~m[i]! & 255)) & 255).join('.');
}
