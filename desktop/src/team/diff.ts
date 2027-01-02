/** So hai bản chữ theo dòng, đủ để Owner xem chỗ đã sửa. */
export interface Line { t: ' ' | '+' | '-' | '…'; s: string }
const CONTEXT = 2;
const MAX_LINES = 400;
const MAX_CELLS = 4_000_000;

export const isText = (b: Buffer) => !b.subarray(0, 8000).includes(0);

export function diffLines(before: string, after: string): { lines: Line[]; more: boolean } {
  const a = before.split(/\r?\n/), b = after.split(/\r?\n/);
  let head = 0;
  while (head < a.length && head < b.length && a[head] === b[head]) head++;
  let tail = 0;
  while (tail < a.length - head && tail < b.length - head && a[a.length - 1 - tail] === b[b.length - 1 - tail]) tail++;
  const x = a.slice(head, a.length - tail), y = b.slice(head, b.length - tail);
  const all: Line[] = a.slice(0, head).map((s) => ({ t: ' ', s }));
  const n = x.length, m = y.length;
  if (n * m > MAX_CELLS) {
    // Tệp quá khác nhau: hiện cả đoạn cũ rồi cả đoạn mới.
    all.push(...x.map((s): Line => ({ t: '-', s })), ...y.map((s): Line => ({ t: '+', s })));
  } else {
    const w = m + 1;
    const best = new Uint32Array((n + 1) * w);
    for (let i = n - 1; i >= 0; i--)
      for (let j = m - 1; j >= 0; j--)
        best[i * w + j] = x[i] === y[j] ? best[(i + 1) * w + j + 1]! + 1 : Math.max(best[(i + 1) * w + j]!, best[i * w + j + 1]!);
    let i = 0, j = 0;
    while (i < n || j < m) {
      if (i < n && j < m && x[i] === y[j]) {
        all.push({ t: ' ', s: x[i]! });
        i++;
        j++;
      } else if (i < n && (j === m || best[(i + 1) * w + j]! >= best[i * w + j + 1]!)) all.push({ t: '-', s: x[i++]! });
      else all.push({ t: '+', s: y[j++]! });
    }
  }
  all.push(...a.slice(a.length - tail).map((s): Line => ({ t: ' ', s })));
  const near = new Uint8Array(all.length);
  all.forEach((l, i) => {
    if (l.t !== ' ') near.fill(1, Math.max(0, i - CONTEXT), i + CONTEXT + 1);
  });
  const lines: Line[] = [];
  all.forEach((l, i) => {
    if (near[i]) lines.push({ t: l.t, s: l.s.slice(0, 500) });
    else if (lines.length && lines.at(-1)!.t !== '…') lines.push({ t: '…', s: '' });
  });
  if (lines.at(-1)?.t === '…') lines.pop();
  return { lines: lines.slice(0, MAX_LINES), more: lines.length > MAX_LINES };
}
