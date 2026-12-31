export const talkScript = String.raw`
ZDesk.panel('talk', async function (el, kit) {
  const { h, button, card, message } = kit;
  const clock = ms => new Date(ms).toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' });
  const run = body => kit.call('run', body);
  let data = await run({ op: 'talk.view' });
  if (data.offline) { el.append(message(data.offline, 'warn')); return; }

  const inbox = h('div'), log = h('div', { class: 'talk' }), note = h('div');
  const input = h('textarea', { class: 'field', rows: 3, maxlength: 4000, placeholder: 'Hỏi Z…', 'aria-label': 'Câu hỏi cho Z' });
  const actions = h('div', { class: 'actions' });
  const act = async body => { data = await run(body); draw(); };

  async function send() {
    const text = input.value.trim();
    if (!text || data.pending) return;
    data = await run({ op: 'talk.ask', text: text });
    input.value = '';
    draw();
    wait();
  }
  let waiting = false;
  async function wait() {
    if (waiting) return;
    waiting = true;
    try {
      while (data.pending && kit.isCurrent()) {
        await new Promise(done => setTimeout(done, 1000));
        if (!kit.isCurrent()) return;
        data = await run({ op: 'talk.view' });
      }
    } catch (e) { kit.toast(e.message, 'bad'); }
    finally { waiting = false; }
    if (kit.isCurrent()) draw();
  }

  function bubble(e) {
    const extra = h('div', { class: 'sub' }, (e.phone ? 'Từ điện thoại' : 'AI trên PC') + ' · ' + clock(e.at));
    const parts = [h('div', { class: 'say me' }, e.question), h('div', { class: 'say z' }, e.answer, extra)];
    if (e.used) parts.push(h('details', { class: 'sub' }, h('summary', null, 'Dùng ' + e.used + ' điều Z nhớ'), e.usedTexts.map(t => h('div', null, '- ' + t))));
    if (e.saved) parts.push(h('div', { class: 'msg good' }, 'Đã nhớ: ' + e.saved + ' ', button('Hoàn tác', () => act({ op: 'talk.undo', id: e.id }), 'ghost')));
    else if (e.saved === null) parts.push(h('div', { class: 'sub' }, 'Đã bỏ điều vừa nhớ.'));
    if (e.ask) parts.push(h('div', { class: 'msg' }, 'Z nhớ điều này nhé? “' + e.ask + '” ',
      button('Nhớ', () => act({ op: 'talk.keep', id: e.id, accept: true })), ' ',
      button('Thôi', () => act({ op: 'talk.keep', id: e.id, accept: false }), 'ghost')));
    return parts;
  }

  function draw() {
    if (data.offline) { el.replaceChildren(message(data.offline, 'warn')); return; }
    inbox.replaceChildren();
    if (data.inbox) inbox.append(h('div', { class: 'msg good' }, 'Tiếp chuyện từ điện thoại · ' + clock(data.inbox.at) + ': “' + data.inbox.first.slice(0, 120) + '” ',
      button('Tiếp tục', () => act({ op: 'talk.take', id: data.inbox.id, accept: true }), 'primary'), ' ',
      button('Bỏ qua', () => act({ op: 'talk.take', id: data.inbox.id, accept: false }), 'ghost')));
    log.replaceChildren();
    for (const e of data.entries) log.append(...bubble(e));
    if (data.pending) log.append(h('div', { class: 'say me' }, data.pending), h('div', { class: 'say z' }, 'Z đang trả lời…'));
    if (!data.entries.length && !data.pending) log.append(message('Hỏi AI trên PC ngay tại đây. Chuyện chỉ giữ 12 giờ và mất khi tắt nhận lệnh.'));
    note.replaceChildren();
    if (data.problem) note.append(message(data.problem, 'warn'));
    else if (data.reason) note.append(message(data.reason, 'warn'));
    if (data.sentAt) note.append(message('Đã để sẵn cho điện thoại lúc ' + clock(data.sentAt) + '. Mở Chat của Z trên điện thoại rồi bấm Tiếp tục.', 'good'));
    if (data.draft && !input.value) { input.value = data.draft; data.draft = ''; }
    actions.replaceChildren(
      data.pending ? button('Dừng', () => act({ op: 'talk.stop' })) : button('Gửi', send, 'primary'),
      button('Tiếp chuyện trên điện thoại', async function () {
        const sent = await run({ op: 'talk.send' });
        kit.toast('Đã chuyển ' + sent.turns + ' lượt gần nhất.' + (sent.drive ? ' Tắt PC cũng được khi Drive đồng bộ xong.' : ' Để PC bật tới khi điện thoại nhận.'), 'good');
        await act({ op: 'talk.view' });
      }),
      button('Xóa', async function () { if (confirm('Xóa cuộc trò chuyện này trên PC?')) await act({ op: 'talk.clear' }); }, 'ghost'));
  }

  input.addEventListener('keydown', function (e) {
    if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) { e.preventDefault(); send().catch(x => kit.toast(x.message, 'bad')); }
  });
  const c = card('Trò chuyện');
  c.body.append(inbox, log, note, input, actions);
  el.append(c.el);
  draw();
  if (data.pending) wait();

  // Chuyện từ điện thoại có thể tới khi trang đang mở.
  const poll = setInterval(async function () {
    if (!kit.isCurrent()) { clearInterval(poll); return; }
    if (data.pending || waiting) return;
    try {
      const next = await run({ op: 'talk.view' });
      const id = x => x && x.inbox ? x.inbox.id : '';
      if (!waiting && kit.isCurrent() && (id(next) !== id(data) || next.sentAt !== data.sentAt || next.ready !== data.ready)) { data = next; draw(); }
    } catch (e) { clearInterval(poll); }
  }, 5000);
});
`;
