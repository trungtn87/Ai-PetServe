// M1 + M2 · Drive folder, rules and chat log, run against a fake DriveApp.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

class Iter {
  constructor(items) { this.items = [...items]; }
  hasNext() { return this.items.length > 0; }
  next() { return this.items.shift(); }
}

let ids = 0;
class FakeFile {
  constructor(name, content) { this.id = `f${++ids}`; this.name = name; this.content = content; this.trashed = false; this.updated = 1000 + ids; }
  getBlob() { return { getDataAsString: () => this.content }; }
  setContent(content) { this.content = content; this.updated++; return this; }
  setTrashed(value) { this.trashed = value; }
  isTrashed() { return this.trashed; }
  getLastUpdated() { return { getTime: () => this.updated }; }
  getId() { return this.id; }
  getName() { return this.name; }
}
class FakeFolder {
  constructor(name) { this.id = `d${++ids}`; this.name = name; this.folders = []; this.files = []; this.trashed = false; }
  getFoldersByName(name) { return new Iter(this.folders.filter(f => f.name === name)); }
  getFilesByName(name) { return new Iter(this.files.filter(f => f.name === name)); }
  createFolder(name) { const f = new FakeFolder(name); this.folders.push(f); return f; }
  createFile(name, content) { const f = new FakeFile(name, content); this.files.push(f); return f; }
  getFolders() { return new Iter(this.folders); }
  getFiles() { return new Iter(this.files); }
  getName() { return this.name; }
  isTrashed() { return this.trashed; }
  getId() { return this.id; }
  child(...path) { return path.reduce((dir, name) => dir.folders.find(f => f.name === name), this); }
  file(...path) { const name = path.pop(); return this.child(...path).files.find(f => f.name === name && !f.trashed); }
}

function fixture({ driveFails = false } = {}) {
  const root = new FakeFolder('My Drive');
  const props = new Map();
  const sheets = {};
  const sheet = (headers) => ({ rows: [headers], getLastRow() { return this.rows.length; }, getDataRange() { return { getValues: () => this.rows.map(r => [...r]) }; } });
  sheets.AI_Memory_Core = sheet(['Timestamp', 'Content', 'Active']);
  sheets.AI_Config = sheet(['Key', 'Value']);
  sheets.AI_Task_Queue = sheet(['Timestamp', 'Target AI', 'Content', 'Status', 'Result']);
  const context = vm.createContext({
    SpreadsheetApp: { flush() {}, openById: () => ({ getSheetByName: (n) => sheets[n] }) },
    LockService: { getScriptLock: () => ({ tryLock: () => true, releaseLock() {} }) },
    Utilities: { getUuid: () => 'uuid', formatDate: () => '2026-12-15' },
    Session: { getScriptTimeZone: () => 'Asia/Ho_Chi_Minh' },
    ContentService: { MimeType: { JSON: 'json' }, createTextOutput: (text) => ({ setMimeType: () => JSON.parse(text) }) },
    PropertiesService: { getScriptProperties: () => ({ getProperty: k => props.get(k) ?? null, setProperty: (k, v) => props.set(k, v) }) },
    DriveApp: {
      getRootFolder: () => { if (driveFails) throw Error('Chưa cấp quyền Drive'); return root; },
      getFolderById: (id) => { const find = (dir) => dir.id === id ? dir : dir.folders.map(find).find(Boolean); const f = find(root); if (!f) throw Error('missing'); return f; },
    },
    MimeType: { PLAIN_TEXT: 'text/plain' },
  });
  const source = fs.readFileSync(`${__dirname}/Code.gs`, 'utf8')
    .replace('DIEN_SECRET_TOKEN_CUA_BAN_VAO_DAY', 'fake-token')
    .replace('DIEN_SPREADSHEET_ID_CUA_BAN_VAO_DAY', 'fake-sheet');
  vm.runInContext(source, context);
  const exportAll = () => context.doPost({
    postData: { contents: JSON.stringify({ token: 'fake-token', action: 'export_all' }) },
  });
  return { context, root, props, sheets, exportAll };
}

const entry = (id, extra = {}) => ({ id, session: 's1', role: 'user', day: '2026-12-15', text: `tin ${id}`, at: 1, ...extra });
const lines = (file) => file.content.trim().split('\n').map(JSON.parse);

test('get_config creates the PetServe Z tree with rule templates once', () => {
  const { context, root } = fixture();
  const first = context._handleGetConfig();
  assert.equal(first.ok, true);
  assert.equal(first.rulesError, null);
  assert.deepEqual(Array.from(first.rules, r => r.name), ['core.md', 'phone.md', 'desk.md', 'memory.md']);
  assert.match(first.rules[0].text, /# Quy tắc chung/);
  const folder = root.child('PetServe Z');
  assert.deepEqual(folder.folders.map(f => f.name), ['rules', 'chats', 'memory', 'summaries']);
  root.file('PetServe Z', 'rules', 'core.md').setContent('- Xưng mình.');
  const second = context._handleGetConfig();
  assert.equal(second.rules[0].text, '- Xưng mình.');
  assert.equal(root.folders.length, 1);
  assert.equal(folder.child('rules').files.length, 4);
});

test('get_config still answers when Drive is not authorised', () => {
  const { context } = fixture({ driveFails: true });
  const result = context._handleGetConfig();
  assert.equal(result.ok, true);
  assert.equal(result.rules, null);
  assert.match(result.rulesError, /Chưa cấp quyền Drive/);
});

test('append_chat writes one JSONL line per new id and skips repeats', () => {
  const { context, root } = fixture();
  const first = context._handleAppendChat({ device: 'phone', requestId: 'b1', entries: [entry('a'), entry('b'), entry('c', { day: '2026-12-16' })] });
  assert.deepEqual({ ...first }, { ok: true, requestId: 'b1', stored: 3, skipped: 0 });
  const again = context._handleAppendChat({ device: 'phone', requestId: 'b2', entries: [entry('b'), entry('d')] });
  assert.equal(again.stored, 1);
  assert.equal(again.skipped, 1);
  const day15 = root.file('PetServe Z', 'chats', '2026-12', 'phone-2026-12-15.jsonl');
  assert.deepEqual(lines(day15).map(l => l.id), ['a', 'b', 'd']);
  assert.equal(lines(root.file('PetServe Z', 'chats', '2026-12', 'phone-2026-12-16.jsonl'))[0].text, 'tin c');
  assert.equal('day' in lines(day15)[0], false);
});

test('append_chat rejects bad devices, ids, roles and batch sizes', () => {
  const { context, root } = fixture();
  const bad = [
    { device: 'desk', requestId: 'r', entries: [entry('a')] },
    { device: 'phone', requestId: 'r/../x', entries: [entry('a')] },
    { device: 'phone', requestId: 'r', entries: [] },
    { device: 'phone', requestId: 'r', entries: Array.from({ length: 51 }, (_, i) => entry(`e${i}`)) },
    { device: 'phone', requestId: 'r', entries: [entry('a', { role: 'system' })] },
    { device: 'phone', requestId: 'r', entries: [entry('a', { day: '../../x' })] },
    { device: 'phone', requestId: 'r', entries: [entry('a', { session: 'a b' })] },
    { device: 'phone', requestId: 'r', entries: [entry('a', { text: 'x'.repeat(8001) })] },
  ];
  for (const body of bad) assert.equal(context._handleAppendChat(body).ok, false, JSON.stringify(body).slice(0, 80));
  assert.equal(root.folders.length, 0);
});

test('delete_chat_session removes only that session and trashes empty days', () => {
  const { context, root } = fixture();
  context._handleAppendChat({ device: 'phone', requestId: 'b1', entries: [
    entry('a'), entry('b', { session: 's2' }), entry('c', { day: '2026-12-16' }),
  ] });
  const result = context._handleDeleteChatSession({ device: 'phone', requestId: 'd1', session: 's1', days: ['2026-12-15', '2026-12-16', '2026-11-01'] });
  assert.deepEqual({ ...result }, { ok: true, requestId: 'd1', removed: 2 });
  assert.deepEqual(lines(root.file('PetServe Z', 'chats', '2026-12', 'phone-2026-12-15.jsonl')).map(l => l.id), ['b']);
  assert.equal(root.file('PetServe Z', 'chats', '2026-12', 'phone-2026-12-16.jsonl'), undefined);
  assert.equal(context._handleDeleteChatSession({ device: 'phone', requestId: 'd2', session: 's1', days: [] }).ok, false);
  assert.equal(context._handleDeleteChatSession({ device: 'phone', requestId: 'd2', session: 's1', days: ['2026-12'] }).ok, false);
});

test('a trashed PetServe Z folder is replaced rather than written into', () => {
  const { context, root } = fixture();
  context._handleGetConfig();
  root.folders[0].trashed = true;
  root.folders[0].name = 'PetServe Z (cũ)';
  context._handleAppendChat({ device: 'phone', requestId: 'b1', entries: [entry('a')] });
  assert.equal(root.folders.length, 2);
  assert.ok(root.file('PetServe Z', 'chats', '2026-12', 'phone-2026-12-15.jsonl'));
});

test('export_all leaves an empty Drive and spreadsheet untouched', () => {
  const { context, root, props, exportAll } = fixture();
  const writes = [];
  const reject = name => () => { writes.push(name); throw Error(name); };
  root.createFolder = reject('createFolder');
  root.createFile = reject('createFile');
  context.SpreadsheetApp.openById = () => ({
    getSheetByName: () => null,
    insertSheet: reject('insertSheet'),
  });
  const result = exportAll();
  assert.deepEqual(writes, []);
  assert.equal(props.size, 0);
  assert.deepEqual(result, {
    ok: true, rules: [], chats: [],
    sheets: { taskQueue: [], memoryCore: [], aiConfig: [] },
  });
});

test('export_all finds the folder by name without saving its ID or creating missing folders', () => {
  const { root, props, exportAll } = fixture();
  const folder = root.createFolder('PetServe Z');
  folder.createFolder('chats').createFolder('2026-12').createFile('day.jsonl', '{}');
  const result = exportAll();
  assert.equal(result.ok, true, result.error);
  assert.deepEqual(result.chats, [{ name: '2026-12/day.jsonl', text: '{}' }]);
  assert.deepEqual(result.rules, []);
  assert.equal(props.size, 0);
  assert.deepEqual(folder.folders.map(f => f.name), ['chats']);
});

test('export_all keeps Vietnam midnight and skips missing files and blank sheets', () => {
  const { context, root, sheets, props, exportAll } = fixture();
  const folder = root.createFolder('PetServe Z (cũ)');
  props.set('PETSERVE_FOLDER_ID', folder.id);
  const rules = folder.createFolder('rules');
  rules.createFile('core.md', 'Quy tắc cũ');
  sheets.AI_Config.rows = [];
  delete sheets.AI_Memory_Core;
  const midnight = vm.runInContext("new Date('2026-12-14T17:00:00.000Z')", context);
  sheets.AI_Task_Queue.rows = [['Due Date'], [midnight]];
  context.Utilities.formatDate = (cell, tz, pattern) => {
    assert.equal(cell, midnight);
    assert.equal(tz, 'Asia/Ho_Chi_Minh');
    assert.equal(pattern, "yyyy-MM-dd'T'HH:mm:ssXXX");
    return '2026-12-15T00:00:00+07:00';
  };
  const result = exportAll();
  assert.equal(result.ok, true, result.error);
  assert.deepEqual(result.sheets.taskQueue, [['Due Date'], ['2026-12-15T00:00:00+07:00']]);
  assert.deepEqual(result.sheets.memoryCore, []);
  assert.deepEqual(result.sheets.aiConfig, []);
  assert.deepEqual(result.rules.map(r => r.name), ['core.md']);
  assert.deepEqual(result.chats, []);
  assert.equal(folder.folders.length, 1);
  assert.equal(rules.files.length, 1);
});

test('export_all returns rules, chat files and sheet rows without changing them', () => {
  const { context, root } = fixture();
  context._handleAppendChat({ device: 'phone', requestId: 'r1', entries: [entry('a'), entry('b', { session: 's2' })] });
  const out = context._exportAll();
  assert.equal(out.ok, true);
  assert.deepEqual(Array.from(out.rules, r => r.name), ['core.md', 'phone.md', 'desk.md', 'memory.md']);
  assert.equal(out.chats.length, 1);
  assert.equal(out.chats[0].name, '2026-12/phone-2026-12-15.jsonl');
  assert.equal(out.chats[0].text.trim().split('\n').length, 2);
  assert.deepEqual(Array.from(out.sheets.taskQueue[0]), ['Timestamp', 'Target AI', 'Content', 'Status', 'Result']);
  assert.equal(out.sheets.memoryCore.length, 1);
  assert.equal(root.file('PetServe Z', 'chats', '2026-12', 'phone-2026-12-15.jsonl').trashed, false);
});
