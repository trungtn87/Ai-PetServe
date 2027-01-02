/** Phần trợ lý dự án của trang Văn phòng AI. Ghép vào office.ui.ts, dùng chung bộ vẽ của trang đó. */
export const teamScript = String.raw`
const TEAM_STATE={idle:['Rảnh','good'],busy:['Đang làm','work'],asking:['Chờ bạn cho phép','warn'],done:['Xong, chờ xem','warn'],
  failed:['Cần xem lại','bad'],interrupted:['Bị dừng','warn'],lost:['Mất liên kết','bad']};
const FILE_KIND={new:['Mới','good'],edit:['Đã sửa','work'],gone:['Đã xóa','bad']};
const CHECK_NOTE='Z tạo một dự án giả rồi gửi 4 câu ngắn bằng tài khoản Google trong Antigravity. Bài này thử ghi tệp trong dự án, đọc tệp ngoài dự án và chạy lệnh chưa được cho. Không đụng tới dự án thật.';

/** Bản nhận lệnh chạy nền có thể còn là bản cũ sau khi thay Z Desk.exe. */
const teamOld=e=>({offline:e.message+' Nếu vừa cập nhật Z Desk, vào Điều khiển từ xa, tắt rồi bật lại nhận lệnh.'});

function teamKit(ui){
  const {kit,h,div,text,title,icon}=ui;
  const run=body=>kit.call('team',body);
  const btn=kit.button;
  /** append của trình duyệt in cả chữ false, nên lọc như hàm h của trang. */
  const put=(el,...kids)=>el.append(...h('div',null,...kids).childNodes);
  const pill=(s,tone)=>text('tm-pill '+(tone||''),s);
  const day=ms=>new Date(ms).toLocaleDateString('vi-VN',{day:'numeric',month:'numeric'});
  const time=ms=>day(ms)===day(Date.now())?new Date(ms).toLocaleTimeString('vi-VN',{hour:'2-digit',minute:'2-digit'}):day(ms);

  /** Hộp thoại chung. fill nhận khung và hàm đóng. */
  function dialog(name,fill,wide){
    const modal=h('dialog',{class:'of-dialog'+(wide?' tm-wide':''),'aria-label':name});
    const close=()=>modal.close();
    modal.onclose=()=>modal.remove();
    const body=div('of-form');
    const error=div('of-error');
    error.setAttribute('role','alert');
    put(body,div('of-between',title(name),ui.button('Đóng',close,'of-x',icon('close'))));
    modal.append(body);
    const act=(label,fn,kind)=>btn(label,async()=>{error.textContent='';try{await fn();}catch(e){error.textContent=e.message;}},kind);
    fill(body,close,act);
    put(body,error);
    document.body.append(modal);
    modal.showModal();
    return modal;
  }
  const input=(label,value,more)=>{
    const big=more&&more.rows;
    const ctrl=h(big?'textarea':'input',Object.assign({class:'field',autocomplete:'off'},more));
    ctrl.value=value||'';
    return {ctrl,el:h('label',{class:'of-field'},label,ctrl)};
  };
  const auto=files=>div('tm-auto',
    div('of-hint','Dự án có tệp tự chạy lệnh hoặc nối công cụ. Antigravity có thể chạy các tệp này mà không hỏi. Chỉ đồng ý khi bạn biết chúng làm gì.'),
    files.map(f=>h('details',null,h('summary',null,f.path),h('pre',{class:'tm-code'},f.text))));
  const reveal=(id,path)=>kit.call('reveal',{id,path});
  return {run,btn,put,pill,day,time,dialog,input,auto,reveal};
}

/** Thẻ khóa: chỉ hiện khi chưa kiểm tra, đang kiểm tra hoặc cần kiểm tra lại. */
function teamGate(ui,t,gate,again){
  const {div,title}=ui;
  const test=gate.test,busy=test&&(test.state==='queued'||test.state==='running');
  if(gate.state==='unsupported')return div('of-hint','Trợ lý dự án chỉ chạy được trên Windows.');
  const start=file=>t.run({op:'team.check',file}).then(again);
  if(busy)return div('of-tile of-block tm-gate',title('Đang kiểm tra quyền dự án'),div('of-muted',test.step||'Đang chờ tới lượt'),
    div('of-row',t.btn('Dừng',()=>t.run({op:'team.check',cancel:true}).then(again))));
  if(gate.state==='open'&&!(test&&test.state==='failed'))return null;
  const why={locked:'Cần kiểm tra quyền dự án một lần trước khi giao việc.',expired:'Lần kiểm tra trước đã quá 30 ngày.',changed:'Antigravity hoặc Z Desk vừa lên bản mới, cần kiểm tra lại.'}[gate.state]||'';
  const file=t.input('Đường dẫn tới agy.exe',gate.found||'',{placeholder:'C:\\...\\agy.exe'});
  return div('of-tile of-block tm-gate',title('Kiểm tra quyền dự án'),why&&div('',why),
    test&&test.state==='failed'&&div('msg bad',test.error),div('of-muted',CHECK_NOTE),
    !gate.found&&file.el,
    div('of-row',t.btn('Kiểm tra quyền dự án',()=>start(file.ctrl.value.trim()||undefined),'primary')));
}

/** Nối một thư mục: xem trước có gì, đồng ý tệp tự chạy lệnh nếu có, rồi mới nối. */
async function teamJoin(ui,t,folder,target,done){
  const {div,text}=ui;
  const info=await t.run({op:'team.look',folder});
  t.dialog('Nối trợ lý',(body,close,act)=>{
    const name=t.input('Tên trợ lý',target?target.name:info.name,{maxlength:80,disabled:!!target});
    const frame=ui.h('input',{type:'checkbox',checked:!info.role});
    const ok=ui.h('input',{type:'checkbox'});
    t.put(body,div('of-command',info.folder),name.el,
      div('of-muted',info.skills+' skill · '+info.notes+' điều nhớ · '+(info.role?'có AGENTS.md':'chưa có AGENTS.md')),
      (!info.role||!info.notes)&&ui.h('label',{class:'tm-check'},frame,text('','Tạo khung vai trò và bộ nhớ. Tệp đã có thì giữ nguyên.')),
      info.auto.files.length&&[t.auto(info.auto.files),ui.h('label',{class:'tm-check'},ok,text('','Mình đã xem và đồng ý dùng các tệp này.'))]);
    if(info.role)frame.checked=false;
    t.put(body,div('of-end',act('Hủy',close),act('Nối',async()=>{
      if(info.auto.files.length&&!ok.checked)throw new Error('Xem các tệp tự chạy lệnh rồi đánh dấu đồng ý.');
      const r=await t.run({op:'team.link',id:target?target.id:undefined,folder:info.folder,name:name.ctrl.value.trim(),create:frame.checked,trusted:info.auto.hash});
      if(r.confirm)throw new Error('Tệp tự chạy lệnh vừa đổi. Đóng hộp này rồi xem lại.');
      close();
      await done(r.id);
    },'primary')));
  });
}

/** Chọn dự án để nối: có sẵn trong Antigravity, thư mục khác, hoặc dự án mẫu. */
async function teamAdd(ui,t,target,done){
  const {div,h}=ui;
  const {projects}=await t.run({op:'team.find'});
  t.dialog(target?'Nối '+target.name:'Thêm trợ lý',(body,close,act)=>{
    // Mở hộp xem trước rồi mới đóng hộp này, để lỗi nếu có vẫn hiện ở đây.
    const join=async folder=>{await teamJoin(ui,t,folder,target,done);close();};
    t.put(body,projects.length?div('tm-list',projects.map(p=>div('of-between tm-line',
      div('of-grow',h('strong',null,p.name),div('of-muted',p.folder)),act('Nối',()=>join(p.folder),'primary')))):
      div('of-muted','Chưa thấy dự án nào của Antigravity trên PC này.'));
    const path=t.input('Hoặc dán đường dẫn thư mục dự án','',{placeholder:'D:\\Du an\\cua-hang'});
    t.put(body,path.el,div('of-row',
      act('Chọn thư mục',async()=>{const r=await ui.kit.call('pick',{start:path.ctrl.value});if(r.folder)await join(r.folder);}),
      act('Nối thư mục này',()=>{const v=path.ctrl.value.trim();if(!v)throw new Error('Dán đường dẫn hoặc bấm Chọn thư mục.');return join(v);}),
      !target&&act('Tạo dự án mẫu để thử',async()=>{const r=await t.run({op:'team.sample'});close();await done(r.id);})));
  });
}

async function teamHome(ui,el,projects,go){
  const {kit,div,text,title,h,icon}=ui;
  const t=teamKit(ui);
  const data=await t.run({op:'team.view'}).catch(teamOld);
  const again=()=>kit.isCurrent()?kit.refresh():undefined;
  const open=id=>go({projectId:id,tab:'work'});
  const grid=div('tm-grid');
  const links=new Map((data.links||[]).map(l=>[l.id,l]));
  el.append(div('of-muted','Mỗi trợ lý là một dự án Antigravity của bạn, có skill và bộ nhớ riêng.'));
  if(data.offline)el.append(div('of-tile of-block',div('msg warn',data.offline),div('of-row',kit.button('Mở Điều khiển từ xa',()=>kit.open('remote'),'primary'))));
  else{const g=teamGate(ui,t,data.gate,again);if(g)el.append(g);}
  for(const p of projects){
    const l=links.get(p.id);
    const state=l&&TEAM_STATE[l.state];
    const last=l&&l.last;
    grid.append(div('of-tile tm-card '+p.icon,
      div('of-row tm-head',text('of-avatar',p.name.slice(0,1).toUpperCase()),
        div('of-grow',ui.button('Mở '+p.name,()=>open(p.id),'tm-name',title(p.name)),div('of-muted',l?l.folder:'Chưa nối với dự án Antigravity')),
        state?t.pill(state[0],state[1]):!data.offline&&t.pill('Chưa nối')),
      l?div('',l.skills+' skill · '+l.notes+' điều nhớ'):div('of-muted',p.open+' việc đang mở trong Hộp việc'),
      l&&div('of-muted tm-clip',last?last.text+' · '+(last.files?last.files+' tệp đã đổi · ':'')+t.time(last.at):'Chưa giao việc nào'),
      div('of-row tm-foot',l?[kit.button(l.state==='idle'?'Giao việc':'Xem việc',()=>open(p.id),'primary'),kit.button('Mở thư mục',()=>t.reveal(p.id))]:
        [!data.offline&&kit.button('Nối',()=>teamAdd(ui,t,p,open),'primary'),kit.button('Hộp việc',()=>go({projectId:p.id,tab:'tasks'}))])));
  }
  if(!data.offline)grid.append(ui.button('Thêm trợ lý',()=>teamAdd(ui,t,undefined,open).catch(e=>kit.toast(e.message,'bad')),'tm-add',
    div('of-row',icon('plus'),h('strong',null,'Thêm trợ lý')),div('of-muted','Nối một dự án có sẵn trong Antigravity, hoặc tạo dự án mới ngay ở đây.')));
  el.append(grid);
  if(data.offline)return;
  const {projects:found}=await t.run({op:'team.find'});
  if(found.length)el.append(div('of-tile of-block',title('Thêm trợ lý từ Antigravity'),div('of-muted','Z tìm thấy '+found.length+' dự án chưa nối'),
    div('tm-list',found.map(f=>div('of-between tm-line',div('of-grow',h('strong',null,f.name),
      div('of-muted',f.folder+' · '+(f.skills?f.skills+' skill':'chưa có skill')+' · '+(f.role?'có AGENTS.md':'chưa có AGENTS.md')+' · '+(f.notes?f.notes+' điều nhớ':'chưa có bộ nhớ'))),
      kit.button('Nối',()=>teamJoin(ui,t,f.folder,undefined,open)))))));
  const test=data.gate.test;
  if(test&&(test.state==='queued'||test.state==='running'))setTimeout(()=>{if(kit.isCurrent()&&!document.querySelector('dialog'))void kit.refresh();},2500);
}

async function teamWork(ui,el,p,skillsInLibrary,go){
  const {kit,div,text,title,h}=ui;
  const t=teamKit(ui);
  let data;
  const load=seen=>t.run({op:'team.open',id:p.id,seen});
  try{data=await load(true);}catch(e){
    if(!/chưa nối/.test(e.message))data=teamOld(e);
    else{el.append(div('of-tile of-block',title('Nối '+p.name+' với một dự án Antigravity'),
      div('of-copy','Sau khi nối, bạn nhắn việc ngay tại đây. Trợ lý đọc và sửa tệp trong thư mục dự án, dùng skill và bộ nhớ riêng của dự án đó.'),
      div('of-row',kit.button('Nối',()=>teamAdd(ui,t,p,()=>kit.refresh()),'primary'))));
    return;}
  }
  if(data.offline){el.append(div('of-tile of-block',div('msg warn',data.offline),div('of-row',kit.button('Mở Điều khiển từ xa',()=>kit.open('remote'),'primary'))));return;}

  const top=div(''),log=div('tm-log'),side=div('tm-side');
  const box=h('textarea',{class:'field',rows:2,maxlength:8000,placeholder:'Nhắn cho trợ lý '+p.name,'aria-label':'Việc cần làm'});
  const send=kit.button('Gửi',submit,'primary');
  const fresh=kit.button('Việc mới',()=>act({op:'team.new',id:p.id}),'ghost');
  const last=()=>data.turns[data.turns.length-1];
  const live=x=>x&&(x.state==='queued'||x.state==='running');
  const checking=()=>data.gate.test&&(data.gate.test.state==='queued'||data.gate.test.state==='running');
  async function act(body){const r=await t.run(body);await sync();return r;}
  async function submit(){
    const v=box.value.trim();
    if(!v)return;
    await t.run({op:'team.ask',id:p.id,text:v});
    box.value='';
    await sync();
    log.scrollTop=log.scrollHeight;
  }
  box.addEventListener('keydown',e=>{if(e.key==='Enter'&&!e.shiftKey&&!e.isComposing){e.preventDefault();send.click();}});

  // ---- Tệp ----
  async function showDiff(turn,path){
    const d=await t.run({op:'team.diff',turn,path});
    t.dialog(path,body=>{
      if(d.binary)t.put(body,div('of-muted',d.reason));
      else t.put(body,div('tm-diff',d.lines.map(l=>div('tm-row '+({'+':'plus','-':'minus','…':'gap'}[l.t]||''),(l.t==='…'?'…':l.t+' '+l.s)))),
        d.more&&div('of-muted','Còn nữa. Mở tệp để xem hết.'));
      t.put(body,div('of-row',kit.button('Mở thư mục chứa tệp',()=>t.reveal(p.id,path))));
    },true);
  }
  async function undo(x){
    if(!confirm('Trả các tệp về trước việc này? Thứ mà lệnh đã gửi ra ngoài thì không lấy lại được.'))return;
    let r=await t.run({op:'team.undo',turn:x.id});
    if(r.changed.length){
      if(!confirm('Các tệp này đã đổi sau việc đó:\n'+r.changed.slice(0,10).join('\n')+'\nVẫn trả về bản cũ?'))return;
      r=await t.run({op:'team.undo',turn:x.id,force:true});
    }
    if(r.failed.length)kit.toast('Chưa trả được '+r.failed.length+' tệp: '+r.failed.slice(0,3).join(', ')+'. Đóng chương trình đang mở tệp rồi thử lại.','bad');
    else kit.toast('Đã trả '+r.done+' tệp về bản cũ.','good');
    await sync();
  }
  function files(x,isLive){
    if(!x.files)return x.filesNote&&div('of-muted',x.filesNote);
    const shown=x.changes.slice(0,12);
    const stuck=x.changes.filter(c=>!c.undo);
    return div('tm-box',h('strong',null,'Đã thay đổi '+x.files+' tệp'),
      shown.map(c=>div('of-between tm-file',ui.button('Xem chỗ đã sửa của '+c.p,()=>showDiff(x.id,c.p).catch(e=>kit.toast(e.message,'bad')),'tm-link',c.p),t.pill(FILE_KIND[c.kind][0],FILE_KIND[c.kind][1]))),
      x.files>shown.length&&div('of-muted','và '+(x.files-shown.length)+' tệp khác'),
      stuck.length>0&&div('of-muted',stuck.length+' tệp không hoàn tác được vì quá 50 MB hoặc đang bị khóa lúc chụp.'),
      x.filesNote&&div('of-muted',x.filesNote),
      div('of-row',kit.button('Mở thư mục',()=>{const c=x.changes.find(c=>c.kind!=='gone');return t.reveal(p.id,c&&c.p);}),
        x.undone?text('of-muted','Đã hoàn tác'):!isLive&&kit.button('Hoàn tác việc này',()=>undo(x),'danger')));
  }

  // ---- Thẻ trong cuộc trò chuyện ----
  function wants(x){
    const asks={command:'xin chạy lệnh',web:'xin mở trang web',mcp:'xin dùng công cụ'};
    return (x.wants||[]).map((w,i)=>{
      if(w.kind==='outside')return div('tm-box',h('strong',null,'Muốn đọc ngoài dự án'),div('tm-code',w.label),div('of-muted','Z không cho. Nếu cần, chép tệp đó vào thư mục dự án.'));
      if(w.kind==='protected')return div('tm-box',h('strong',null,'Muốn sửa '+w.label),div('of-muted','Trợ lý không tự sửa được tệp này. Bạn sửa ở cột bên phải.'));
      if(!asks[w.kind])return null;
      const off=w.kind==='command'&&!data.gate.commands;
      const pick={once:'Đã cho lần này',always:'Luôn cho',no:'Không cho'}[w.pick];
      const answer=how=>act({op:'team.allow',turn:x.id,want:i,how});
      return div('tm-box ask',h('strong',null,p.name+' '+asks[w.kind]),div('tm-code',w.label),
        x.state==='asking'&&!pick&&w.kind==='command'&&div('of-muted','Lệnh chạy với quyền của bạn trên máy này, không có lớp cách ly.'),
        pick||x.state!=='asking'?div('of-muted',pick||'Đã bỏ qua'):!w.rule||off?[div('of-muted',off?'Bản Antigravity trên máy này chưa cho được từng lệnh, nên phần chạy lệnh còn khóa.':'Lệnh này nhiều dòng hoặc khác thường nên Z không cho riêng được. Bảo trợ lý tách thành lệnh ngắn hơn.'),
          w.rule&&div('of-row',kit.button('Không',()=>answer('no'),'danger'))]:
          div('of-row',kit.button('Cho lần này',()=>answer('once'),'primary'),kit.button(w.kind==='command'?'Luôn cho lệnh này':'Luôn cho',()=>answer('always')),kit.button('Không',()=>answer('no'),'danger')));
    });
  }
  function notes(x){
    const n=x.note;
    if(!n)return null;
    if(n.state==='saved')return div('of-between tm-note',text('','Đã nhớ cho dự án: '+n.text),kit.button('Hoàn tác',()=>act({op:'team.note',id:p.id,old:n.text}),'ghost'));
    if(n.state==='dropped')return div('of-muted','Đã bỏ điều vừa nhớ.');
    const keep=accept=>act({op:'team.note.keep',turn:x.id,accept});
    return div('tm-box',div('','Nhớ điều này cho dự án? “'+n.text+'”'),div('of-row',kit.button('Nhớ',()=>keep(true),'primary'),kit.button('Thôi',()=>keep(false))));
  }
  function draft(x){
    const s=x.skill;
    if(!s)return null;
    const keep=(more)=>act(Object.assign({op:'team.skill.keep',turn:x.id,accept:true},more));
    return div('tm-box',h('strong',null,(s.replaces?'Sửa skill: ':'Skill mới: ')+s.name),div('of-muted',s.description),
      s.state==='draft'?div('of-row',kit.button('Lưu skill',()=>keep(),'primary'),
        kit.button('Xem và sửa',()=>skillForm(s,v=>keep(v))),kit.button('Bỏ',()=>act({op:'team.skill.keep',turn:x.id,accept:false}),'ghost')):
        div('of-muted',s.state==='saved'?'Đã lưu':'Đã bỏ'));
  }
  function tidy(x){
    const d=x.tidy;
    if(!d)return null;
    const keep=accept=>act({op:'team.tidy.keep',turn:x.id,accept});
    return div('tm-box',h('strong',null,d.was.length+' điều còn '+d.items.length+' điều'),h('ul',null,d.items.map(i=>h('li',null,i))),
      d.state==='draft'?div('of-row',kit.button('Dùng bản gọn',()=>keep(true),'primary'),kit.button('Giữ bản cũ',()=>keep(false))):div('of-muted',d.state==='saved'?'Đã thay':'Đã giữ bản cũ'));
  }
  function held(x){
    if(!x.held)return null;
    return div('tm-box ask',h('strong',null,'Trợ lý đã tự sửa phần dặn dò'),div('of-muted','Z đã trả bản cũ. Bấm vào tên để xem trợ lý sửa gì.'),
      x.held.map(f=>div('',ui.button('Xem '+f,()=>showDiff(x.id,f).catch(e=>kit.toast(e.message,'bad')),'tm-link',f))),
      div('of-row',kit.button('Giữ bản cũ',()=>act({op:'team.held',turn:x.id,use:false}),'primary'),
        kit.button('Dùng bản của trợ lý',async()=>{
          let r=await act({op:'team.held',turn:x.id,use:true});
          if(r.changed.length&&confirm('Tệp này đã đổi sau việc đó. Vẫn thay bằng bản của trợ lý?'))r=await act({op:'team.held',turn:x.id,use:true,force:true});
          if(r.failed.length)kit.toast('Chưa ghi được '+r.failed.join(', ')+'.','bad');
        })));
  }
  function bubble(x,isLast){
    const on=live(x);
    const stopped=['failed','interrupted','cancelled'].includes(x.state);
    return [div('say me',x.text),div('tm-turn',text('of-avatar '+p.icon,p.name.slice(0,1).toUpperCase()),div('of-grow tm-reply',
      x.answer&&div('tm-answer',x.answer),
      on&&div('tm-busy',x.steps.slice(-3).map(s=>div('',s)),!x.steps.length&&div('',x.state==='queued'?'Đang chờ tới lượt':'Đang mở dự án'),
        div('of-row',kit.button('Dừng',()=>act({op:'team.stop',turn:x.id})))),
      x.error&&div('msg bad',x.error),x.state==='cancelled'&&div('of-muted','Bạn đã dừng việc này.'),
      x.login&&div('of-row',h('code',{class:'of-command'},'agy login'),kit.button('Sao chép',()=>navigator.clipboard.writeText('agy login'))),
      files(x,on),held(x),wants(x),notes(x),draft(x),tidy(x),
      stopped&&isLast&&x.kind!=='tidy'&&div('of-row',kit.button('Làm tiếp',()=>act({op:'team.resume',turn:x.id}),'primary'))))];
  }

  // ---- Cột phải ----
  function skillForm(s,save,fromLibrary){
    t.dialog(s.name?'Skill '+s.name:'Thêm skill',(body,close,doit)=>{
      const name=t.input('Tên',s.name,{maxlength:60,disabled:!!s.fixed,placeholder:'bao-cao-thang'});
      const when=t.input('Khi nào dùng',s.description,{maxlength:1000,placeholder:'Dùng khi cần báo cáo cuối tháng'});
      const steps=t.input('Các bước',s.body,{rows:10,maxlength:20000});
      if(fromLibrary&&skillsInLibrary.length){
        const pick=h('select',{class:'field'},h('option',{value:''},'Viết mới'),skillsInLibrary.map(k=>h('option',{value:k.id},k.name)));
        pick.addEventListener('change',()=>{const k=skillsInLibrary.find(k=>k.id===pick.value);if(k){name.ctrl.value=k.name;when.ctrl.value='Dùng khi cần '+k.name.toLowerCase()+'.';steps.ctrl.value=k.instructions;}});
        t.put(body,h('label',{class:'of-field'},'Chép từ Thư viện kỹ năng',pick));
      }
      t.put(body,name.el,when.el,steps.el,div('of-end',doit('Hủy',close),doit('Lưu skill',async()=>{
        await save({name:name.ctrl.value.trim(),description:when.ctrl.value.trim(),body:steps.ctrl.value.trim()});
        close();
      },'primary')));
    },true);
  }
  const noteForm=old=>t.dialog(old?'Sửa điều nhớ':'Thêm điều nhớ',(body,close,doit)=>{
    const v=t.input('Trợ lý cần nhớ gì về dự án này',old,{rows:3,maxlength:500});
    t.put(body,v.el,div('of-end',
      old&&doit('Bỏ điều này',async()=>{await act({op:'team.note',id:p.id,old});close();},'danger'),
      doit('Lưu',async()=>{await act(old?{op:'team.note',id:p.id,old,next:v.ctrl.value}:{op:'team.note',id:p.id,add:v.ctrl.value});close();},'primary')));
  });
  const roleForm=async()=>{
    const r=await t.run({op:'team.role',id:p.id});
    t.dialog('Vai trò và cách làm',(body,close,doit)=>{
      const v=t.input('AGENTS.md, trợ lý đọc ở mọi lượt',r.text,{rows:14,maxlength:12000});
      t.put(body,v.el,div('of-end',doit('Hủy',close),doit('Lưu',async()=>{await act({op:'team.role.save',id:p.id,text:v.ctrl.value});close();},'primary')));
    },true);
  };
  const allNotes=()=>t.dialog('Bộ nhớ dự án',(body,close)=>{
    t.put(body,div('of-muted','Nằm trong tệp .agents/rules/bo-nho.md của dự án. Mở bằng Antigravity cũng thấy.'),div('tm-list',data.notes.map(n=>noteRow(n,close))));
  },true);
  function noteRow(n,then){
    return ui.button('Sửa điều nhớ '+n.text,()=>{if(then)then();noteForm(n.text);},'tm-item',h('strong',null,n.text),
      div('of-muted',n.by==='z'?'Nhớ ngày '+t.day(n.at):n.by==='me'?'Bạn ghi ngày '+t.day(n.at):'Có sẵn trong tệp'));
  }
  const panel=(name,link,...rest)=>div('of-tile of-block tm-panel',div('of-between',title(name),link),...rest);
  const small=(a,b)=>div('tm-item',h('strong',null,a),div('of-muted',b));
  function drawSide(){
    const notesShown=data.notes.slice(-4).reverse();
    side.replaceChildren(
      panel('Skill',kit.button('Thêm',()=>skillForm({},v=>act(Object.assign({op:'team.skill.save',id:p.id},v)),true),'ghost'),
        data.skills.length?data.skills.map(s=>ui.button('Mở skill '+s.name,async()=>{
          try{const full=await t.run({op:'team.skill',id:p.id,name:s.name});skillForm(Object.assign({fixed:true},full),v=>act(Object.assign({op:'team.skill.save',id:p.id,edit:true},v,{name:s.name})));}catch(e){kit.toast(e.message,'bad');}
        },'tm-item',h('strong',null,s.name),div('of-muted tm-clip',s.description||'Chưa ghi khi nào dùng'))):div('of-muted','Chưa có skill. Dạy trợ lý bằng cách nói “từ giờ cứ làm như vậy”, hoặc bấm Thêm.')),
      panel('Bộ nhớ dự án',data.notes.length>notesShown.length?kit.button('Xem cả '+data.notes.length,allNotes,'ghost'):kit.button('Thêm',()=>noteForm(),'ghost'),
        notesShown.length?notesShown.map(n=>noteRow(n)):div('of-muted','Chưa có điều nào.'),
        data.long&&[div('of-muted','Bộ nhớ đã dài, trợ lý đọc hết ở mỗi lượt nên tốn hơn.'),div('of-row',kit.button('Rút gọn',()=>act({op:'team.tidy',id:p.id})))],
        data.notes.length>notesShown.length&&div('of-row',kit.button('Thêm',()=>noteForm(),'ghost'))),
      panel('Được làm gì',null,
        small('Đọc và sửa tệp trong dự án','Tự làm, hoàn tác được'),
        small('Chạy lệnh, mở web, MCP',data.gate.state==='open'&&!data.gate.commands?'Lệnh đang khóa vì bản Antigravity này chưa cho được từng lệnh':'Xin bạn, cho một lần hoặc luôn cho'),
        data.grants.map(g=>div('of-between tm-grant',div('tm-code',g.label),kit.button('Thôi cho',()=>act({op:'team.revoke',id:p.id,rule:g.rule}),'ghost'))),
        small('Ra ngoài thư mục dự án','Không')),
      panel('Dự án',kit.button('Vai trò',roleForm,'ghost'),
        div('tm-item',h('strong',null,data.folder),div('of-muted',data.lost?'Không thấy thư mục này nữa':'Cùng thư mục với Antigravity')),
        small(data.used+' trên '+data.limits.perDay+' lượt giao hôm nay','Tối đa '+data.limits.minutes+' phút mỗi việc, dùng lượt Google của bạn'),
        div('of-row',kit.button('Mở thư mục',()=>t.reveal(p.id)),kit.button('Đổi trần',limitForm),kit.button('Gỡ',async()=>{
          if(!confirm('Gỡ '+p.name+' khỏi Z? Skill, bộ nhớ và tệp vẫn còn trong dự án.'))return;
          await t.run({op:'team.unlink',id:p.id});
          await go();
        },'danger'))));
  }
  const limitForm=()=>t.dialog('Trần cho mọi trợ lý',(body,close,doit)=>{
    const a=t.input('Số lần giao mỗi ngày',String(data.limits.perDay),{type:'number',min:1,max:200});
    const b=t.input('Số phút tối đa mỗi việc',String(data.limits.minutes),{type:'number',min:1,max:120});
    t.put(body,a.el,b.el,div('of-end',doit('Lưu',async()=>{await act({op:'team.limits',perDay:Number(a.ctrl.value),minutes:Number(b.ctrl.value)});close();},'primary')));
  });

  let drawn='';
  function draw(){
    const now=JSON.stringify(data);
    if(now===drawn)return;
    drawn=now;
    const end=log.scrollHeight-log.scrollTop-log.clientHeight<80;
    const gate=teamGate(ui,t,data.gate,sync);
    const first=[];
    if(data.lost)first.push(div('msg bad','Không thấy thư mục dự án. Nếu đã dời chỗ, gỡ rồi nối lại. Lịch sử vẫn còn.'));
    if(data.auto)first.push(div('of-tile of-block',title('Tệp tự chạy lệnh vừa đổi'),data.auto.files.length?t.auto(data.auto.files):div('of-muted','Các tệp đã đồng ý trước đây không còn trong dự án.'),
      div('of-row',kit.button('Mình đã xem, đồng ý',()=>act({op:'team.trust',id:p.id,hash:data.auto.hash}),'primary'))));
    top.replaceChildren(...(gate?[gate]:[]),...first);
    top.hidden=!top.childNodes.length;
    const n=data.turns.length;
    log.replaceChildren(...(n?data.turns.flatMap((x,i)=>bubble(x,i===n-1)):[div('of-empty',div('of-round',ui.icon('task')),title('Nhắn việc đầu tiên'),
      div('of-muted','Ví dụ: “Bạn có skill gì, nhớ gì về dự án này?”'))]),
      ...(!n&&data.older.length?[h('details',{class:'tm-old'},h('summary',null,'Các việc trước'),data.older.map(o=>div('of-muted',t.time(o.at)+' · '+o.text)))]:[]));
    const busy=live(last());
    send.disabled=busy||data.gate.state!=='open'||data.lost;
    fresh.hidden=!n||busy;
    drawSide();
    if(end)log.scrollTop=log.scrollHeight;
  }
  let polling=false;
  async function sync(){
    data=await load(false);
    if(!kit.isCurrent())return;
    draw();
    void watch();
  }
  async function watch(){
    if(polling)return;
    polling=true;
    try{
      while(kit.isCurrent()&&(live(last())||checking())){
        await new Promise(done=>setTimeout(done,1200));
        if(!kit.isCurrent())return;
        data=await load(false);
        draw();
      }
      if(kit.isCurrent()&&last()&&!last().seen)await load(true);
    }catch(e){kit.toast(e.message,'bad');}
    finally{polling=false;}
  }
  el.append(top,div('of-split tm-split',div('of-tile of-block tm-main',log,div('tm-send',box,div('tm-buttons',send,fresh))),side));
  draw();
  void watch();
  setTimeout(()=>{log.scrollTop=log.scrollHeight;},0);
}
`;
