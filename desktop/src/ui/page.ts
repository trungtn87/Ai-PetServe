import type { Feature } from '../features/types.js';
import { officeCss } from '../office/styles.js';
import { VERSION } from '../version.js';

/**
 * Trang giao diện Z Desk: một tệp HTML, một tệp CSS và một tệp JS dựng từ phần lõi cộng phần
 * script của từng chức năng. Không tải gì từ Internet.
 */

export function renderHtml(): string {
  return [
    '<!doctype html>',
    '<html lang="vi">',
    '<head>',
    '<meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width, initial-scale=1">',
    '<title>Z Desk</title>',
    '<link rel="icon" href="/favicon.svg" type="image/svg+xml">',
    '<link rel="stylesheet" href="/app.css">',
    '</head>',
    '<body>',
    '<div id="app"><p class="loading">Đang mở Z Desk…</p></div>',
    '<script src="/app.js"></script>',
    '</body>',
    '</html>',
  ].join('\n');
}

export function renderFavicon(): string {
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="#4f46e5"/><path d="M18 18h28v6L27 40h19v6H18v-6l19-16H18z" fill="#fff"/></svg>';
}

export function renderAppJs(features: readonly Feature[]): string {
  const list = features
    .filter((f) => f.ui)
    .map((f) => ({ id: f.id, label: f.ui!.label, title: f.title }));
  const parts = [
    "'use strict';",
    `const ZDESK_VERSION = ${JSON.stringify(VERSION)};`,
    `const ZDESK_FEATURES = ${JSON.stringify(list)};`,
    CORE_JS,
    ...features.filter((f) => f.ui).map((f) => `// ---- ${f.id} ----\n(function () {\n${f.ui!.script}\n})();`),
    'ZDesk.start();',
  ];
  return parts.join('\n\n');
}

const CORE_JS = String.raw`
const ZDesk = (function () {
  const renderers = {};
  let current = 'app';
  let locationState;
  let generation = 0;
  let alive = true;

  async function call(path, body) {
    let res;
    try {
      res = await fetch('/api/' + path, {
        method: 'POST',
        credentials: 'same-origin',
        headers: { 'content-type': 'application/json', 'x-zdesk': '1' },
        body: JSON.stringify(body || {}),
      });
    } catch (e) {
      gone();
      throw new Error('Z Desk đã tắt.');
    }
    const data = await res.json().catch(function () { return { ok: false, error: 'Z Desk không trả lời.' }; });
    if (!data.ok) throw new Error(data.error || 'Có lỗi.');
    return data.data;
  }

  function h(tag, props) {
    const el = document.createElement(tag);
    const attrs = props || {};
    Object.keys(attrs).forEach(function (k) {
      const v = attrs[k];
      if (v === null || v === undefined || v === false) return;
      if (k === 'class') el.className = v;
      else if (k.indexOf('on') === 0) el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v === true ? '' : String(v));
    });
    for (let i = 2; i < arguments.length; i++) append(el, arguments[i]);
    return el;
  }

  function append(el, child) {
    if (child === null || child === undefined || child === false) return;
    if (Array.isArray(child)) return child.forEach(function (c) { append(el, c); });
    el.append(child instanceof Node ? child : document.createTextNode(String(child)));
  }

  function button(label, onClick, kind) {
    const b = h('button', { type: 'button', class: 'btn ' + (kind || '') }, label);
    b.addEventListener('click', async function () {
      b.disabled = true;
      b.classList.add('busy');
      try { await onClick(); } catch (e) { toast(e.message, 'bad'); }
      finally { b.disabled = false; b.classList.remove('busy'); }
    });
    return b;
  }

  function badge(text, tone) { return h('span', { class: 'badge ' + (tone || '') }, text); }

  function card(title) {
    const body = h('div', { class: 'card-body' });
    const head = h('div', { class: 'card-head' }, h('h3', null, title));
    const el = h('section', { class: 'card' }, head, body);
    return { el: el, head: head, body: body };
  }

  function message(text, tone) { return h('p', { class: 'msg ' + (tone || '') }, text); }

  function toast(text, tone) {
    const t = h('div', { class: 'toast ' + (tone || '') }, text);
    document.body.append(t);
    setTimeout(function () { t.remove(); }, 5000);
  }

  function qr(rows) {
    const ns = 'http://www.w3.org/2000/svg';
    const n = rows.length;
    const svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('viewBox', '0 0 ' + (n + 8) + ' ' + (n + 8));
    svg.setAttribute('class', 'qr');
    svg.setAttribute('shape-rendering', 'crispEdges');
    const bg = document.createElementNS(ns, 'rect');
    bg.setAttribute('width', String(n + 8));
    bg.setAttribute('height', String(n + 8));
    bg.setAttribute('fill', '#fff');
    svg.append(bg);
    let d = '';
    rows.forEach(function (row, r) {
      for (let c = 0; c < row.length; c++) if (row[c] === '1') d += 'M' + (c + 4) + ' ' + (r + 4) + 'h1v1h-1z';
    });
    const path = document.createElementNS(ns, 'path');
    path.setAttribute('d', d);
    path.setAttribute('fill', '#111');
    svg.append(path);
    return svg;
  }

  function when(iso) {
    const d = new Date(iso);
    return isNaN(d.getTime()) ? String(iso) : d.toLocaleString('vi-VN');
  }

  function panel(id, render) { renderers[id] = render; }

  function kitFor(id, epoch) {
    return {
      call: function (action, body) { return call(id + '/' + action, body); },
      h: h, button: button, badge: badge, card: card, message: message, toast: toast, qr: qr, when: when,
      open: show,
      isCurrent: function () { return epoch === generation; },
      refresh: function () { if (epoch === generation) return show(id, locationState); },
    };
  }

  async function show(id, state) {
    const epoch = ++generation;
    current = id;
    locationState = state;
    document.querySelector('.main').scrollTop = 0;
    document.querySelector('.side').classList.remove('expanded');
    document.getElementById('toggle-nav').setAttribute('aria-expanded', 'false');
    document.querySelectorAll('.nav button').forEach(function (b) {
      b.classList.toggle('active', b.dataset.id === id);
      b.removeAttribute('aria-current');
    });
    const meta = ZDESK_FEATURES.find(function (f) { return f.id === id; });
    const title = document.getElementById('page-title');
    title.textContent = meta ? meta.title : 'Tổng quan';
    const content = document.getElementById('content');
    content.replaceChildren(h('p', { class: 'loading' }, 'Đang tải…'));
    const box = h('div', { class: 'panel' });
    try {
      await renderers[id](box, kitFor(id, epoch), state);
      if (generation === epoch) content.replaceChildren(box);
    } catch (e) {
      if (generation === epoch) content.replaceChildren(message(e.message, 'bad'));
    }
  }

  function gone() {
    if (!alive) return;
    alive = false;
    document.body.replaceChildren(h('div', { class: 'gone' }, h('h2', null, 'Z Desk đã tắt'), h('p', null, 'Bấm đúp Z Desk.exe để mở lại.')));
  }

  function start() {
    const office = ZDESK_FEATURES.some(f => f.id === 'office');
    const nav = h('nav', { class: 'nav' },
      office && h('div', { id: 'office-nav' },
        h('button', { type: 'button', 'data-id': 'office', onclick: () => show('office') }, 'Văn phòng AI')),
      office && h('div', { class: 'nav-caption' }, 'Hệ thống'),
      h('button', { type: 'button', 'data-id': 'app', onclick: function () { show('app'); } }, 'Tổng quan'),
      ZDESK_FEATURES.filter(f => f.id !== 'office').map(function (f) {
        return h('button', { type: 'button', 'data-id': f.id, onclick: function () { show(f.id); } }, f.label);
      }));
    const quit = button('Thoát Z Desk', async function () {
      if (!confirm('Thoát Z Desk? Việc nhận lệnh đang chạy nền (nếu có) vẫn tiếp tục.')) return;
      await call('app/quit').catch(function () {});
      gone();
    }, 'ghost');
    const side = h('aside', { class: 'side' },
      h('div', { class: 'brand' }, h('img', { src: '/favicon.svg', alt: '' }), h('div', null, h('strong', null, 'Z Desk'), h('small', { id: 'version' }, 'phiên bản ' + ZDESK_VERSION)),
        h('button', { id:'toggle-nav', type:'button', class:'btn', 'aria-expanded':'false', onclick: function(){
          this.setAttribute('aria-expanded', String(side.classList.toggle('expanded')));
        } }, 'Menu')),
      nav, h('div', { class: 'side-foot' }, quit));
    const main = h('main', { class: 'main' },
      h('header', { class: 'top' }, h('h2', { id: 'page-title' }, ''), button('Làm mới', function () { return show(current, locationState); }, 'ghost')),
      h('div', { id: 'content' }));
    document.getElementById('app').replaceChildren(side, main);
    show(office ? 'office' : 'app');
    setInterval(function () { if (alive) call('app/ping').catch(function () {}); }, 5000);
  }

  panel('app', async function (el, kit) {
    const info = await call('app/info');
    document.getElementById('version').textContent = 'phiên bản ' + info.version;
    const c = card('Máy tính này');
    c.body.append(
      h('dl', { class: 'facts' },
        h('dt', null, 'Tên máy'), h('dd', null, info.machine),
        h('dt', null, 'Tệp cấu hình'), h('dd', { class: 'mono' }, info.configPath)));
    if (info.configOk) c.body.append(message('Cấu hình đọc được: ' + info.serverCount + ' MCP server, ' + (info.remote ? 'đã bật điều khiển từ xa.' : 'chưa bật điều khiển từ xa.'), 'good'));
    else c.body.append(message(info.configError, info.configExists ? 'bad' : 'warn'));
    const actions = h('div', { class: 'actions' });
    if (!info.configExists) actions.append(kit.button('Tạo tệp cấu hình', async function () { await call('app/create-config'); kit.toast('Đã tạo tệp cấu hình.', 'good'); await kit.refresh(); }, 'primary'));
    if (info.canOpen && info.configExists) actions.append(kit.button('Sửa tệp cấu hình', function () { return call('app/open-config'); }));
    if (info.canOpen) actions.append(kit.button('Mở thư mục', function () { return call('app/open-folder'); }, 'ghost'));
    c.body.append(actions);
    el.append(c.el);
    const tips = card('Bắt đầu');
    tips.body.append(h('ol', { class: 'steps' },
      h('li', null, 'Thêm MCP server vào tệp cấu hình, rồi mở mục MCP server để kiểm tra.'),
      h('li', null, 'Cài Tailscale, rồi ở mục Điều khiển từ xa bấm Bật nhận lệnh và ghép cặp điện thoại.'),
      h('li', null, 'Bật Tự chạy để Z Desk nhận lệnh mỗi lần mở máy.')));
    el.append(tips.el);
  });

  return { panel: panel, start: start, h: h };
})();
`;

export function renderCss(): string {
  return CSS + officeCss;
}

const CSS = `
:root { --accent: #4f46e5; --accent-soft: #eef2ff; --bg: #f6f7fb; --card: #fff; --text: #1f2333; --muted: #667085; --line: #e4e7ec;
  --good: #067647; --good-bg: #ecfdf3; --warn: #b54708; --warn-bg: #fffaeb; --bad: #b42318; --bad-bg: #fef3f2; color-scheme: light; }
@media (prefers-color-scheme: dark) { :root { --accent: #818cf8; --accent-soft: #23264a; --bg: #14161f; --card: #1d2030; --text: #e6e8f0; --muted: #98a2b3;
  --line: #2c3044; --good: #47cd89; --good-bg: #0f2a1d; --warn: #fdb022; --warn-bg: #2d2210; --bad: #f97066; --bad-bg: #2f1513; color-scheme: dark; } }
* { box-sizing: border-box; }
html, body { margin: 0; height: 100%; }
body { font: 14px/1.5 "Segoe UI", system-ui, -apple-system, sans-serif; background: var(--bg); color: var(--text); }
#app { display: flex; height: 100vh; }
.loading { color: var(--muted); padding: 24px; }
.side { width: 220px; background: var(--card); border-right: 1px solid var(--line); display: flex; flex-direction: column; padding: 16px 12px; }
.brand { display: flex; gap: 10px; align-items: center; padding: 4px 8px 16px; }
.brand img { width: 36px; height: 36px; }
.brand strong { display: block; font-size: 16px; }
.brand small { color: var(--muted); }
.nav { display: flex; flex-direction: column; gap: 2px; flex: 1; }
.nav button { text-align: left; border: 0; background: none; color: var(--text); padding: 9px 12px; border-radius: 8px; font: inherit; cursor: pointer; }
.nav button:hover { background: var(--bg); }
.nav button.active { background: var(--accent-soft); color: var(--accent); font-weight: 600; }
.side-foot { padding-top: 12px; border-top: 1px solid var(--line); }
.side-foot .btn { width: 100%; }
.main { flex: 1; overflow: auto; }
.top { display: flex; align-items: center; justify-content: space-between; padding: 20px 28px 8px; }
.top h2 { margin: 0; font-size: 20px; }
#content { padding: 8px 28px 28px; }
.panel { display: flex; flex-direction: column; gap: 16px; max-width: 860px; }
.card { background: var(--card); border: 1px solid var(--line); border-radius: 12px; }
.card-body pre { white-space: pre-wrap; overflow-wrap: anywhere; font: inherit; }
.card-head { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 14px 18px 0; }
.card-head h3 { margin: 0; font-size: 15px; }
.card-body { padding: 10px 18px 16px; }
.facts { display: grid; grid-template-columns: max-content 1fr; gap: 6px 16px; margin: 0 0 10px; }
.facts dt { color: var(--muted); }
.facts dd { margin: 0; word-break: break-all; }
.mono { font-family: Consolas, ui-monospace, monospace; font-size: 13px; }
.actions { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 10px; }
.btn { border: 1px solid var(--line); background: var(--card); color: var(--text); padding: 7px 14px; border-radius: 8px; font: inherit; cursor: pointer; }
.btn:hover { border-color: var(--accent); }
.btn.primary { background: var(--accent); border-color: var(--accent); color: #fff; }
.btn.danger { color: var(--bad); }
.btn.ghost { background: transparent; }
.btn:disabled { opacity: .6; cursor: progress; }
.badge { display: inline-block; padding: 2px 10px; border-radius: 99px; font-size: 12px; background: var(--bg); color: var(--muted); }
.badge.good { background: var(--good-bg); color: var(--good); }
.badge.warn { background: var(--warn-bg); color: var(--warn); }
.badge.bad { background: var(--bad-bg); color: var(--bad); }
.msg { margin: 6px 0; padding: 8px 12px; border-radius: 8px; background: var(--bg); white-space: pre-wrap; }
.msg.good { background: var(--good-bg); color: var(--good); }
.msg.warn { background: var(--warn-bg); color: var(--warn); }
.msg.bad { background: var(--bad-bg); color: var(--bad); }
.list { list-style: none; margin: 0; padding: 0; }
.list li { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 10px 0; border-top: 1px solid var(--line); }
.list li:first-child { border-top: 0; }
.list li.job-item { display: block; }
.job-heading { display: flex; justify-content: space-between; gap: 12px; align-items: center; }
.rules-preview { white-space: pre-wrap; }
.list .sub { color: var(--muted); font-size: 12px; }
table { width: 100%; border-collapse: collapse; margin-top: 8px; }
th, td { text-align: left; padding: 6px 8px; border-top: 1px solid var(--line); vertical-align: top; }
th { color: var(--muted); font-weight: 500; }
.field-label { display: block; color: var(--muted); margin: 10px 0 4px; }
textarea.field { font: inherit; resize: vertical; }
.talk { display: flex; flex-direction: column; gap: 8px; margin-bottom: 12px; }
.say { max-width: 85%; padding: 8px 12px; border-radius: 12px; white-space: pre-wrap; overflow-wrap: anywhere; }
.say.me { align-self: flex-end; background: var(--accent-soft); }
.say.z { align-self: flex-start; background: var(--bg); }
.talk .sub { color: var(--muted); font-size: 12px; }
details summary { cursor: pointer; margin-top: 6px; }
.field { width: 100%; padding: 7px 10px; border: 1px solid var(--line); border-radius: 8px; background: var(--bg); color: var(--text); }
.field:focus { outline: 2px solid var(--accent); outline-offset: -1px; }
.qr-box { display: flex; gap: 20px; align-items: center; flex-wrap: wrap; }
.qr { width: 240px; height: 240px; border-radius: 8px; border: 1px solid var(--line); }
.steps { margin: 0; padding-left: 20px; }
.toast { position: fixed; right: 20px; bottom: 20px; max-width: 420px; padding: 10px 14px; border-radius: 10px; background: var(--text); color: var(--card); box-shadow: 0 6px 24px rgba(0,0,0,.2); }
.toast.bad { background: var(--bad); color: #fff; }
.toast.good { background: var(--good); color: #fff; }
.gone { margin: 20vh auto; text-align: center; color: var(--muted); }
`;
