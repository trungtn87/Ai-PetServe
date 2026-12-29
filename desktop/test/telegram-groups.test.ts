import assert from 'node:assert/strict';
import { mkdtemp, readFile, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { BookStore } from '../src/assistants/book.js';
import { Assistants } from '../src/assistants/service.js';
import { Telegram } from '../src/assistants/telegram.js';
import { plainProtector } from '../src/agent/secrets.js';
import { OfficeStore } from '../src/office/store.js';
import { parseCommandRequest } from '../src/remote/protocol.js';
import { FakePhone } from './phone.js';

async function rig() {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'zdesk-groups-'));
  const protection = { ...plainProtector, kind: 'dpapi' as const };
  const store = new BookStore(path.join(dir, 'assistants'), protection);
  const office = new OfficeStore(path.join(dir, 'office'), plainProtector);
  const [a,b,c] = (await office.view()).projects.map(p => p.id) as [string,string,string];
  const flags = { now: 1_800_000_000_000, failSend: false };
  const calls: any[] = [];
  const service = new Assistants({
    store, jobs: { enqueueDraft: () => assert.fail('Không tự giao báo cáo'), stopDraft: () => {} },
    paired: async () => false, privateMcp: async () => false, now: () => flags.now,
  });
  const bot = new Telegram(service, async (_, method, params) => {
    assert.equal(method, 'sendMessage');
    if (flags.failSend) throw new Error('Mất mạng giả');
    calls.push(params);
    return true;
  }, office);
  await store.update(b => {
    b.settings.enabled = true;
    b.bot = { buttons: [], name: 'demo_bot', token: 'TOKEN-GIA', botId: 11,
      pair: { user: 22, chat: 22, name: 'Chủ máy', check: '000000', owner: 'tg:demo' } };
  });
  let seq = 0;
  const control = (projectId: string, op: string, params = {}) =>
    bot.control('group.' + op, { ...params, projectId }) as Promise<any>;
  const status = (projectId: string) => control(projectId, 'status');
  const update = (chat: number, text: string, extra = {}) => ({
    update_id: ++seq, message: { chat: { id: chat, type: 'supergroup', title: 'Nhóm thử' },
      message_id: seq, from: { id: 22, is_bot: false }, text, date: Math.floor(flags.now / 1000), ...extra },
  });
  const send = (chat: number, text: string, extra = {}) => bot.receive(update(chat, text, extra), 11);
  async function begin(id: string) {
    await control(id,'begin');
    return (await status(id)).link;
  }
  async function bind(id: string, chat: number) {
    const link = await begin(id);
    await send(chat, '/start@DEMO_BOT ' + link.code);
    await control(id, 'confirm', { id: link.id, chat });
    assert.equal((await status(id)).link.group.chat, chat);
  }
  const project = async (key: string) => (await office.view(key)).project!;
  return { office, store, service, flags, protection, a,b,c, bot, calls, send, begin, bind, control, status, project, update };
}

test('Nhóm · chỉ tài khoản riêng đã ghép và PC cùng xác nhận, mã một lần, không ghép trùng', async () => {
  const r = await rig();
  const { a,b,c,control,status,send,begin } = r;
  await assert.rejects(begin(crypto.randomUUID()));
  const l = await begin(a);
  const s = await status(a);
  assert.equal(s.url, 'https://t.me/demo_bot?startgroup=' + l.code);
  assert.ok(s.qr.length > 20 && !JSON.stringify(s).includes('TOKEN-GIA'));
  assert.ok(!JSON.stringify(await status(b)).includes(l.code));
  const cmd = '/ghep@demo_bot ' + l.code;
  await send(-1,cmd,{from:{id:23,is_bot:false}});
  await send(-1,cmd,{forward_origin:{}});
  await send(-1,cmd.replace('demo_bot','other_bot'));
  assert.equal((await status(a)).link.candidate,undefined);
  await send(-1,cmd,{chat:{type:'group',id:-1,title:'Nhóm A'}});
  await send(-2,cmd);
  const pending = await status(a);
  assert.equal(pending.link.candidate.chat,-1);
  assert.equal(pending.url,undefined);
  await send(-1,'/giao An: chưa xác nhận');
  assert.equal((await r.project(a)).tasks.length,0);
  await assert.rejects(control(a,'confirm',{id:l.id,chat:-2}));
  await assert.rejects(control(b,'confirm',{id:l.id,chat:-1}));
  await control(a,'confirm',{id:l.id,chat:-1});
  await assert.rejects(control(a,'unlink',{id:l.id}));
  await assert.rejects(begin(a));
  const other = await begin(b);
  await send(-1,'/ghep '+other.code);
  await assert.rejects(control(b,'confirm',{id:other.id,chat:-1}));
  const expiring = await begin(c);
  await send(-3,'/ghep '+expiring.code);
  r.flags.now += 300001;
  await assert.rejects(control(c,'confirm',{id:expiring.id,chat:-3}));
  assert.equal((await status(c)).link,undefined);
  await begin(c);
  await send(-3,'/ghep '+expiring.code);
  assert.equal((await status(c)).link.candidate,undefined);
});

test('Nhóm · đúng dự án và chủ đề, chọn theo nội dung hoặc tên, việc mơ hồ để trống', async () => {
  const r = await rig();
  const { a,b,c,send,bind,project } = r;
  await bind(a,-1);
  await bind(b,-2);
  await bind(c,-3);
  r.calls.length=0;
  await send(-1,'/giao@demo_bot Viết bài giới thiệu món mới',{is_topic_message:true,message_thread_id:42});
  assert.equal(r.calls[0].message_thread_id,42);
  assert.equal(r.calls[0].chat_id,-1);
  await send(-1,'/giao Linh:Viết bài mới');
  await send(-1,'/giao tong hop thu chi');
  await send(-1,'/giao Ghi lại việc hôm nay');
  await send(-1,'/giao Viết bài và tổng hợp doanh thu');
  await send(-1,'/giao An: không được giao sang dự án khác');
  await send(-2,'/giao Điều phối tài xế cho đơn hàng');
  await send(-2,'/giao An: chỉ nhóm hai');
  await send(-3,'/giao An: chỉ nhóm ba');
  const sea = await project(a), ship = await project(b), home = await project(c);
  assert.deepEqual(sea.tasks.map(t => t.memberId),[...sea.members.map(m => m.id),null,null]);
  assert.equal(sea.tasks[0]?.status,'todo');
  assert.deepEqual(ship.tasks.map(t => t.memberId), [ship.members[0]!.id,ship.members[0]!.id]);
  assert.equal(home.tasks[0]?.memberId,home.members[0]!.id);
  assert.notEqual(home.members[0]!.id,ship.members[0]!.id);
  assert.ok(!JSON.stringify(home).includes('chỉ nhóm hai'));
  assert.ok(!JSON.stringify(r.calls).includes('chỉ nhóm ba'));
  assert.ok(!JSON.stringify(r.calls).includes(sea.context));
  assert.equal(await r.store.read(b=>b.drafts.length),0);
  const reopened = new BookStore(r.store.file,r.protection);
  assert.equal((await reopened.read(b=>b.bot.groups?.length)),3);
  assert.equal((await new OfficeStore(r.office.file,plainProtector).view(a)).project?.tasks.length,5);
});

test('Nhóm · không xử lý hội thoại, tệp, nút riêng, lệnh cũ, tin giả danh hay chuyển tiếp', async () => {
  const r = await rig();
  await r.bind(r.a,-1);
  r.calls.length=0;
  for (const extra of [{ from:{id:23,is_bot:false} }, {from:{id:22,is_bot:true}}, {sender_chat:{}},
    {edit_date:1}, {via_bot:{}}, {forward_origin:{}}, {forward_date:1}, {is_automatic_forward:true},
    {text:undefined,caption:'/giao Viết bài'}, {date:3}, {date:undefined}, {message_id:0}])
    await r.send(-1,'/giao Viết bài',extra);
  for (const text of ['Xin chào','/doi','/viec','/dung B1','/tuyen Anh: nháp','/giao@other_bot Viết bài'])
    await r.send(-1,text);
  await r.send(-2,'/giao Viết bài');
  const event = r.update(-1,'/giao Viết bài');
  await r.bot.receive({update_id:event.update_id,callback_query:{data:'ok',message:event.message,from:event.message.from}},11);
  assert.equal(r.calls.length,0);
  const old = r.update(-1,'/giao Tóm tắt');
  r.flags.now+=601000;
  await r.bot.receive(old,11);
  assert.match(r.calls[0].text,/10 phút/);
  await r.send(-1,'/giao '+'a'.repeat(4001));
  assert.equal((await r.project(r.a)).tasks.length,0);
  for (const op of ['group.begin','group.confirm','group.unlink','group.status']) {
    const payload = new FakePhone().command(op).payload;
    assert.throws(() => parseCommandRequest(JSON.parse(Buffer.from(payload,'base64url').toString())));
  }
});

test('Nhóm · không nhân đôi nếu mất phản hồi, ghi lỗi giữ offset, sửa trên PC không ghi đè',async()=>{
  const r = await rig();
  await r.bind(r.a,-1);
  const event = r.update(-1,'/giao '+ '🍀'.repeat(61));
  const backup = await readFile(r.office.file);
  const before = await r.store.read(b=>b.bot.offset);
  await writeFile(r.office.file,'hỏng');
  await assert.rejects(r.bot.receive(event,11));
  assert.equal(await r.store.read(b=>b.bot.offset),before);
  await writeFile(r.office.file,backup);
  r.flags.failSend=true;
  await assert.rejects(r.bot.receive(event,11),/Mất mạng/);
  r.flags.failSend=false;
  await r.bot.receive(event,11);
  await r.send(-1,event.message.text,{message_id:event.message.message_id});
  const tasks=(await r.project(r.a)).tasks;
  assert.equal(tasks.length,1);
  assert.ok(tasks[0]!.title.length<=80);
  assert.equal(tasks[0]!.detail,'🍀'.repeat(61));
  await assert.rejects(r.office.save({kind:'note',revision:0,projectId:r.a,title:'A',body:'B'}),/đã thay đổi/);
});

test('Nhóm · ngắt từng nhóm, xóa bot khỏi nhóm, ngắt bot riêng và tắt Trợ lý đều thu hồi', async ()=>{
  const r = await rig();
  await r.bind(r.a,-1);
  await r.bind(r.b,-2);
  await r.send(-1,'/giao Viết bài');
  const link = (await r.status(r.a)).link;
  await r.control(r.a,'unlink',{id:link.id});
  await r.send(-1,'/giao Viết bài khác');
  assert.equal((await r.project(r.a)).tasks.length,1);
  await r.send(-2,'/giao Giao đơn');
  const removed = r.update(-2,'');
  await r.bot.receive({update_id:removed.update_id,my_chat_member:{chat:{id:-2},new_chat_member:{user:{id:11},status:'kicked'}}},11);
  assert.equal((await r.status(r.b)).link,undefined);
  await r.send(-2,'/giao Giao đơn nữa');
  assert.equal((await r.project(r.b)).tasks.length,1);
  await r.bind(r.c,-3);
  await r.bot.control('bot.disconnect',{remove:true});
  assert.equal((await r.status(r.c)).link,undefined);
  const again=await rig();
  await again.bind(again.a,-1);
  const settings=await again.service.request('pc','settings');
  await again.service.request('pc','configure',{...settings,enabled:false});
  assert.equal((await again.status(again.a)).link,undefined);
});

test('Nhóm · một vòng lấy tin cho cả nhóm và chat riêng, không tự bật bot',async()=>{
  const r = await rig();
  await r.bind(r.a,-1);
  let polls = 0;
  const receipts: any[] = [];
  const next = r.update(-1,'/giao Viết bài');
  const privateCommand = r.update(-1,'/doi',{ chat:{ type:'private', id:22 } });
  const bot = new Telegram(r.service,async(_,method,params,signal)=>{
    if (method==='sendMessage') { receipts.push(params); return true; }
    assert.equal(method,'getUpdates');
    assert.deepEqual(params.allowed_updates,['message','callback_query','my_chat_member']);
    if (++polls===1) return [next, privateCommand];
    assert.equal(params.offset,privateCommand.update_id+1);
    return new Promise(resolve=>signal.addEventListener('abort',()=>resolve([]),{once:true}));
  },r.office);
  assert.equal(polls,0);
  await bot.start();
  await bot.start();
  try {
    for(let i=0;i<200 && polls<2;i++) await new Promise(resolve=>setTimeout(resolve,10));
    assert.equal(polls,2);
    assert.deepEqual(receipts.map(item=>item.chat_id),[-1,22]);
    assert.equal((await r.project(r.a)).tasks.length,1);
    assert.equal(bot.status,'');
  } finally { await bot.close(); }
});
