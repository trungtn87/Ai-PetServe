export const memoryScript = String.raw`
ZDesk.panel('memory', async function (el, kit, route={}) {
  const { h, button, badge, card, message } = kit;
  const KINDS = [['me','Về bạn'],['how','Cách làm'],['project','Dự án'],['now','Đang làm']];
  const nameOf = k => (KINDS.find(x => x[0] === k) || ['',''])[1];
  const side = s => s === 'phone' ? 'điện thoại' : 'PC';
  const day = ms => new Date(ms).toLocaleDateString('vi-VN', { day: 'numeric', month: 'numeric' });
  const clock = ms => new Date(ms).toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' });
  const run = body => kit.call('run', body);
  const data = await run({ op: 'list', sync: true });
  if (data.offline) { el.append(message(data.offline, 'warn')); return; }

  const filter = route.kind || 'all';
  const query = route.query || '';
  const go = state => kit.open('memory', Object.assign({ kind: filter, query: query }, state));
  async function save(body, note) { await run(body); if (note) kit.toast(note, 'good'); await kit.refresh(); }

  // ---- Tình trạng ghép ----
  const top = card('Khớp với điện thoại');
  const last = Math.max(data.drive.at || 0, data.linkAt || 0);
  const good = data.drive.state === 'ok' || data.linkAt;
  top.head.append(badge(last ? 'Đã khớp · ' + clock(last) + ' ' + day(last) : 'Chưa khớp lần nào', good ? 'good' : 'warn'));
  if (data.drive.state === 'off') top.body.append(message('Chưa chọn thư mục PetServe Z trong Google Drive nên hai bên chỉ khớp khi cùng bật. Chọn thư mục ở trang Việc, phần Bộ nhớ trên Google Drive.', 'warn'));
  else if (data.drive.reason) top.body.append(message(data.drive.reason, 'warn'));
  if (data.drive.state === 'other') top.body.append(h('div', { class: 'actions' }, button('Ghép vào tài khoản này', async function () {
    if (!confirm('Ghép mọi điều đang có trên PC vào bộ nhớ của tài khoản Google này?')) return;
    await save({ op: 'adopt' }, 'Đã ghép.');
  })));
  top.body.append(message('Điều bạn lưu ở đây hoặc trên điện thoại đều vào chung một danh sách. AI chỉ nhận điều ghim, điều về bạn và tối đa 5 điều liên quan tới câu hỏi.'));
  if (data.always.chars > data.always.max) top.body.append(message('Điều ghim và điều về bạn đang dài ' + data.always.chars + ' ký tự, quá mức ' + data.always.max + '. Bỏ ghim bớt để AI nhận đủ.', 'warn'));
  el.append(top.el);

  function picker(value) {
    return h('select', { class: 'field', 'aria-label': 'Nhóm' }, KINDS.map(k => h('option', { value: k[0], selected: k[0] === value }, k[1])));
  }

  // ---- Xem lại ----
  if (data.review.length) {
    const c = card('Xem lại ' + data.review.length + ' điều cũ của PC');
    c.body.append(message('PC đã lâu không khớp với điện thoại. Giữ điều còn đúng, bỏ điều đã cũ.'),
      h('ul', { class: 'list' }, data.review.map(i => h('li', null, h('div', null, i.text, h('div', { class: 'sub' }, nameOf(i.kind))),
        h('div', { class: 'actions' }, button('Giữ', () => save({ op: 'review', id: i.id, keep: true })), button('Bỏ', () => save({ op: 'review', id: i.id, keep: false }), 'ghost'))))));
    el.append(c.el);
  }

  // ---- Thêm ----
  const add = card('Thêm điều cần nhớ');
  const text = h('textarea', { class: 'field', rows: '2', maxlength: '300', placeholder: 'Ví dụ: Báo cáo tuần viết dưới 80 từ', 'aria-label': 'Điều cần nhớ' });
  const kind = picker(filter === 'all' ? 'how' : filter);
  add.body.append(text, h('div', { class: 'actions' }, kind, button('Lưu', async function () {
    await save({ op: 'add', text: text.value, kind: kind.value }, 'Đã nhớ.');
  }, 'primary')));
  el.append(add.el);

  // ---- Danh sách ----
  const list = card('Danh sách');
  list.head.append(badge(data.items.length + '/' + data.max));
  const tabs = [['all','Tất cả']].concat(KINDS).map(function (k) {
    const b = h('button', { type: 'button', class: 'btn' + (filter === k[0] ? ' primary' : ''), 'aria-pressed': String(filter === k[0]), onclick: () => go({ kind: k[0] }) }, k[1]);
    return b;
  });
  const find = h('input', { type: 'search', class: 'field', value: query, placeholder: 'Tìm trong điều Z nhớ', 'aria-label': 'Tìm' });
  find.addEventListener('keydown', e => { if (e.key === 'Enter') go({ query: find.value.trim() }); });
  list.body.append(h('div', { class: 'actions' }, tabs), h('label', { class: 'field-label' }, 'Tìm'), find);
  let shown = data.items.filter(i => filter === 'all' || i.kind === filter);
  if (query) {
    const ids = (await run({ op: 'search', query: query })).ids;
    shown = shown.filter(i => ids.includes(i.id)).sort((a, b) => ids.indexOf(a.id) - ids.indexOf(b.id));
  }

  function about(i) {
    const parts = [nameOf(i.kind), 'ghi trên ' + side(i.from), day(i.at)];
    if (!i.on) parts.push('đang tắt, AI không dùng');
    if (i.expired) parts.push('đã hết hạn, AI không dùng');
    else if (i.until) parts.push('hết hạn ' + day(i.until));
    return parts.join(' · ');
  }
  const change = (i, what, more, note) => save(Object.assign({ op: 'change', id: i.id, change: what }, more), note);

  function row(i) {
    const li = h('li', { class: 'job-item' });
    const head = h('div', { class: 'job-heading' },
      h('div', null, h('strong', null, i.text), h('div', { class: 'sub' }, about(i))),
      i.alt.length ? badge('Có ' + (i.alt.length + 1) + ' bản', 'warn') : i.pin ? badge('Đã ghim', 'good') : null);
    const actions = h('div', { class: 'actions' },
      button('Sửa', () => edit(li, i)),
      button(i.pin ? 'Bỏ ghim' : 'Ghim', () => change(i, 'pin', { value: !i.pin })),
      button(i.on ? 'Tắt tạm' : 'Bật lại', () => change(i, 'on', { value: !i.on })),
      i.until ? button('Thêm 14 ngày', () => change(i, 'extend')) : null,
      button('Quên', () => change(i, 'forget', {}, 'Đã quên. Bạn có 7 ngày để lấy lại.'), 'danger'));
    li.append(head);
    if (i.alt.length) {
      li.append(message('Hai máy cùng sửa điều này khi chưa khớp. Chọn bản đúng.', 'warn'),
        h('ul', { class: 'list' }, [i.text].concat(i.alt).map((t, n) => h('li', null, t, button('Dùng bản này', () => change(i, 'pick', { index: n - 1 }))))));
    }
    li.append(actions);
    return li;
  }

  function edit(li, i) {
    const box = h('textarea', { class: 'field', rows: '3', maxlength: '300', 'aria-label': 'Sửa điều này' });
    box.value = i.text;
    const k = picker(i.kind);
    li.replaceChildren(box, h('div', { class: 'actions' }, k,
      button('Lưu', () => change(i, 'edit', box.value === i.text ? { kind: k.value } : { text: box.value, kind: k.value }, 'Đã sửa.'), 'primary'),
      button('Hủy', () => kit.refresh(), 'ghost')));
    box.focus();
  }

  if (shown.length) list.body.append(h('ul', { class: 'list' }, shown.map(row)));
  else list.body.append(message(query ? 'Không có điều nào khớp.' : 'Chưa có điều nào. Thêm ở trên hoặc nhắn Z trên điện thoại: "Nhớ giúp mình: …".'));
  if (data.forgotten.length) {
    list.body.append(h('details', null, h('summary', null, 'Đã quên trong 7 ngày (' + data.forgotten.length + ')'),
      h('ul', { class: 'list' }, data.forgotten.map(i => h('li', null, h('div', null, i.text, h('div', { class: 'sub' }, 'Quên ' + day(i.at))),
        button('Lấy lại', () => change(i, 'restore', {}, 'Đã lấy lại.')))))));
  }
  el.append(list.el);
});
`;
