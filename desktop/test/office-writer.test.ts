import assert from 'node:assert/strict';
import { test } from 'node:test';
import { mkdtemp, readFile } from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import { BookStore, type OfficeRun } from '../src/assistants/book.js';
import { Assistants } from '../src/assistants/service.js';
import { Telegram } from '../src/assistants/telegram.js';
import { OfficeWriter } from '../src/office/writer.js';
import { OfficeStore } from '../src/office/store.js';
import { plainProtector } from '../src/agent/secrets.js';
import { parseCommandRequest } from '../src/remote/protocol.js';
import { FakePhone } from './phone.js';

async function rig() {
  const dir = await mkdtemp(path.join(os.tmpdir(),'z-work-'));
  const office = new OfficeStore(path.join(dir,'office'),plainProtector);
  const protector = { ...plainProtector, kind:'dpapi' as const };
  const store = new BookStore(path.join(dir,'book'),protector);
  const flags = { now: 1800000000000, privateMcp:false, result:'Bản nội dung mẫu', fail:false, before:async()=>{} };
  const prompts: string[] = [];
  const queue = new Map<string, (signal: AbortSignal)=>Promise<void>>();
  const signals = new Map<string, AbortController>();
  const options = {
    jobs:{
      enqueueDraft:(id:string,task:(signal:AbortSignal)=>Promise<void>)=>{queue.set(id,task);},
      stopDraft:(id:string)=>{signals.get(id)?.abort();queue.delete(id);},
    },
    writer:{
      check:async()=>[],
      write: async (_provider: string,_model: string,prompt:string,signal:AbortSignal,check:()=>Promise<void>)=>{
        await flags.before();
        await check();
        signal.throwIfAborted();
        prompts.push(prompt);
        if (flags.fail) throw new Error('Bí mật lỗi SDK');
        return flags.result;
      },
    },
    privateMcp:async()=>flags.privateMcp,
  };
  const desk = new Assistants({ ...options, paired:async()=>false, store, now:()=>flags.now });
  const work = new OfficeWriter(desk,office,options);
  const sent: string[]=[];
  const bot = new Telegram(desk,async(_,method,p)=>{
    assert.equal(method,'sendMessage');
    sent.push(String(p.text));
    return true;
  },office,work);
  const projects = (await office.view()).projects;
  const a=projects[0]!.id, b=projects[1]!.id;
  const project = async (id=a)=>(await office.view(id)).project!;
  const add = async (fields:object,projectId=a) => (await office.save({
    ...fields, projectId, revision:(await office.view()).revision,
  })).id;
  const taskId = await add({kind:'task',title:'Soạn bài',detail:'Yêu cầu mẫu BOT-DEMO-SECRET',
    memberId:(await project()).members[0]!.id,status:'todo'});
  const note = await add({kind:'note',title:'Ghi chú chọn',body:'Thông tin được chọn'});
  await add({kind:'note',title:'Ghi chú ẩn',body:'Không dùng nội dung này'});
  const other = await add({kind:'note',title:'Bí mật dự án khác',body:'Không gửi'},b);
  await store.update(book=>{
    book.settings.enabled=true;
    book.settings.model='gemini-test';
    book.bot={name:'demo_bot',botId:11,token:'BOT-DEMO-SECRET',buttons:[],
      pair:{user:22,chat:22,owner:'tg:sample',name:'Người thử',check:'123456'},
      groups:[{id:'sample',state:'linked',projectId:a,since:1,group:{chat:-1,title:'Một'}},
        {id:'other',state:'linked',projectId:b,since:1,group:{chat:-2,title:'Hai'}}]};
  });
  const request=(op:string,params:object={})=>work.control('ai.'+op,{taskId,projectId:a,...params}) as Promise<any>;
  const preview=(params:object={})=>request('preview',params);
  const start=async(params:object={})=>request('start',{...params,signature:(await preview(params)).signature});
  const current=async()=> (await request('detail')).runs[0] as OfficeRun;
  const execute=async(id?:string)=>{
    const key=id??[...queue.keys()][0]!;
    const fn=queue.get(key);
    assert.ok(fn);
    const signal=new AbortController();
    signals.set(key,signal);
    queue.delete(key);
    await fn(signal.signal);
  };
  let seq=0;
  const send=(chat:number,text:string,extra={})=>bot.receive({update_id:++seq,message:{
    chat:{id:chat,type:'group'},from:{id:22,is_bot:false},date:Math.floor(flags.now/1000),message_id:seq,text,...extra}},11);
  const enable=async()=>{
    await bot.control('group.auto',{id:'sample',projectId:a,enabled:true,revision:1});
    flags.now+=2000;
  };
  return {a,b,store,protector,office,desk,bot,work,project,taskId,add,note,other,flags,queue,prompts,sent,
    request,preview,start,execute,current,send,enable};
}

test('AI văn phòng · xem trước chính xác một việc, một nhân viên và ghi chú được chọn',async()=>{
  const r=await rig();
  const params={noteIds:[r.note]};
  const before=await r.preview(params);
  for(const text of ['Soạn bài','Thông tin được chọn','Mai','Biên tập','Kinh doanh hải sản'])
    assert.ok(before.prompt.includes(text),text);
  for(const text of ['BOT-DEMO-SECRET','Không dùng nội dung này','Bí mật dự án khác','Giao đồ ăn','Quân','Tổng hợp thu chi'])
    assert.ok(!before.prompt.includes(text),text);
  assert.equal(r.prompts.length,0);
  await assert.rejects(r.preview({noteIds:[r.other]}));
  await assert.rejects(r.request('detail',{projectId:r.b}));
  await assert.rejects(r.request('start',{signature:before.signature}));
  const {id}=await r.request('start',{...params,signature:before.signature});
  assert.equal((await r.project()).tasks[0]?.status,'doing');
  await assert.rejects(r.request('start',{...params,signature:before.signature}));
  await r.execute(id);
  assert.deepEqual(r.prompts,[before.prompt]);
  assert.equal((await r.current()).state,'ready');
  assert.equal((await r.project()).tasks[0]?.status,'review');
  assert.equal((await r.request('list',{projectId:r.b})).items.length,0);
  assert.deepEqual((await r.desk.request('pc','draft.list')).drafts,[]);
  assert.ok(!(await readFile(r.store.file,'utf8')).includes(r.flags.result));
  assert.equal(await new BookStore(r.store.file,r.protector).read(b=>b.officeRuns?.[0]?.result),r.flags.result);
  assert.equal(r.sent.length,0);
});

test('AI văn phòng · góp ý chỉ sửa đúng bản, chặn duyệt nhầm và giữ kết quả sau duyệt',async()=>{
  const r=await rig();
  const first=await r.start();
  await r.execute();
  const params={feedback:'Rút gọn',baseId:first.id};
  const draft=await r.preview(params);
  assert.match(draft.prompt,/Rút gọn/);
  assert.ok(draft.prompt.includes(r.flags.result));
  await assert.rejects(r.preview({...params,baseId:'lạ'}));
  r.flags.result='Bản thứ hai';
  const second=await r.start(params);
  await r.execute();
  assert.equal((await r.request('detail')).runs.length,2);
  await assert.rejects(r.request('approve',{id:first.id}));
  await r.request('approve',{id:second.id});
  assert.equal((await r.current()).state,'approved');
  assert.equal((await r.current()).result,'Bản thứ hai');
  assert.equal((await r.project()).tasks[0]?.status,'done');
  await assert.rejects(r.start());
  assert.equal(r.prompts.length,2);
});

test('AI văn phòng · không gửi khi sửa hồ sơ, đổi lựa chọn AI hoặc bật MCP riêng tư',async()=>{
  const r=await rig();
  const old=await r.preview();
  const member=(await r.project()).members[0]!;
  await r.add({kind:'member',...member,role:'Vai trò mới'});
  await assert.rejects(r.request('start',{signature:old.signature}));
  r.flags.privateMcp=true;
  await assert.rejects(r.start(),/MCP/);
  r.flags.privateMcp=false;
  await r.start();
  r.flags.before=async()=>{await r.add({kind:'member',...member,instructions:'Mới đổi'});};
  await r.execute();
  assert.equal((await r.current()).state,'failed');
  assert.equal((await r.project()).tasks[0]?.status,'todo');
  await r.start();
  await r.store.update(b=>b.settings.revision++);
  await r.work.revoke();
  assert.equal((await r.current()).state,'cancelled');
  assert.equal(r.prompts.length,0);
  assert.equal(r.queue.size,0);
});

test('AI văn phòng · dừng lượt đang chạy, không phát lại sau khởi động và không lưu lỗi thô',async()=>{
  const r=await rig();
  const run=await r.start();
  r.flags.before=async()=>{await r.request('stop',{id:run.id});};
  await r.execute();
  assert.equal((await r.current()).state,'cancelled');
  assert.equal(r.prompts.length,0);
  r.flags.before=async()=>{};
  r.flags.fail=true;
  await r.start();
  await r.execute();
  assert.equal((await r.current()).state,'failed');
  assert.ok(!JSON.stringify(await r.request('detail')).includes('Bí mật lỗi SDK'));
  await r.start();
  await r.work.revoke('restart');
  assert.equal((await r.current()).state,'interrupted');
  assert.equal((await r.project()).tasks[0]?.status,'todo');
  assert.equal(r.queue.size,0);
  assert.equal(r.prompts.length,1);
});

test('AI nhóm · mặc định tắt, chỉ tự soạn cho tin mới của đúng nhóm và không gửi nháp vào nhóm',async()=>{
  const r=await rig();
  await r.send(-1,'/giao Viết bài đầu');
  assert.equal(r.queue.size,0);
  const old=Math.floor(r.flags.now/1000);
  await r.enable();
  await r.send(-1,'/giao Viết bài cũ',{date:old});
  await r.send(-2,'/giao Điều phối tài xế');
  await r.send(-1,'/giao Để sau');
  await r.send(-1,'/giao Viết bài',{from:{id:23,is_bot:false}});
  assert.equal(r.queue.size,0);
  await r.send(-1,'/giao Viết bài nội dung mới',{message_id:17});
  await r.send(-1,'/giao Viết bài nội dung mới',{message_id:17});
  assert.equal(r.queue.size,1);
  await r.execute();
  assert.equal(r.prompts.length,1);
  assert.match(r.prompts[0]!,/nội dung mới/);
  assert.ok(!r.prompts[0]!.includes('Thông tin được chọn'));
  assert.equal((await r.project()).tasks.at(-1)?.status,'review');
  assert.equal((await r.project(r.b)).tasks[0]?.status,'todo');
  assert.ok(!r.sent.join('').includes(r.flags.result));
  assert.ok(!r.sent.join('').includes('nội dung mới'));
});

test('AI nhóm · tắt tự soạn, ngắt nhóm và đổi cài đặt thu hồi lượt chờ, cấm điều khiển từ điện thoại',async()=>{
  const r=await rig();
  await r.enable();
  await r.send(-1,'/giao Viết bài chờ');
  const link=await r.store.read(b=>b.bot.groups![0]!);
  assert.ok(link.state==='linked' && link.auto);
  await r.bot.control('group.auto',{id:link.id,projectId:r.a,enabled:false,autoId:link.auto.id});
  assert.equal(r.queue.size,0);
  await r.enable();
  await r.send(-1,'/giao Mai: Viết bài tiếp');
  await r.bot.control('group.unlink',{id:link.id,projectId:r.a});
  assert.equal(r.queue.size,0);
  assert.equal(r.prompts.length,0);
  for (const op of ['ai.start','ai.preview','ai.approve','group.auto']) {
    const payload=new FakePhone().command(op).payload;
    assert.throws(()=>parseCommandRequest(JSON.parse(Buffer.from(payload,'base64url').toString())));
  }
  const other=await rig();
  await other.enable();
  const s=await other.desk.request('pc','settings');
  await other.desk.request('pc','configure',{...s,provider:'codex'});
  const current=await other.store.read(b=>b.bot.groups![0]!);
  assert.ok(current.state==='linked' && !current.auto);
});

test('AI văn phòng · giữ bản cũ để duyệt sau lần sửa thất bại, không chấp nhận việc đã đổi',async()=>{
  const r=await rig();
  const first=await r.start();
  await r.execute();
  r.flags.result='   ';
  await r.start({baseId:first.id,feedback:'Viết lại'});
  await r.execute();
  assert.equal((await r.current()).state,'failed');
  assert.equal((await r.project()).tasks[0]?.status,'review');
  await r.request('approve',{id:first.id});
  assert.equal((await r.current()).state,'approved');
  const changed=await rig();
  const run=await changed.start();
  await changed.execute();
  const t=(await changed.project()).tasks[0]!;
  await changed.add({kind:'task',...t,title:'Việc đã đổi'});
  await assert.rejects(changed.request('approve',{id:run.id}));
  await assert.rejects(changed.preview({baseId:run.id,feedback:'Tái sử dụng'}));
});

test('AI văn phòng · chỉ giữ năm kết quả, không tự đổi nhà cung cấp khi hết lượt',async()=>{
  const r=await rig();
  for(let i=0;i<6;i++){
    r.flags.result='Kết quả '+i;
    await r.start();
    await r.execute();
  }
  const {runs}=await r.request('detail');
  assert.equal(runs.length,5);
  assert.deepEqual(runs.map((v:OfficeRun)=>v.result),[5,4,3,2,1].map(i=>'Kết quả '+i));
  r.flags.fail=true;
  await r.start();
  await r.execute();
  assert.equal(r.prompts.length,7);
  assert.equal((await r.current()).provider,'antigravity');
  assert.equal((await r.current()).state,'failed');
});
