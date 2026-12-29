import { workScript } from './office.ai.ui.js';
import { art } from '../office/art.js';

export const officeScript = String.raw`
const art = ${JSON.stringify(art)};
const paths = {
  home:'M3 10 12 3l9 7v10h-6v-7H9v7H3Z',
  skill:'m12 3 10 5-10 5L2 8Zm-10 9 10 5 10-5M2 16l10 5 10-5',
  plus:'M5 12h14M12 5v14', arrow:'M5 12h14m-6-6 6 6-6 6',
  people:'M15 21v-2a6 6 0 0 0-12 0v2M9 4a4 4 0 1 0 .01 8A4 4 0 0 0 9 4M16 4a4 4 0 0 1 0 8m1 3q5 0 5 6',
  book:'M5 20a2 2 0 0 1 2-2h12V3H7a2 2 0 0 0-2 2v15q0 2 2 2h12M9 8h6m-6 4h4',
  task:'M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Zm2 9 3 3 7-7',
  spark:'m10 3 2.5 6.5L19 12l-6.5 2.5L10 21l-2.5-6.5L1 12l6.5-2.5Z M19 2v5m-2.5-2.5h5',
  plane:'M3 11 21 3l-4 18-7-6-4 2 1-4 9-6-6 8',
  link:'m10 14 4-4M9 7l2-2a5 5 0 1 1 8 8l-2 2m-2 2-2 2a5 5 0 1 1-8-8l2-2',
  lock:'M5 10h14v11H5ZM8 10V7a4 4 0 0 1 8 0v3m-4 5v2',
  edit:'m4 16 12-12 4 4L8 20l-5 1zM14 6l4 4',
  close:'M6 6l12 12M18 6 6 18',
  app:'M2 4h20v13H2Zm6 17h8m-4-4v4', mcp:'M3 4h18v6H3Zm0 10h18v6H3Zm4-7h1m-1 10h1',
  remote:'M3 3h18v14h-6M2 21l9-9m-8 0h8v8',startup:'M12 2v9M7 5a9 9 0 1 0 10 0',
};
function icon(name){
  const ns='http://www.w3.org/2000/svg';
  const el=document.createElementNS(ns,'svg');
  el.setAttribute('viewBox','0 0 24 24');
  el.setAttribute('class','of-icon');
  el.setAttribute('aria-hidden','true');
  const line=document.createElementNS(ns,'path');
  line.setAttribute('d',paths[name] || paths.task);
  el.append(line);
  return el;
}
const states={todo:'Cần làm',doing:'Đang làm',review:'Chờ duyệt',done:'Đã xong'};
const sections={tasks:['Hộp việc','task'],members:['Nhân viên','people'],notes:['Bộ nhớ','book'],links:['Kết nối','link']};

ZDesk.panel('office',async function(el,kit,route={}){
  const {h,call}=kit;
  const tab=route.tab || 'tasks';
  const library=tab==='skills';
  const view=await call('view',{projectId:route.projectId});
  if(!kit.isCurrent())return;
  const {projects,skills,project:p}=view;
  const go=(state)=>kit.open('office',state);
  const div=(cls,...children)=>h('div',{class:cls},...children);
  const text=(cls,content)=>h('span',{class:cls},content);
  const title=(s)=>h('h3',null,s);
  const image=(name)=>h('img',{src:art[name],alt:'',class:'of-art'});
  const button=(name,fn,cls='',...children)=>h('button',{type:'button',class:cls,onclick:fn,'aria-label':name},...children);
  const action=(s,i,fn,primary=false)=>button(s,fn,'btn of-action'+(primary?' primary':''),icon(i),s);
  const chip=s=>text('of-chip',s);
  const avatar=m=>text('of-avatar tone-'+(m.id.charCodeAt(0)%4),m.name.slice(0,1).toUpperCase());
  const projectIcon=type=>div('of-symbol '+type,image(type));
  const totals=field=>projects.reduce((n,v)=>n+v[field],0);
  const employee=id=>p.members.find(m=>m.id===id);
  const roleNames=m=>m.skills.map(id=>skills.find(s=>s.id===id)?.name).filter(Boolean);
  el.classList.add('office');
  document.getElementById('page-title').textContent=library?'Thư viện kỹ năng':p?'Văn phòng AI  /  '+p.name:'Văn phòng AI';

  function edit(kind,old={}){
    const isEdit=!!old.id;
    const names={project:'dự án',skill:'kỹ năng chung',task:'việc',note:'ghi chú',member:'nhân viên'};
    const modal=h('dialog',{class:'of-dialog','aria-labelledby':'of-form-title'});
    const form=h('form',{class:'of-form'});
    const close=()=>modal.close();
    modal.onclose=()=>modal.remove();
    const error=div('of-error');
    error.setAttribute('role','alert');
    const save=h('button',{type:'submit',class:'btn primary'},isEdit?'Lưu thay đổi':kind==='project'?'Tạo dự án':'Lưu');
    const heading=(isEdit?'Chỉnh sửa ':kind==='project'?'Tạo ':'Thêm ')+names[kind];
    const scope=kind==='skill'?'Dùng chung cho mọi dự án':kind==='project'?'Văn phòng AI':p.name;
    form.append(div('of-between',div('',text('of-muted',scope),h('h3',{id:'of-form-title'},heading)),
      button('Đóng',close,'of-x',icon('close'))));
    function field(key,label,max,required=true,placeholder=''){
      const ctrl=h(max>100?'textarea':'input',{class:'field',name:key,required,maxlength:max,
        placeholder,rows:max>100?4:null,autocomplete:'off'});
      ctrl.value=old[key]||'';
      form.append(h('label',{class:'of-field'},label,ctrl));
    }
    function pick(key,label,options){
      const select=h('select',{class:'field',name:key},options.map(([v,s])=>h('option',{value:v,selected:old[key]===v},s)));
      form.append(h('label',{class:'of-field'},label,select));
    }
    if(kind==='project'){
      field('name','Tên dự án',80);
      pick('icon','Biểu tượng',[['folder','Thư mục'],['sea','Hải sản'],['ship','Giao hàng'],['personal','Cá nhân']]);
      field('context','Ngữ cảnh riêng',4000,false,'Mục tiêu, đối tượng và quy tắc của dự án');
    }else if(kind==='skill'){
      form.append(div('of-hint','Chỉ ghi phương pháp chung. Giữ thông tin khách hàng, giá và lời dặn riêng trong dự án.'));
      field('name','Tên kỹ năng',80);
      field('instructions','Phương pháp',4000);
    }else if(kind==='member'){
      field('name','Tên nhân viên',80);
      field('role','Vai trò',80);
      const boxes=div('of-options',skills.map(s=>h('label',null,
        h('input',{type:'checkbox',name:'skills',value:s.id,checked:old.skills?.includes(s.id)}),s.name)));
      form.append(h('fieldset',null,h('legend',null,'Kỹ năng dùng chung'),boxes));
      field('instructions','Lời dặn riêng',4000,false,'Chỉ áp dụng cho nhân viên này trong dự án hiện tại');
    }else if(kind==='note'){
      field('title','Tiêu đề',80);
      field('body','Nội dung ghi nhớ',4000);
    }else{
      field('title','Tên việc',80);
      field('detail','Chi tiết',4000,false);
      pick('memberId','Người phụ trách',[['','Chưa phân công'],...p.members.map(m=>[m.id,m.name+' · '+m.role])]);
      pick('status','Trạng thái',Object.entries(states));
      form.append(div('of-hint','Thay đổi chỉ lưu trên PC. Z không gửi nội dung việc này vào nhóm Telegram.'));
    }
    form.append(error,div('of-end',button('Hủy',close,'btn','Hủy'),save));
    form.onsubmit=async e=>{
      e.preventDefault();
      if(save.disabled||!kit.isCurrent())return;
      const values=new FormData(form);
      const payload={kind,id:old.id,revision:view.revision,...Object.fromEntries(values)};
      if(kind!=='project'&&kind!=='skill')payload.projectId=p.id;
      if(kind==='member')payload.skills=values.getAll('skills');
      if(kind==='task'&&!payload.memberId)payload.memberId=null;
      if(kind==='skill'&&!confirm('Lưu kỹ năng này vào thư viện dùng chung cho tất cả dự án?'))return;
      save.disabled=true;
      try{
        const receipt=await call('save',payload);
        close();
        if(kit.isCurrent())await go(kind==='project'&&!isEdit?{projectId:receipt.id}:route);
      }catch(e){error.textContent=e.message;save.disabled=false;}
    };
    modal.append(form);
    document.body.append(modal);
    modal.showModal();
  }

  ${workScript}
  const nav=document.getElementById('office-nav');
  const navItem=(s,ico,fn,active=false)=>{
    const b=button(s,fn,active?'active':'',ico,text('',s));
    if(active)b.setAttribute('aria-current','page');
    return b;
  };
  nav.replaceChildren(
    navItem('Văn phòng AI',icon('home'),()=>go(),!library&&!p),
    navItem('Thư viện kỹ năng',icon('skill'),()=>go({tab:'skills'}),library),
    div('nav-caption','Dự án'),
    ...projects.map(v=>navItem(v.name,projectIcon(v.icon),()=>go({projectId:v.id}),p?.id===v.id)),
    navItem('Tạo dự án',icon('plus'),()=>go({create:true})));
  if(route.create){delete route.create;edit('project');}
  document.querySelectorAll('.nav > button[data-id]').forEach(b=>{
    if(!b.querySelector('svg'))b.prepend(icon(b.dataset.id));
  });

  function heading(label,count,btn){
    return div('of-between',div('of-row',title(label),text('of-number',count)),btn);
  }
  const local=div('of-row of-muted',icon('lock'),'Sổ văn phòng lưu trên máy');
  if(library){
    el.append(heading('Kỹ năng dùng chung',skills.length,action('Thêm kỹ năng','plus',()=>edit('skill'),true)),
      div('of-hint','Mỗi nhân viên dùng phương pháp chung và giữ lời dặn riêng trong dự án. Chỉnh sửa ở đây sẽ áp dụng cho mọi dự án sử dụng kỹ năng đó.'),
      div('of-grid',skills.map(s=>button('Sửa '+s.name,()=>edit('skill',s),'of-tile of-record',
        div('of-between',div('of-round',icon('skill')),icon('edit')),title(s.name),div('of-copy',s.instructions)))));
    return;
  }
  if(!p){
    const stat=(n,s)=>div('of-stat',h('strong',null,n),text('',s));
    el.append(div('of-hero',div('of-info',
        div('of-eyebrow',icon('home'),'Tổng quan'),
        div('of-stats',stat(projects.length,'Dự án'),stat(totals('members'),'Nhân viên'),stat(totals('open'),'Việc đang mở'),stat(totals('review'),'Chờ duyệt'))),
        div('of-orbit',image('z'))),
      heading('Dự án của bạn',projects.length,action('Tạo dự án','plus',()=>edit('project'),true)),
      div('of-grid',projects.map(v=>button('Mở '+v.name,()=>go({projectId:v.id}),'of-tile of-project '+v.icon,
        div('of-picture',image(v.icon)),
        div('of-body',div('of-between',title(v.name),icon('arrow')),
          div('of-row of-muted',icon('people'),v.members+' nhân viên',text('of-dot','·'),v.notes+' ghi chú'),
          div('of-between of-numbers',text('',v.open+' việc đang mở'),text(v.review?'of-review':'of-muted',v.review+' chờ duyệt')))))),
      button('Mở thư viện kỹ năng',()=>go({tab:'skills'}),'of-tile of-library',
        div('of-round',icon('skill')),div('of-grow',title('Thư viện kỹ năng'),div('of-muted',skills.length+' kỹ năng dùng chung giữa các dự án')),icon('arrow')),
      local);
    return;
  }

  const summary=projects.find(v=>v.id===p.id);
  el.append(div('of-tile of-intro',projectIcon(p.icon),
    div('of-grow',title(p.name),div('of-copy',p.context||'Chưa có ngữ cảnh riêng.')),
    action('Sửa dự án','edit',()=>edit('project',p))),
    div('of-tabs',Object.entries(sections).map(([id,[label,i]])=>{
      const b=button(label,()=>go({projectId:p.id,tab:id}),'of-row',icon(i),label);
      b.setAttribute('aria-pressed',String(tab===id));return b;
    })));
  function empty(s,sub,i){
    return div('of-empty',div('of-round',icon(i)),title(s),div('of-muted',sub));
  }
  function people(){
    return p.members.map(m=>button('Sửa hồ sơ '+m.name,()=>edit('member',m),'of-person',avatar(m),
      div('of-grow',h('strong',null,m.name),div('of-muted',m.role)),icon('edit')));
  }
  if(tab==='tasks'){
    const tasks=div('of-tile of-block',heading('Công việc',p.tasks.length,action('Thêm việc','plus',()=>edit('task'),true)));
    if(!p.tasks.length)tasks.append(empty('Chưa có việc nào','Thêm việc và chọn người phụ trách trong '+p.name+'.','task'));
    else{
      const list=div('of-tasks');
      const report=await requestAI('list').catch(()=>null);
      if(!kit.isCurrent())return;
      const items=new Map((report?.items||[]).map(r=>[r.taskId,r]));
      if(report?.items.some(busy)){
        // Chỉ tải lại bảng khi lượt soạn đổi trạng thái, giữ bộ lọc hiện tại.
        const poll=async()=>{
          if(!kit.isCurrent())return;
          if(!document.querySelector('dialog[open]')){
            const current=await requestAI('list').catch(()=>null);
            if(!kit.isCurrent()||!current)return;
            if(!document.querySelector('dialog[open]')&&report.items.some(r=>busy(r)&&!current.items.some(v=>v.id===r.id&&busy(v))))
              return go({...route,filter:filter.value});
          }
          setTimeout(poll,4000);
        };
        setTimeout(poll,4000);
      }
      function draw(status){
        const rows=p.tasks.filter(t=>!status||status===t.status).reverse();
        list.replaceChildren(...rows.map(t=>{
          const latest=items.get(t.id);
          const label=latest?aiLabel[latest.state]:'AI soạn';
          return div('of-work-row',button('Mở việc '+t.title,()=>edit('task',t),'of-task',
            div('of-grow',h('strong',null,t.title),div('of-muted',employee(t.memberId)?.name||'Chưa phân công')),
            text('of-state '+t.status,states[t.status]),icon('edit')),
            (latest||(t.memberId&&t.status!=='done'))&&button(label+' · '+t.title,()=>openWork(t),
              'btn of-compose '+(latest?.state||''),icon('spark'),label));
        }));
        if(!rows.length)list.append(div('of-muted','Không có việc ở trạng thái này.'));
      }
      const filter=h('select',{class:'field','aria-label':'Lọc trạng thái',onchange:e=>draw(e.target.value)},
        h('option',{value:''},'Tất cả trạng thái'),Object.entries(states).map(([id,s])=>h('option',{value:id},s)));
      filter.value=route.filter||'';
      draw(filter.value);
      tasks.append(div('of-between of-filter',filter,text('of-muted',summary.done+' đã xong')),list);
    }
    const team=div('of-tile of-block',heading('Nhân viên',p.members.length),
      div('of-leader',image('z'),div('',h('strong',null,'Z · Điều phối'),div('of-muted','Ghép nhóm tại Kết nối để dùng /giao'))),
      people(),action('Thêm nhân viên','plus',()=>edit('member')));
    el.append(div('of-split',tasks,team));
  }else if(tab==='members'){
    el.append(heading('Đội ngũ',p.members.length,action('Thêm nhân viên','plus',()=>edit('member'),true)));
    if(!p.members.length)el.append(empty('Chưa có nhân viên','Tạo hồ sơ và chọn kỹ năng từ thư viện chung.','people'));
    else el.append(div('of-grid',p.members.map(m=>button('Sửa hồ sơ '+m.name,()=>edit('member',m),'of-tile of-record',
      div('of-between',avatar(m),icon('edit')),div('',title(m.name),div('of-muted',m.role)),
      div('of-row',roleNames(m).map(chip)),div('of-copy',m.instructions||'Chưa có lời dặn riêng.')))));
  }else if(tab==='notes'){
    el.append(heading('Ghi nhớ riêng',p.notes.length,action('Thêm ghi chú','plus',()=>edit('note'),true)),
      div('of-hint','Ghi chú chỉ lưu trong dự án này. AI chưa tự đọc hoặc ghi nhớ.'));
    if(!p.notes.length)el.append(empty('Chưa có ghi chú','Lưu thông tin, quyết định và quy tắc riêng của '+p.name+'.','book'));
    else el.append(div('of-grid',p.notes.slice().reverse().map(n=>button('Sửa '+n.title,()=>edit('note',n),'of-tile of-record',
      div('of-between',icon('book'),icon('edit')),title(n.title),div('of-copy',n.body)))));
  }else{
    const panel=div('of-tile of-block of-telegram');
    const code=s=>h('code',{class:'of-command'},s);
    const member=p.members[0];
    const sample=p.icon==='ship'?'Điều phối tài xế giao đơn':p.icon==='personal'?'Tổng hợp thu chi tuần này':'Viết bài giới thiệu món mới';
    const guide=div('of-tile of-block',title('Giao việc trong nhóm'),
      div('of-copy','Z chọn người theo vai trò và kỹ năng của dự án.'),code('/giao '+sample),
      member?[div('of-copy','Hoặc ghi rõ tên nhân viên.'),code('/giao '+member.name+': '+sample)]:div('of-copy','Thêm nhân viên để Z có thể phân công.'),
      div('of-muted','Khi chưa rõ người nhận, Z lưu việc chưa phân công để bạn chọn trên PC. Tự soạn chỉ áp dụng khi đã bật riêng cho nhóm.'),
      action('Xem Hộp việc','task',()=>go({projectId:p.id})));
    el.append(div('of-split',panel,guide),
      div('of-row of-muted',icon('lock'),text('of-grow','Chỉ nhận lệnh từ tài khoản đã ghép. Thành viên nhóm thấy tin nhắn và tên người nhận việc. Bot không gửi bản nháp hay lời dặn vào nhóm.')));
    const request=(action,params={})=>call('group',{projectId:p.id,action,...params});
    let seq=0,timer,waiting;
    const run=(label,fn,primary=false)=>kit.button(label,fn,primary?'primary':'');
    const refresh=()=>run('Kiểm tra lại',()=>draw());
    async function draw(){
      clearTimeout(timer);
      const turn=++seq;
      let info;
      try{info=await request('status');}catch(e){info={problem:e.message};}
      if(!kit.isCurrent()||turn!==seq)return;
      const link=info.link;
      // Giữ nguyên mã QR và vùng chọn khi thăm dò cùng một mã.
      if(link?.state==='waiting'&&!link.candidate&&waiting===link.id&&!info.status){
        timer=setTimeout(()=>{if(kit.isCurrent()&&turn===seq)void draw();},3500);
        return;
      }
      waiting=link?.state==='waiting'&&!link.candidate&&!info.status?link.id:null;
      const linked=link?.state==='linked';
      const state=linked?'Đã liên kết':link?.candidate?'Chờ xác nhận':link?'Đang ghép':'Chưa liên kết';
      panel.replaceChildren(div('of-between',div('of-row',div('of-round',icon('plane')),title('Nhóm Telegram')),
        text('of-state '+(linked?'done':link?'review':''),info.offline||info.problem?'Chưa kết nối':state)));
      const setup=()=>kit.open('agent',{connections:true});
      if(info.status)panel.append(div('of-hint',info.status));
      if(info.problem||info.offline){
        panel.append(div('of-copy',info.problem||info.reason||'Chưa bật nhận lệnh.'),
          div('of-muted','Bật nhận lệnh trong Điều khiển từ xa, sau đó ghép tài khoản Telegram tại Việc → Kết nối.'),
          div('of-row',run('Mở Điều khiển từ xa',()=>kit.open('remote'),true),refresh()));
        return;
      }
      if(!info.protected){
        panel.append(div('of-hint','Cần Windows để bảo vệ token bot bằng tài khoản trên máy.'));
        return;
      }
      if(!info.enabled||!info.paired||!info.canJoin){
        panel.append(div('of-copy',!info.enabled?'Bật Trợ lý trong Việc → Kết nối rồi lưu cài đặt.':!info.paired?
          'Ghép bot với tài khoản Telegram riêng trước khi chọn nhóm.':'Cho phép bot tham gia nhóm trong BotFather rồi ghép lại bot riêng.'),
          div('of-row',run('Mở cài đặt bot',setup,true),refresh()));
        return;
      }
      const change=async(action,params)=>{
        clearTimeout(timer);
        ++seq;
        try{await request(action,params);}finally{if(kit.isCurrent())await draw();}
      };
      const cancel=run(linked?'Ngắt nhóm':'Hủy ghép',()=>{
        if(!linked||confirm('Ngắt nhóm khỏi '+p.name+'? Việc đã nhận vẫn còn trên PC.'))return change('unlink',{id:link.id});
      });
      panel.append(div('of-row of-muted',icon('people'),'@'+info.name+' · '+p.name));
      if(!link){
        panel.append(div('of-copy','Tạo nhóm trong Telegram hoặc chọn nhóm có sẵn. Mỗi nhóm chỉ gắn với một dự án.'),
          div('of-hint','Giữ chế độ riêng tư của bot. Không cần cấp quyền quản trị nhóm.'),
          div('of-row',run('Ghép nhóm Telegram',()=>change('begin'),true)));
      }else if(linked||link.candidate){
        const group=link.group||link.candidate;
        panel.append(div('of-group-name',h('strong',null,group.title),div('of-muted','ID nhóm '+group.chat)));
        if(linked)panel.append(div('of-copy','Gửi /giao trong nhóm để tạo việc tại '+p.name+'. Nếu nhóm có nhiều bot, dùng /giao@'+info.name+'.'),div('of-hint','Mở Hộp việc để xem kết quả. Nếu đã mở sẵn, bấm Làm mới.'),
          info.writer&&div('of-auto',div('of-between',h('strong',null,'Tự soạn sau /giao'),
            text('of-state '+(link.auto?'done':''),link.auto?'Đang bật':'Đang tắt')),
            div('of-muted',modelName(info.writer)+' · Bản nháp chờ duyệt trên PC. Không tự đọc Bộ nhớ.'),
            link.auto?run('Tắt tự soạn',()=>change('auto',{id:link.id,autoId:link.auto.id,enabled:false})):
              info.writer.enabled?run('Bật tự soạn',()=>{
                if(confirm('Bật tự soạn cho '+p.name+'? Với mỗi lệnh /giao mới có người nhận, Z sẽ gửi nội dung việc, ngữ cảnh dự án, hồ sơ và kỹ năng của người nhận tới '+modelName(info.writer)+'. Có thể dùng hạn mức tài khoản. Chỉ xem nháp trên PC.'))
                  return change('auto',{id:link.id,revision:info.writer.revision,enabled:true});
              },true):run('Cài đặt AI',setup)),
          div('of-row',cancel,refresh()));
        else panel.append(div('of-copy','Đối chiếu tên và ID với tin bot vừa trả trong nhóm. Chỉ xác nhận nếu đúng nhóm của '+p.name+'.'),
          div('of-row',run('Xác nhận liên kết',()=>change('confirm',{id:link.id,chat:group.chat}),true),cancel));
      }else{
        const cmd='/ghep@'+info.name+' '+link.code;
        const pick=div('of-grow',h('strong',null,'Chọn một nhóm trên Telegram'),
          div('of-muted','Quét mã hoặc mở Telegram để thêm bot vào nhóm. Nếu chưa có nhóm, hãy tạo nhóm trước.'),
          info.url&&h('a',{href:info.url,target:'_blank',rel:'noopener noreferrer'},'Mở Telegram',icon('arrow')));
        panel.append(div('of-pair',info.qr&&kit.qr(info.qr),pick),
          div('of-copy','Nếu bot đã ở trong nhóm, gửi lệnh sau bằng tài khoản đã ghép.'),
          code(cmd),div('of-row',run('Sao chép lệnh',async()=>{await navigator.clipboard.writeText(cmd);kit.toast('Đã sao chép.','good');},true),
            refresh(),cancel));
      }
      if(link?.state==='waiting'){
        panel.append(div('of-muted','Mã dùng một lần, hết hạn lúc '+new Date(link.expires).toLocaleTimeString('vi-VN')+'.'));
        timer=setTimeout(()=>{if(kit.isCurrent()&&turn===seq)void draw();},link.candidate?Math.max(1000,link.expires-Date.now()+100):3500);
      }
    }
    await draw();
    return;
  }
  el.append(local);
});
`;
