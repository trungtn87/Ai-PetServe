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
      form.append(div('of-hint','Lưu và phân công thủ công trên PC. Chưa gọi AI hoặc gửi tin Telegram.'));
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
  const local=div('of-row of-muted',icon('lock'),'Chỉ lưu trên máy');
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
      function draw(status){
        const rows=p.tasks.filter(t=>!status||status===t.status).reverse();
        list.replaceChildren(...rows.map(t=>button('Mở việc '+t.title,()=>edit('task',t),'of-task',
          div('of-grow',h('strong',null,t.title),div('of-muted',employee(t.memberId)?.name||'Chưa phân công')),
          text('of-state '+t.status,states[t.status]),icon('edit'))));
        if(!rows.length)list.append(div('of-muted','Không có việc ở trạng thái này.'));
      }
      const filter=h('select',{class:'field','aria-label':'Lọc trạng thái',onchange:e=>draw(e.target.value)},
        h('option',{value:''},'Tất cả trạng thái'),Object.entries(states).map(([id,s])=>h('option',{value:id},s)));
      draw('');
      tasks.append(div('of-between of-filter',filter,text('of-muted',summary.done+' đã xong')),list);
    }
    const team=div('of-tile of-block',heading('Nhân viên',p.members.length),
      div('of-leader',image('z'),div('',h('strong',null,'Z · Điều phối'),div('of-muted','Phân công thủ công'))),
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
    const link=(name,body)=>div('of-tile of-block',title(name),div('of-copy',body));
    el.append(div('of-grid',
      link('Telegram','Chưa liên kết cuộc trò chuyện. Chưa nhận hoặc gửi tin cho dự án.'),
      link('Tự phân công','Chưa bật. Bạn có thể chọn nhân viên khi tạo việc.'),
      link('AI và công cụ','Dự án chưa dùng AI, MCP hay Google Drive. Các kết nối cũ vẫn quản lý ở mục Hệ thống.')));
  }
  el.append(local);
});
`;
