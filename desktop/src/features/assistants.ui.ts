// Nhúng trong panel Việc. Toàn bộ nội dung do người dùng/AI cung cấp đi qua kit.h (text node).
export const assistantScript = String.raw`
async function mountAssistants(el, kit, STATE, openConnections) {
  const { h, button, message, badge } = kit;
  const api = (op, params) => kit.call('assistants', Object.assign({}, params, {op}));
  const settings = () => api('settings');
  const names = { antigravity:'Antigravity · Gemini', codex:'Codex · ChatGPT', default:'Theo cài đặt PC' };
  const tags = { pending:'Chờ xem', approved:'Đã duyệt', discarded:'Đã bỏ', replaced:'Có bản mới' };
  const tabs = h('div',{class:'actions'});
  const area = h('div',{class:'panel'});
  const legacy = Array.from(el.children);
  const row = (...items) => h('div',{class:'actions'},items);
  const label = (title,field) => h('label',{class:'field-label'},title,field);
  const input = (value='',placeholder='') => h('input',{class:'field',value,placeholder});
  const box = (value='',placeholder='') => h('textarea',{class:'field',rows:4,maxlength:2000,placeholder},value);
  const check = checked => h('input',{type:'checkbox',checked});
  const select = (choices,value) => h('select',{class:'field'},choices.map(([v,t]) => h('option',{value:v,selected:v===value},t)));
  const copy = text => navigator.clipboard.writeText(text).then(() => kit.toast('Đã sao chép.','good'));
  function card(title,...items) {
    const c = kit.card(title);
    c.body.append(...items);
    area.append(c.el);
    return c.body;
  }
  let config = await settings(), page, timer, generation = 0;
  el.prepend(tabs,area);
  async function show(next) {
    clearInterval(timer);
    const epoch = ++generation;
    config = await settings();
    if (epoch !== generation) return;
    page = next;
    if (!config.enabled && next !== 'Kết nối') page = 'Việc có công cụ';
    const sections = config.enabled ? ['Hộp việc','Trợ lý','Kết nối','Việc có công cụ'] : ['Việc có công cụ','Kết nối'];
    tabs.replaceChildren(...sections.map(t => button(t,() => show(t),page===t?'primary':'ghost')));
    legacy.forEach(n => n.hidden = page !== 'Việc có công cụ');
    area.replaceChildren();
    if (page==='Kết nối') return connections();
    if (page==='Việc có công cụ') return;
    const list = await api('assistant.list');
    if (epoch!==generation) return;
    if (page==='Trợ lý') return profiles(list);
    return inbox(list,epoch);
  }
  const fillModels = (list,names) => list.replaceChildren(...names.map(m => h('option',{value:m},m)));
  // Hỏi tiến độ mỗi giây tới khi xong. Trả về rỗng nếu lỗi, đã dừng hoặc đã rời trang.
  async function follow(id,place,title) {
    const line = message(title+'…');
    place.replaceChildren(line,row(button('Dừng',async () => {
      place.replaceChildren(message('Đã dừng.')); await api('test',{id,cancel:true});
    },'ghost')));
    while (document.body.contains(line)) {
      const r = await api('test',{id}).catch(e => { if (document.body.contains(line)) throw e; });
      if (!document.body.contains(line)) return;
      if (r.state==='failed') { place.replaceChildren(message(r.error,'warn')); return; }
      if (r.state==='done') { place.replaceChildren(); return r; }
      line.textContent = title+(r.state==='queued'?' · Chờ việc đang chạy xong':r.step?' · '+r.step:'')+'…';
      await new Promise(resolve => setTimeout(resolve,1000));
    }
  }
  const outcome = { blocked:'AI đã thử và bị chặn', untried:'AI không gọi công cụ nào' };
  const day = ms => new Date(ms).toLocaleDateString('vi-VN');
  const checksText = c => 'Đọc tệp: '+outcome[c.file]+'. Chạy lệnh: '+outcome[c.command]+'. Mở trang: '+outcome[c.web]+'.';
  function unlocking(models) {
    const rows = h('div');
    card('Mở khóa AI trên PC',
      message('Bài kiểm tra gửi 4 câu ngắn tới Google hoặc ChatGPT bằng tài khoản của bạn, có tính vào lượt dùng. Z bảo AI đọc một tệp giả, chạy một lệnh và mở một trang trên máy này. AI làm được điều nào thì Z giữ khóa.'),
      message('Bài này kiểm tra CLI, không dựng tường ngăn riêng của Windows. Kết quả giữ 30 ngày. CLI đổi bản thì cần kiểm tra lại.'),rows);
    const draw = async () => {
      const {gates,test} = await api('unlock.status');
      const parts = gates.map(g => {
        const file = input(g.found||'','Đường dẫn tới '+(g.provider==='codex'?'codex.exe':'agy.exe')), place = h('div');
        const state = { open:'Đã mở khóa', locked:'Đang khóa', expired:'Đã quá hạn, cần kiểm tra lại', changed:'Z Desk đã đổi bản, cần kiểm tra lại', unsupported:'Chỉ dùng trên Windows' }[g.state];
        const mark = badge(state,g.state==='open'?'good':'warn');
        const wait = async id => {
          mark.textContent = 'Đang khóa'; mark.className = 'badge warn';
          const r = await follow(id,place,'Đang kiểm tra '+names[g.provider]);
          if (!r) return;
          fillModels(models,r.result.models);
          kit.toast('Đã mở khóa '+names[g.provider]+'.','good');
          await draw();
        };
        const box = h('div',{class:'panel'},row(h('strong',null,names[g.provider]),mark));
        if (g.state==='open') box.append(message(g.by==='admin'
          ? 'Theo biên bản của quản trị viên, tới '+day(g.until)+'.'
          : 'Bản '+g.version+' · Kiểm tra ngày '+day(g.at)+', dùng tới '+day(g.until)+'. '+checksText(g.checks)));
        if (g.state!=='unsupported') box.append(label('Tệp CLI trên máy',file),row(
          button(g.state==='open'?'Kiểm tra lại':'Kiểm tra và mở khóa',async () => {
            const target = file.value.trim();
            if (!target) throw new Error('Chưa thấy CLI trên máy. Cài đặt, đăng nhập rồi nhập đường dẫn tới tệp.');
            if (!confirm('Chạy và kiểm tra tệp này?\n'+target+'\n\nZ gửi 4 câu thử tới '+names[g.provider]+'. Không gửi ghi chú hay dữ liệu của bạn.')) return;
            const {id} = await api('unlock.start',{provider:g.provider,file:target});
            await wait(id);
          },g.state==='open'?'ghost':'primary'),
          g.state==='open' && g.by==='self' ? button('Khóa lại',async () => {
            if (!confirm('Khóa '+names[g.provider]+' và dừng các lượt soạn?')) return;
            await api('unlock.lock',{provider:g.provider}); await show('Kết nối');
          },'danger') : ''),place);
        // Mở lại trang khi bài kiểm tra vẫn chạy thì hiện tiếp tiến độ.
        if (test && test.kind==='unlock' && test.provider===g.provider && ['queued','running'].includes(test.state))
          setTimeout(() => wait(test.id).catch(e => kit.toast(e.message,'warn')),500);
        return box;
      });
      rows.replaceChildren(...parts);
    };
    draw().catch(e => rows.replaceChildren(message(e.message,'warn')));
  }
  function connections() {
    const enable = check(config.enabled), agy = check(config.allowed.includes('antigravity')), codex = check(config.allowed.includes('codex'));
    const provider = select([['antigravity',names.antigravity],['codex',names.codex]],config.provider);
    const model = input(config.model,'Tên Gemini, bấm Thử kết nối để lấy danh sách');
    const status = h('div');
    const models = h('datalist',{id:'ztModels'});
    model.setAttribute('list','ztModels');
    unlocking(models);
    card('Cài đặt AI cho trợ lý',row(label('Bật Trợ lý ',enable),label('Cho phép Antigravity ',agy),label('Cho phép Codex ',codex)),
      label('AI mặc định trên PC',provider),label('Mô hình Gemini của Antigravity',model),models,
      message('Áp dụng cho PC, Máy tính và Telegram. Không tự chuyển AI hoặc dùng khóa API. Đổi cài đặt sẽ dừng các lượt soạn đang chạy và đang chờ.'),
      message('Đăng nhập trước bằng agy login hoặc codex login. AI còn khóa thì mở khóa ở phần trên.'),
      row(button('Lưu cài đặt',async () => {
        if (config.enabled && !enable.checked && !confirm('Tắt Trợ lý, ngắt mọi nhóm Telegram và dừng các lượt soạn?')) return;
        await api('configure',{enabled:enable.checked,provider:provider.value,model:model.value,revision:config.revision,
          allowed:[agy.checked?'antigravity':null,codex.checked?'codex':null].filter(Boolean)});
        await show('Kết nối');
        kit.toast('Đã lưu cài đặt AI.','good');
      },'primary'),button('Thử kết nối',async () => {
        const {id} = await api('check',{provider:provider.value});
        const r = await follow(id,status,'Đang thử kết nối');
        if (!r) return;
        fillModels(models,r.result.models);
        status.replaceChildren(message(r.result.models.length?'Chọn mô hình Gemini trong ô trên rồi lưu.':'Đã xác nhận ChatGPT qua Codex.','good'));
      })),status);
    if (!config.enabled) return;
    const b=config.bot;
    const bot = card('Telegram riêng',message('Ghép tài khoản riêng trước. Để nhận việc từ nhóm, mở dự án → Kết nối. Tin nhắn đi qua Telegram.'));
    if (b.status) bot.append(message(b.status,'warn'));
    if (b.name) bot.append(badge('@'+b.name+(b.paired?' · '+b.paired:''),b.paired?'good':''));
    if (!b.paired) {
      const token = h('input',{type:'password',class:'field',autocomplete:'off',placeholder:b.saved?'Đã lưu token':'Token từ BotFather'});
      bot.append(token,row(button('Lấy mã ghép',async () => {
        await api('bot.connect',{token:token.value}); token.value=''; await show(page);
      }),button('Kiểm tra ghép',async () => {
        await show(page);
        const now = config.bot;
        if (now.paired) kit.toast('Đã ghép Telegram với '+now.paired+'.','good');
        else if (now.expires>Date.now() && now.candidate) kit.toast('Có người gửi đúng mã. Đối chiếu rồi bấm Cho phép.','good');
        else if (now.expires>Date.now() && now.code) kit.toast('Bot chưa nhận được mã. Nhắn /start '+now.code+' cho bot rồi kiểm tra lại.','warn');
        else kit.toast('Chưa có mã ghép hoặc mã đã hết hạn. Bấm Lấy mã ghép.','warn');
      },'ghost')));
      if (b.expires>Date.now()) {
        if (b.code) bot.append(message('Nhắn /start '+b.code+' cho bot trước '+kit.when(new Date(b.expires).toISOString())+'. Sau đó bấm Kiểm tra ghép.'));
        if (b.candidate) bot.append(message('Đối chiếu '+b.candidate.check+' · '+b.candidate.name+' ('+b.candidate.user+')'),
          row(button('Cho phép',async () => { await api('bot.confirm',{owner:b.candidate.owner}); await show(page); },'primary')));
      }
    }
    if (b.saved) bot.append(row(button('Ngắt Telegram',async () => {
      if (!confirm('Ngắt bot riêng, ngắt tất cả nhóm dự án và dừng việc Telegram?')) return;
      await api('bot.disconnect',{remove:confirm('Xóa luôn token đã lưu trên PC?')}); await show(page);
    },'danger')));
  }
  function proposal(a) {
    const p = a.profile;
    const panel = card('Xem lại · '+p.name+' · v'+p.version, message(p.role+' · '+names[p.provider]+' · '+p.format),
      message('Kênh nhận việc: PC'+(p.phone?', Máy tính':'')+(p.telegram?', Telegram':'')+(p.active?'':' · Tạm nghỉ')),
      h('pre',null,p.instructions),row(...[true,false].map(accept => button(accept?'Lưu cho lần sau':'Bỏ đề nghị',async () => {
        await api('assistant.confirm',{id:a.id,accept}); await show('Trợ lý');
      },accept?'primary':'ghost'))));
    if(a.channel==='Telegram' && config.devices?.length) {
      const target=select(config.devices.map(d=>[d.target,d.name]),config.devices[0].target);
      panel.append(label('Chỉ chuyển hồ sơ cho điện thoại này duyệt',target),row(button('Chuyển tới Máy tính',async()=>{
        await api('forward',{id:a.id,target:target.value});
        kit.toast('Mở Máy tính trên điện thoại đã chọn để xem.','good');
      })));
    }
  }
  function editor(p={},latest=p) {
    clearInterval(timer);
    area.replaceChildren();
    const name=input(p.name,'Tên gọi'), role=input(p.role||'Thư ký'), instructions=box(p.instructions,'Ví dụ: Viết ngắn, đưa phần còn vướng lên đầu.');
    const format=input(p.format||'Đã xong|Còn vướng|Tiếp theo|Phụ trách');
    const ai=select(['default',...config.allowed].map(k=>[k,names[k]]),p.provider||'default');
    const active=check(p.active!==false),phone=check(p.phone!==false),telegram=check(!!p.telegram);
    const template=select([['Thư ký','Thư ký'],['Điều phối','Điều phối'],['Báo cáo','Báo cáo']],role.value);
    template.onchange=() => {
      role.value=template.value;
      format.value=({'Thư ký':'Quyết định|Việc tiếp|Thời hạn|Phụ trách','Điều phối':'Ưu tiên|Phụ thuộc|Cần hỏi','Báo cáo':'Còn vướng|Đã xong|Kế hoạch'})[role.value];
    };
    card(p.id?'Sửa hồ sơ · '+p.name:'Tuyển trợ lý',label('Mẫu',template),label('Tên',name),label('Vai trò',role),
      label('Lời dặn',instructions),label('Các mục báo cáo, cách nhau bằng |',format),label('AI',ai),
      row(label('Hoạt động ',active),label('Máy tính ',phone),label('Telegram ',telegram)),
      row(button('Xem trước hồ sơ',async () => {
        const r=await api('assistant.propose',{id:p.id,version:latest.version,name:name.value,role:role.value,instructions:instructions.value,
          format:format.value,provider:ai.value,active:active.checked,phone:phone.checked,telegram:telegram.checked});
        area.replaceChildren(); proposal(r.proposal);
      },'primary'),button('Quay lại',()=>show('Trợ lý'),'ghost')));
  }
  function profiles(list) {
    const request = box('','Tuyển An làm thư ký. Viết báo cáo tuần gọn từ ghi chú.');
    const progress=h('div');
    async function suggest() {
      const description=request.value.trim();
      if(!description) throw new Error('Nhập mô tả trước.');
      if(!confirm('Gửi mô tả này tới '+names[config.provider]+' để gợi ý hồ sơ?\n'+description)) return;
      const {id}=await api('suggest',{description,revision:config.revision,provider:config.provider});
      progress.replaceChildren(message('Đang soạn hồ sơ…'),button('Dừng',async()=>{
        await api('suggestion',{id,cancel:true});
        progress.replaceChildren();
      }));
      while(document.body.contains(progress) && progress.childElementCount) {
        await new Promise(resolve=>setTimeout(resolve,1000));
        if(!document.body.contains(progress)||!progress.childElementCount) break;
        const result=await api('suggestion',{id});
        if(result.state==='failed') {progress.replaceChildren(message(result.error,'warn'));break;}
        if(result.state==='done') {editor(result.profile);break;}
      }
    }
    card('Đội trợ lý',message('Mô tả trợ lý muốn tuyển hoặc chọn mẫu. Xem lại trước khi lưu.'),request,
      row(button('Tuyển trợ lý',()=>{
        const text=request.value.trim();
        if (!text) return editor();
        const match=/^tuyển\s+(.+?)\s+làm\s+([^.,\n]+)[.,\n]*\s*([\s\S]*)$/iu.exec(text);
        const draft=match ? {name:match[1],role:match[2],instructions:match[3]||text} : {instructions:text};
        editor(draft);
      },'primary'),button('Gợi ý bằng '+names[config.provider],suggest)),progress);
    list.proposals.forEach(proposal);
    list.profiles.forEach(p => {
      card(p.name+' · '+p.role,badge((p.active?'Đang làm việc':'Tạm nghỉ')+' · v'+p.version),message(names[p.effective]),
        h('pre',null,p.instructions),row(button('Sửa hoặc tạm nghỉ',()=>editor(p)),button('Lịch sử',async () => {
          const r=await api('assistant.history',{id:p.id});
          area.replaceChildren();
          r.profiles.reverse().forEach(v=>card(v.name+' · v'+v.version,message(v.role+' · '+v.format),h('pre',null,v.instructions),
            row(button('Dùng lại bản này',()=>editor(v,p)))));
        }),button('Xóa hồ sơ',async () => {
          if (confirm('Xóa lời dặn của '+p.name+' và giữ báo cáo?')) {
            await api('assistant.delete',p); await show('Trợ lý');
          }
        },'danger')));
    });
  }
  async function inbox(list,epoch) {
    const available=list.profiles.filter(a=>a.active && a.available);
    if (available.length) {
      const agent=select(available.map(a=>[a.id,a.name+' · '+names[a.effective]+' · '+a.model]),available[0].id);
      const source=box('','Dán đúng ghi chú cần gửi…');
      const preview=h('div');
      const reset=()=>preview.replaceChildren();
      source.oninput=agent.onchange=reset;
      card('Giao việc cho trợ lý',agent,source,row(button('Xem trước',()=>{
        const a=available.find(a=>a.id===agent.value);
        const params={agentId:a.id,agentVersion:a.version,revision:list.revision,provider:a.effective,source:source.value,requestId:crypto.randomUUID()};
        preview.replaceChildren(message('Gửi tới '+names[a.effective]+' · '+a.model+' · '+a.name+' v'+a.version+' · Nhận tại PC'),
          h('pre',null,a.instructions+'\n\n'+params.source),row(button('Giao việc',async ()=>{
            await api('draft.submit',params); source.value=''; reset(); await refresh();
          },'primary')));
      })),preview);
    } else card('Bắt đầu',message('Chưa có trợ lý sẵn sàng.'),row(button('Tuyển trợ lý',()=>editor(),'primary')));
    const filter=select([['all','Tất cả'],['active','Đang làm'],['pending','Chờ xem'],['approved','Đã duyệt'],['failed','Lỗi']],'all');
    const rows=h('div');
    card('Báo cáo gần đây',filter,rows);
    let last='';
    async function refresh(){
      const {drafts}=await api('draft.list');
      const signature=JSON.stringify([drafts,filter.value]);
      if (signature===last || epoch!==generation) return;
      last=signature;
      const visible=drafts.filter(d=>filter.value==='all'||filter.value===d.review||filter.value===d.state||
        (filter.value==='active' && ['queued','running'].includes(d.state)));
      rows.replaceChildren(...visible.map(d=>row(button(d.id+' · '+d.name+' · Bản '+d.version,()=>open(d.id)),
        badge(tags[d.review]||STATE[d.state][0],d.review==='pending'?'warn':''),h('span',{class:'sub'},d.channel+' · '+names[d.provider]+
          (d.delivery==='check'?' · Kiểm tra Telegram':'')))));
      if(!visible.length) rows.append(message('Chưa có báo cáo.'));
    }
    filter.onchange=()=>refresh().catch(e=>kit.toast(e.message,'warn'));
    await refresh();
    if(epoch!==generation) return;
    timer=setInterval(()=>{ if(!document.body.contains(rows)) clearInterval(timer); else refresh().catch(()=>{}); },2500);
  }
  async function open(id) {
    const {draft:d}=await api('draft.get',{id});
    clearInterval(timer);
    area.replaceChildren();
    const params={id,version:d.version};
    const actions=row(button('Hộp việc',()=>show('Hộp việc'),'ghost'),button('Cập nhật',()=>open(id),'ghost'));
    const body=card(id+' · '+d.name+' · Bản '+d.version,badge(tags[d.review]||STATE[d.state][0]),
      message(d.channel+' · '+names[d.provider]+' · '+d.model+' · Hồ sơ v'+d.agentVersion),
      h('details',null,h('summary',null,'Ghi chú gốc'),h('pre',null,d.source.split('\n').map((s,i)=>(i+1)+'. '+s).join('\n'))),actions);
    if(d.feedback) body.append(message('Góp ý: '+d.feedback));
    if(d.error) body.append(message(d.error,'warn'));
    if(['running','queued'].includes(d.state)) {
      const check=setInterval(async()=>{
        if(!document.body.contains(body)) {clearInterval(check);return;}
        try {
          const current=await api('draft.get',{id});
          if(document.body.contains(body) && current.draft.state!==d.state) {clearInterval(check);await open(id);}
        } catch {clearInterval(check);}
      },2200);
      actions.append(button('Dừng việc',async()=>{await api('draft.cancel',params);await open(id);},'danger'));
      return;
    }
    if(d.recalled?.length) body.append(h('details',null,h('summary',null,'Dùng '+d.recalled.length+' điều Z nhớ'),h('ul',null,d.recalled.map(t=>h('li',null,t)))));
    if(d.result) {
      body.append(h('pre',null,d.result),row(button('Sao chép',()=>copy(d.result)),button('Tải văn bản',()=>{
        const url=URL.createObjectURL(new Blob([d.result],{type:'text/plain;charset=utf-8'}));
        h('a',{download:id+'.txt',href:url}).click();setTimeout(()=>URL.revokeObjectURL(url),1000);
      })));
      if(d.version>=4) body.append(message(d.version===5?'Đã đủ 5 bản. Giao lại trong Hộp việc nếu cần.':'Còn một lượt sửa.','warn'));
      if(d.review==='pending') body.append(row(...['approved','discarded'].map(decision=>button(decision==='approved'?'Duyệt bản này':'Bỏ bản này',async()=>{
        await api('draft.review',{...params,decision});await open(id);
      },decision==='approved'?'primary':'ghost'))));
      if(['pending','approved'].includes(d.review)) {
        const feedback=box('','Viết góp ý hoặc lời dặn…');
        body.append(feedback,row(button('Chỉ sửa bản này',async()=>{
          if(!confirm('Gửi góp ý qua '+names[d.provider]+' và trả bản mới ở '+d.channel+'?'))return;
          const r=await api('draft.revise',{...params,agentVersion:d.agentVersion,provider:d.provider,revision:config.revision,feedback:feedback.value,requestId:crypto.randomUUID()});
          await open(r.draft.id);
        }),button('Dạy '+d.name,async()=>{
          const r=await api('assistant.propose',{id:d.agentId,version:d.agentVersion,teach:feedback.value});
          proposal(r.proposal);
        })));
      }
    } else {
      actions.append(button('Sao chép yêu cầu',async()=>copy((await api('draft.copy',{id})).prompt)));
      if(d.channel==='PC' && !d.parent) actions.append(button('Thử lại',async()=>{
        const agents=await api('assistant.list');
        const a=agents.profiles.find(p=>p.id===d.agentId && p.active && p.available);
        if(!a) throw new Error('Trợ lý đã tắt hoặc không còn trong danh sách.');
        if(!confirm('Giao lại cho '+a.name+' v'+a.version+' qua '+names[a.effective]+' · '+a.model+'?\n'+a.instructions+'\n'+d.source)) return;
        const r=await api('draft.submit',{agentId:a.id,agentVersion:a.version,revision:agents.revision,provider:a.effective,source:d.source,requestId:crypto.randomUUID()});
        await open(r.draft.id);
      }));
    }
    body.append(row(button('Xóa cả báo cáo',async()=>{
      if(!confirm('Xóa ghi chú và tất cả phiên bản trên máy này?'))return;
      await api('draft.delete',params); await show('Hộp việc');
    },'danger')));
  }
  await show(openConnections?'Kết nối':config.enabled?'Hộp việc':'Việc có công cụ');
}
`;
