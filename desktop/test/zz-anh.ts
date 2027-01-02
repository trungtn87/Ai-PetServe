// Máy chủ tạm để chụp màn hình với dữ liệu giả. Chỉ nằm ở nhánh chụp ảnh.
import http from 'node:http';
import { appendFileSync } from 'node:fs';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { officeFeature } from '../src/features/office.js';
import { talkFeature } from '../src/features/talk.js';
import { agentFeature } from '../src/features/agent.js';
import { remoteFeature } from '../src/features/remote.js';
import { renderAppJs, renderCss, renderHtml } from '../src/ui/page.js';
import { teamRig } from './team-fakes.js';

const r = await teamRig({ after() {} } as never);
const ids: string[] = [];
const view = await r.office.view();
const sample = (await r.op('sample')).id;
const shop = (await r.op('open', { id: sample })).folder;
await r.op('unlink', { id: sample });
ids.push((await r.op('link', { id: view.projects[0]!.id, folder: shop })).id);
const ship = path.join(r.dir, 'giao-do-an');
await mkdir(ship);
ids.push((await r.op('link', { id: view.projects[1]!.id, folder: ship, create: true })).id);
await mkdir(path.join(r.dir, 'hoc-tieng-anh'));
await mkdir(path.join(r.dir, 'hoc-tieng-anh/.agents'));
await writeFile(path.join(r.dir, 'hoc-tieng-anh/.agents/hooks.json'), '{\n  "PreToolUse": [{ "command": "scripts/kiem-tra.cmd" }]\n}');
r.registry.push({ id: 'x1', name: 'Học tiếng Anh', folder: path.join(r.dir, 'hoc-tieng-anh') });
const [a, b] = ids as [string, string];
r.flags.act = async () => {
  await mkdir(path.join(shop, 'ket-qua'), { recursive: true });
  await writeFile(path.join(shop, 'ket-qua/bao-cao-tuan-2027-01-04.md'), '# Báo cáo tuần\n\n- Tổng 20.970.000 đ\n');
  await writeFile(path.join(shop, 'so-sach/bang-gia.csv'), (await readFile(path.join(shop, 'so-sach/bang-gia.csv'), 'utf8')).replace('370000', '365000'));
  return { text: 'Đã xong. Tổng tuần 20.970.000 đ, bán chạy nhất là Mực ống với 35 kg.\nMình để nhận xét lên đầu báo cáo.\n[[NHỚ project]] Báo cáo tuần để nhận xét lên đầu' };
};
await r.ask(a, 'Làm báo cáo tuần này. Từ giờ báo cáo tuần để nhận xét lên đầu nhé');
r.flags.act = async () => ({ text: 'Mình soạn việc này thành skill để lần sau gọi là làm đúng.\n[[SKILL bao-cao-thang]]\nmô tả: Gộp bốn tuần thành báo cáo tháng, nhận xét để đầu trang.\n1. Gộp tệp\n2. Viết nhận xét\n[[HẾT SKILL]]' });
await r.ask(a, 'Cuối tháng cứ làm đúng như vậy');
r.flags.act = async () => ({ text: 'Cần chạy script để đẩy bảng giá lên web.', tools: [{ name: 'run_command', parameters: { CommandLine: 'node scripts/day-bang-gia.js' }, error: 'Permission denied' }] });
await r.ask(a, 'Chạy luôn script đẩy bảng giá lên web đi');
r.flags.act = async ({ signal }) => { await new Promise((_, no) => signal.addEventListener('abort', () => no(new Error('x')))); return {}; };
await r.op('ask', { id: b, text: 'Xếp bảng giao hàng sáng nay' });
const mode = process.env.ANH_KHOA;
const real = r.op;
const drive = `
window.addEventListener('error',e=>fetch('/loi',{method:'POST',body:String(e.message)+' '+e.lineno}));
window.addEventListener('unhandledrejection',e=>fetch('/loi',{method:'POST',body:'hứa '+String(e.reason&&e.reason.stack||e.reason)}));
const want=new URLSearchParams(location.search).get('ca');
const find=(t,root=document)=>[...root.querySelectorAll('button')].find(b=>b.getAttribute('aria-label')===t||b.textContent.trim()===t);
const wait=async t=>{for(let i=0;i<200;i++){const d=document.querySelector('dialog');const b=d&&find(t,d)||find(t);if(b)return b;await new Promise(d=>setTimeout(d,30));}fetch('/loi',{method:'POST',body:'không thấy nút '+t});};
(async()=>{for(const step of (want||'').split('|').filter(Boolean)){const b=await wait(step);if(b)b.click();await new Promise(d=>setTimeout(d,400));}})();`;
http.createServer(async (req, res) => {
  const url = new URL(req.url!, 'http://x');
  const send = (type: string, body: string) => { res.setHeader('content-type', type + '; charset=utf-8'); res.end(body); };
  if (req.method === 'GET') {
    if (url.pathname === '/app.js') return send('text/javascript', renderAppJs([talkFeature, agentFeature, remoteFeature, officeFeature]) + '\n' + drive);
    if (url.pathname === '/app.css') return send('text/css', renderCss());
    if (url.pathname === '/favicon.svg') return send('image/svg+xml', (await import('../src/ui/page.js')).renderFavicon());
    return send('text/html', renderHtml());
  }
  const chunks: Buffer[] = [];
  for await (const c of req) chunks.push(c as Buffer);
  const raw = Buffer.concat(chunks).toString();
  if (url.pathname === '/loi') { appendFileSync('loi.txt', raw + '\n'); return send('text/plain', ''); }
  const body = raw ? JSON.parse(raw) : {};
  try {
    let data: unknown = {};
    if (url.pathname === '/api/office/view') data = await r.office.view(body.projectId);
    if (url.pathname === '/api/office/team') {
      if (typeof body.folder === 'string') body.folder = body.folder.replace(/^D:\\Du an/, r.dir);
      const got = await real(String(body.op).replace('team.', ''), body);
      if (got?.gate) got.gate = mode ? { state: 'locked', found: 'C:\\Users\\demo\\AppData\\Local\\agy\\bin\\agy.exe' } : got.gate;
      // Đường dẫn giả cho giống máy Owner.
      data = JSON.parse(JSON.stringify(got).replaceAll(JSON.stringify(path.join(r.dir, 'Z Desk')).slice(1, -1), 'D:\\\\Du an').replaceAll(JSON.stringify(r.dir).slice(1, -1), 'D:\\\\Du an'));
    }
    send('application/json', JSON.stringify({ ok: true, data }));
  } catch (e) { send('application/json', JSON.stringify({ ok: false, error: (e as Error).message })); }
}).listen(Number(process.env.ANH_CONG ?? 4777), '127.0.0.1', () => console.log('san sang'));
