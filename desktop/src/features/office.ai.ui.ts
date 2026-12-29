// Dùng trong panel văn phòng. Nội dung người dùng và kết quả AI chỉ là text node.
export const workScript = String.raw`
  const modelName=c=>(c.provider==='codex'?'Codex':'Antigravity')+' · '+(c.model||'Chưa chọn mô hình');
  const aiLabel={queued:'Đang chờ',running:'Đang soạn',ready:'Xem nháp',approved:'Đã duyệt',
    failed:'Xem lỗi',cancelled:'Đã dừng',interrupted:'Gián đoạn'};
  const busy=r=>r&&(r.state==='running'||r.state==='queued');
  const requestAI=(action,args={})=>call('ai',{projectId:p.id,action,...args});

  function openWork(task){
    const modal=h('dialog',{class:'of-dialog of-work','aria-labelledby':'work-title'});
    const content=div('of-work-body');
    const person=employee(task.memberId);
    const banner=div('of-between',div('of-row',div('of-round',icon('spark')),div('of-grow',
      div('of-muted',p.name+' · '+(person?.name||'Chưa phân công')),h('h3',{id:'work-title'},task.title))),
      button('Đóng',()=>modal.close(),'of-x',icon('close')));
    modal.append(banner,content);
    document.body.append(modal);
    modal.showModal();
    let timer,version=0,refresh=false;
    const live=()=>modal.open&&kit.isCurrent();
    const api=(action,args={})=>requestAI(action,{...args,taskId:task.id});
    const config=()=>{refresh=false;modal.close();return kit.open('agent',{connections:true});};
    const copy=str=>kit.button('Sao chép',async()=>{await navigator.clipboard.writeText(str);kit.toast('Đã sao chép.','good');});
    const message=s=>div('of-hint',s);
    const body=s=>h('pre',{class:'of-draft'},s);
    const report=e=>{if(live())content.replaceChildren(message(e.message),div('of-row',kit.button('Thử lại',load),
      kit.button('Mở Điều khiển từ xa',()=>{refresh=false;modal.close();return kit.open('remote');})));};
    modal.onclose=()=>{clearTimeout(timer);modal.remove();if(refresh&&kit.isCurrent())void go(route);};

    function compose(previous){
      const notes=div('of-note-options',p.notes.map(n=>h('label',null,
        h('input',{type:'checkbox',value:n.id}),n.title)));
      const feedback=h('textarea',{class:'field',rows:3,maxlength:2000,placeholder:'Ví dụ, rút gọn và giữ lại các con số.'});
      const preview=kit.button('Xem trước yêu cầu',async()=>{
        const args={noteIds:[...notes.querySelectorAll('input:checked')].map(n=>n.value),
          feedback:feedback.value.trim(),baseId:previous?.id};
        if(previous&&!args.feedback){feedback.focus();return kit.toast('Nhập góp ý cho lần sửa này.','bad');}
        const prepared=await api('preview',args);
        if(!live())return;
        const back=Array.from(content.children);
        const submit=kit.button(previous?'Gửi AI sửa':'Gửi AI soạn',async()=>{
          await api('start',{...args,signature:prepared.signature});
          refresh=true;
          if(live())await load();
        },'primary');
        content.replaceChildren(title('Nội dung gửi tới '+modelName(prepared.config)),
          message('Kiểm tra thông tin riêng trước khi gửi. Bản nháp chỉ hiện trên PC.'),
          body(prepared.prompt),div('of-end',kit.button('Quay lại',()=>content.replaceChildren(...back)),copy(prepared.prompt),
          prepared.config.enabled?submit:kit.button('Cài đặt AI',config,'primary')));
      },'primary');
      content.replaceChildren(div('of-copy',task.detail||task.title),
        div('of-row',chip(person.role),roleNames(person).map(chip)),
        message('Z dùng yêu cầu, ngữ cảnh dự án, lời dặn và kỹ năng của '+person.name+'. Chỉ những ghi chú bạn chọn bên dưới mới được gửi thêm.'),
        ...(previous?[h('label',{class:'of-field'},'Góp ý cho bản nháp',feedback)]:[]),
        ...(p.notes.length?[h('fieldset',null,h('legend',null,'Ghi chú đính kèm · tối đa 8'),notes)]:[]),
        div('of-end',kit.button('Quay lại',load),preview));
    }
    async function load(){
      clearTimeout(timer);
      const turn=++version;
      try {
        const details=await api('detail');
        if(!live()||version!==turn)return;
        const latest=details.runs[0], last=details.runs.find(r=>r.result);
        const label=latest?modelName(latest):modelName(details.config);
        content.replaceChildren(div('of-between',text('of-muted',label),latest&&chip(latest.automatic?'Từ nhóm Telegram':'Giao trên PC')));
        if(busy(latest)){
          refresh=true;
          content.append(div('of-leader',image('z'),div('of-grow',title(aiLabel[latest.state]),
            div('of-muted','Bạn có thể đóng cửa sổ này. Bản nháp sẽ chờ duyệt trong Hộp việc.'))),
            div('of-end',kit.button('Dừng soạn',async()=>{await api('stop',{id:latest.id});if(live())await load();},'danger')));
          timer=setTimeout(()=>{if(live()&&turn===version)void load();},2300);
          return;
        }
        if(latest&&!latest.result)content.append(message(latest.error||'Đã dừng soạn. Z không tự gửi lại yêu cầu.'));
        if(last){
          content.append(div('of-between',title(last.state==='approved'?'Bản đã duyệt':'Bản nháp của '+last.name),
            text('of-muted',new Date(last.created).toLocaleString('vi-VN'))),body(last.result));
          if(last.changed)content.append(message('Việc hoặc người nhận đã thay đổi. Bản này chỉ để tham khảo.'));
          const older=details.runs.filter(r=>r.result&&r.id!==last.id);
          if(older.length)content.append(h('details',null,h('summary',null,'Bản trước ('+older.length+')'),
            older.map(r=>div('',div('of-muted',r.name+' · '+new Date(r.created).toLocaleString('vi-VN')),body(r.result)))));
        }else if(!latest)content.append(div('of-copy',task.detail||task.title),
          message('Xem trước yêu cầu trước khi gửi. Z soạn văn bản để bạn duyệt, không đăng bài hoặc gửi nội dung vào nhóm.'));
        const buttons=div('of-end');
        if(last)buttons.append(copy(last.result));
        if(!person){
          content.append(message('Hãy chọn người phụ trách rồi lưu việc trước khi soạn.'));
        }else if(details.status!=='done'){
          if(last&&!last.changed)buttons.append(kit.button('Yêu cầu sửa',()=>compose(last)));
          if(last?.state==='ready'&&!last.changed&&details.status==='review'){
            buttons.append(kit.button('Duyệt và hoàn thành',async()=>{
              await api('approve',{id:last.id});
              refresh=true;
              if(live()){modal.close();kit.toast('Đã duyệt. Bản này được giữ trên PC.','good');}
            },'primary'));
          }else buttons.append(kit.button(latest?'Soạn lại':'Chuẩn bị bản nháp',()=>compose(),'primary'));
        }
        if(!details.config.enabled||latest?.state==='failed')buttons.prepend(kit.button('Cài đặt AI',config));
        content.append(buttons);
      }catch(e){report(e);}
    }
    content.append(div('of-muted','Đang mở việc…'));
    void load();
  }
`;
