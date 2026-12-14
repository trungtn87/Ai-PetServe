// Vẽ biểu tượng Z Desk (ô vuông bo góc màu chàm, chữ Z trắng) thành tệp .ico, không cần ảnh có sẵn.
import { deflateSync } from 'node:zlib';

const INDIGO = [79, 70, 229];

function insideRoundedSquare(x, y) {
  const m = 0.04;
  const r = 0.22;
  if (x < m || y < m || x > 1 - m || y > 1 - m) return false;
  const cx = Math.min(Math.max(x, m + r), 1 - m - r);
  const cy = Math.min(Math.max(y, m + r), 1 - m - r);
  return (x - cx) ** 2 + (y - cy) ** 2 <= r * r;
}

function insideZ(x, y) {
  const inX = x >= 0.27 && x <= 0.73;
  if (inX && y >= 0.24 && y <= 0.36) return true;
  if (inX && y >= 0.64 && y <= 0.76) return true;
  // Nét chéo nối đầu phải thanh trên với đầu trái thanh dưới.
  if (y < 0.36 || y > 0.64) return false;
  const center = 0.655 - ((y - 0.36) / 0.28) * 0.31;
  return Math.abs(x - center) <= 0.075;
}

/** Điểm ảnh RGBA cỡ size×size, khử răng cưa bằng cách lấy mẫu 4×4 trong mỗi điểm. */
export function iconPixels(size) {
  const data = Buffer.alloc(size * size * 4);
  const n = 4;
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      let cover = 0;
      let white = 0;
      for (let sy = 0; sy < n; sy++) {
        for (let sx = 0; sx < n; sx++) {
          const x = (px + (sx + 0.5) / n) / size;
          const y = (py + (sy + 0.5) / n) / size;
          if (insideRoundedSquare(x, y)) {
            cover++;
            if (insideZ(x, y)) white++;
          }
        }
      }
      const i = (py * size + px) * 4;
      if (cover === 0) continue;
      const w = white / cover;
      for (let c = 0; c < 3; c++) data[i + c] = Math.round(INDIGO[c] * (1 - w) + 255 * w);
      data[i + 3] = Math.round((cover / (n * n)) * 255);
    }
  }
  return data;
}

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});

function crc32(buf) {
  let c = 0xffffffff;
  for (const b of buf) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type, body) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(body.length);
  const typed = Buffer.concat([Buffer.from(type, 'ascii'), body]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(typed));
  return Buffer.concat([len, typed, crc]);
}

export function png(size) {
  const pixels = iconPixels(size);
  const raw = Buffer.alloc(size * (size * 4 + 1));
  for (let y = 0; y < size; y++) pixels.copy(raw, y * (size * 4 + 1) + 1, y * size * 4, (y + 1) * size * 4);
  const header = Buffer.alloc(13);
  header.writeUInt32BE(size, 0);
  header.writeUInt32BE(size, 4);
  header[8] = 8; // 8 bit mỗi kênh
  header[9] = 6; // RGBA
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

/** Tệp .ico chứa ảnh PNG các cỡ 16, 32, 48, 256 (Windows Vista trở lên đọc được). */
export function ico(sizes = [16, 32, 48, 256]) {
  const images = sizes.map(png);
  const head = Buffer.alloc(6 + 16 * sizes.length);
  head.writeUInt16LE(0, 0);
  head.writeUInt16LE(1, 2);
  head.writeUInt16LE(sizes.length, 4);
  let offset = head.length;
  sizes.forEach((size, i) => {
    const e = 6 + 16 * i;
    head[e] = size >= 256 ? 0 : size;
    head[e + 1] = size >= 256 ? 0 : size;
    head.writeUInt16LE(1, e + 4);
    head.writeUInt16LE(32, e + 6);
    head.writeUInt32LE(images[i].length, e + 8);
    head.writeUInt32LE(offset, e + 12);
    offset += images[i].length;
  });
  return Buffer.concat([head, ...images]);
}

/** Đổi tệp .exe Windows sang kiểu cửa sổ (không mở màn hình đen). Trả về kiểu cũ. */
export function setGuiSubsystem(buf) {
  const pe = buf.readUInt32LE(0x3c);
  if (buf.toString('latin1', pe, pe + 4) !== 'PE\0\0') throw new Error('Không phải tệp PE');
  const at = pe + 0x5c; // 4 (chữ ký) + 20 (COFF) + 68 (vị trí Subsystem trong optional header)
  const old = buf.readUInt16LE(at);
  buf.writeUInt16LE(2, at);
  return old;
}
