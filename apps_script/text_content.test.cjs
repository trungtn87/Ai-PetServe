const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

class Sheet {
  constructor(headers) {
    this.rows = [headers];
    this.formulas = new Map();
    this.formats = new Map();
  }
  getMaxColumns() { return 26; }
  getLastRow() { return this.rows.length; }
  getRange(row, col) {
    const key = `${row}:${col}`;
    return {
      setNumberFormat: (format) => this.formats.set(key, format),
      setValues: (values) => {
        values.forEach((valuesRow, offset) => {
          this.rows[row + offset - 1] ??= [];
          valuesRow.forEach((value, index) => {
            this.rows[row + offset - 1][col + index - 1] = value;
            if (typeof value === 'string' && value.startsWith('=')) {
              this.formulas.set(`${row + offset}:${col + index}`, value);
            }
          });
        });
      },
      setRichTextValue: (value) => {
        this.rows[row - 1][col - 1] = value.text;
        this.formulas.delete(key);
      },
    };
  }
  getDataRange() { return { getValues: () => this.rows.map(row => [...row]) }; }
}

function fixture() {
  const sheets = {
    AI_Task_Queue: new Sheet(['Timestamp', 'Target AI', 'Content', 'Status', 'Result']),
    AI_Memory_Core: new Sheet(['Timestamp', 'Content', 'Active']),
    AI_Config: new Sheet(['Key', 'Value']),
  };
  const spreadsheet = { getSheetByName: (name) => sheets[name] };
  const context = vm.createContext({
    SpreadsheetApp: {
      flush() {},
      openById: () => spreadsheet,
      newRichTextValue: () => ({ setText(text) { this.text = text; return this; }, build() { return { text: this.text }; } }),
    },
    LockService: { getScriptLock: () => ({ tryLock: () => true, releaseLock() {} }) },
    Utilities: { getUuid: require('node:crypto').randomUUID, formatDate: (_date, _zone, format) => format === 'yyyy-MM-dd' ? '2026-12-11' : '2026-12-11T18:00:00+07:00' },
    Session: { getScriptTimeZone: () => 'Asia/Ho_Chi_Minh' },
    ContentService: { MimeType: { JSON: 'json' }, createTextOutput: (text) => ({ setMimeType: () => JSON.parse(text) }) },
  });
  vm.runInContext(fs.readFileSync(`${__dirname}/Code.gs`, 'utf8'), context);
  return { context, sheets };
}

test('briefing filters today and completed tasks, sorts priority, limits to five', () => {
  const { context, sheets } = fixture();
  const queue = sheets.AI_Task_Queue.rows;
  queue[0].push('Due Date', 'Priority');
  queue.push(['2026-12-10', '@gemini', 'overdue', 'PENDING', '', '2026-12-10', 1]);
  queue.push(['2026-12-11', '@gemini', 'finished', 'DONE', '', '2026-12-11', 1]);
  for (let i = 8; i >= 1; i--) queue.push(['2026-12-11', '@claude', `task ${i}`, 'PENDING', '', '2026-12-11', i]);
  const result = context._handleGetTasks();
  assert.equal(result.ok, true);
  assert.equal(result.tasks.length, 5);
  assert.deepEqual(Array.from(result.tasks, task => task.title), ['task 1', 'task 2', 'task 3', 'task 4', 'task 5']);
});

test('briefing supports the original five-column task queue', () => {
  const { context, sheets } = fixture();
  sheets.AI_Task_Queue.rows.push(['2026-12-11T07:00:00+07:00', '@gemini', 'today', 'PENDING', '']);
  assert.equal(context._handleGetTasks().tasks[0].title, 'today');
});

for (const content of ['=1+1', '=IMPORTXML("https://example.invalid", "//x")', 'ordinary text']) {
  test(`task and memory content round-trip as text: ${content}`, () => {
    const { context, sheets } = fixture();
    assert.equal(context._handleAddTask({ content, ai: '@claude' }).ok, true);
    assert.equal(context._handleAddMemory({ content }).ok, true);
    assert.equal(sheets.AI_Task_Queue.rows[1][2], content);
    assert.equal(sheets.AI_Memory_Core.rows[1][1], content);
    assert.equal(sheets.AI_Task_Queue.formulas.size, 0);
    assert.equal(sheets.AI_Memory_Core.formulas.size, 0);
    assert.equal(sheets.AI_Task_Queue.formats.get('2:3'), '@');
    assert.equal(sheets.AI_Memory_Core.formats.get('2:2'), '@');
    assert.equal(typeof sheets.AI_Memory_Core.rows[1][2], 'boolean');
    assert.equal(sheets.AI_Memory_Core.rows[1][2], true);
    assert.equal(sheets.AI_Task_Queue.rows[1][1], '@claude');
    assert.equal(sheets.AI_Task_Queue.rows[1][3], 'PENDING');
    assert.equal(context._handleGetConfig().memoryCore, content);
    sheets.AI_Memory_Core.rows[1][2] = false;
    assert.equal(context._handleGetConfig().memoryCore, '');
  });
}

test('one write per request, including interrupted rich-text writes', () => {
  const {context, sheets} = fixture();
  for (const [method, sheet] of [['_handleAddTask', sheets.AI_Task_Queue], ['_handleAddMemory', sheets.AI_Memory_Core]]) {
    const write = requestId => context[method]({content: '=same', requestId});
    const first = write('req-1');
    assert.equal(first.id, 'req-1');
    assert.equal(write('req-1').id, first.id);
    assert.equal(sheet.rows.length, 2);
    const col = sheet.rows[0].indexOf('Content');
    sheet.rows[1][col] = '';
    write('req-1');
    assert.equal(sheet.rows[1][col], '=same');
    write('req-2');
    assert.equal(sheet.rows.length, 3);
    assert.equal(sheet.formulas.size, 0);
  }
});

test('zero priority, missing due date, padded status and stable legacy IDs', () => {
  const {context, sheets} = fixture();
  const rows = sheets.AI_Task_Queue.rows;
  rows[0].push('Due Date', 'Priority');
  rows.push(['2026-12-11', '@gemini', 'a', 'pending', '', '', 0],
            ['2026-12-11', '@gemini', 'b', ' done ', '', '', 1],
            ['2026-12-11', '@gemini', 'c', 'pending', '', '', '']);
  const result = context._handleGetTasks().tasks;
  assert.deepEqual(Array.from(result, t => t.priority), [0, 3]);
  const id = result[0].id;
  [rows[1], rows[2]] = [rows[2], rows[1]];
  assert.equal(context._handleGetTasks().tasks[0].id, id);
});
