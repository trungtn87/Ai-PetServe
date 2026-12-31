/**
 * ============================================================================
 * PetServe Z — Google Drive Hub (Google Apps Script Web App)
 * ============================================================================
 * Khớp 100% với DriveHubService trong Flutter App (Mốc 4 & Mốc 5):
 *   1. action = "add_task"   -> Thêm dòng vào sheet AI_Task_Queue
 *   2. action = "add_memory" -> Thêm dòng vào sheet AI_Memory_Core
 *   3. action = "get_config" -> Trả về config từ AI_Config + chuỗi memoryCore
 *      và bộ quy tắc trong thư mục Drive "PetServe Z/rules" (M1)
 *   4. action = "append_chat" -> Ghi tin chat vào "PetServe Z/chats" (M2)
 *   5. action = "delete_chat_session" -> Xóa một phiên chat khỏi "chats" (M2)
 *   6. action = "export_all" -> Trả về quy tắc, mọi tệp chat và 3 sheet để app
 *      chép một lần sang thư mục Google Drive mới (G1). Chỉ đọc, không xóa gì.
 *
 * HƯỚNG DẪN CÀI ĐẶT & DEPLOY:
 *   1. Mở Google Sheet làm Drive Hub, copy ID trên URL (giữa /d/ và /edit)
 *      và dán vào biến SPREADSHEET_ID bên dưới.
 *   2. Tự đặt 1 chuỗi bí mật bất kỳ cho SECRET_TOKEN (khớp với ô Secret Token
 *      trong app PetServe Z -> tab Cài đặt -> Kết nối Google Drive Hub).
 *   3. Dán toàn bộ file này vào Code.gs trong Apps Script (Extensions -> Apps Script).
 *   4. Lưu (Ctrl+S), chọn Deploy -> New deployment (hoặc Manage deployments ->
 *      biểu tượng cây bút Edit -> Version: New version):
 *        - Select type: Web app
 *        - Execute as: Me (tài khoản Google của bạn)
 *        - Who has access: Anyone  <-- BẮT BUỘC để app Android gọi không bị HTML login
 *   5. Copy Web App URL (dạng https://script.google.com/macros/s/.../exec)
 *      dán vào app PetServe Z -> Lưu cấu hình Hub -> bấm "Đồng bộ từ Drive"
 *      hoặc "Test đẩy 1 task mẫu".
 *   6. Từ bản M1 + M2, script cần thêm quyền Google Drive để tạo thư mục
 *      "PetServe Z" trong Drive của bạn. Khi Deploy bản mới, Google sẽ hỏi
 *      quyền này: bấm Review permissions rồi Allow. Script chỉ đọc ghi trong
 *      thư mục "PetServe Z", không đụng tệp khác.
 * ============================================================================
 */

const SECRET_TOKEN = 'DIEN_SECRET_TOKEN_CUA_BAN_VAO_DAY';
const SPREADSHEET_ID = 'DIEN_SPREADSHEET_ID_CUA_BAN_VAO_DAY';

const SHEET_TASK_QUEUE = 'AI_Task_Queue';
const SHEET_MEMORY_CORE = 'AI_Memory_Core';
const SHEET_AI_CONFIG = 'AI_Config';

const SUPPORTED_AI_TARGETS = ['@gemini', '@claude', '@chatgpt'];

// M1 + M2 · Thư mục trên Drive của Owner. Script chỉ đọc ghi bên trong thư mục này.
const DRIVE_FOLDER_NAME = 'PetServe Z';
const DRIVE_FOLDER_PROPERTY = 'PETSERVE_FOLDER_ID';
const DRIVE_SUBFOLDERS = ['rules', 'chats', 'memory', 'summaries'];
const RULE_FILES = ['core.md', 'phone.md', 'desk.md', 'memory.md'];
const RULE_TEMPLATES = {
  'core.md': '<!--\nQuy tắc chung cho Z. Bạn tự sửa tệp này; Z đọc nó trước mỗi lượt trả lời trên điện thoại và trên máy tính.\n'
    + 'Z không tự sửa tệp này. Quy tắc ở đây không bỏ được bước xác nhận, báo thức hay việc giữ kín khóa và mật khẩu.\n'
    + 'Phần nằm giữa hai dấu chú thích này không được gửi cho AI.\n-->\n# Quy tắc chung\n\n- Trả lời bằng tiếng Việt, ngắn gọn.\n',
  'phone.md': '<!--\nQuy tắc riêng cho Mini Chat trên điện thoại. Viết mỗi quy tắc một dòng bắt đầu bằng dấu gạch.\n-->\n# Khi chat trên điện thoại\n',
  'desk.md': '<!--\nQuy tắc riêng khi Z Desk làm việc trên máy tính. Mọi lệnh ghi và lệnh tắt máy vẫn chờ bạn bấm Cho chạy.\n-->\n# Khi làm việc trên máy tính\n',
  'memory.md': '<!--\nĐiều Z được và không được tự nhớ. Viết mỗi điều một dòng bắt đầu bằng dấu gạch, tổng cộng dưới 1.000 ký tự.\nMật khẩu, số tiền và số đo sức khỏe thì Z không bao giờ tự nhớ, dù ở đây viết gì.\n-->\n# Ghi nhớ\n',
};
const CHAT_DEVICES = ['phone'];
const CHAT_ROLES = ['user', 'model'];
const CHAT_ID_PATTERN = /^[a-zA-Z0-9_-]{1,64}$/;
const CHAT_DAY_PATTERN = /^\d{4}-\d{2}-\d{2}$/;
const MAX_CHAT_ENTRIES = 50;
const MAX_CHAT_TEXT = 8000;
const MAX_DELETE_DAYS = 400;

/**
 * Endpoint GET để kiểm tra nhanh trên trình duyệt xem Web App đã hoạt động chưa.
 */
function doGet(e) {
  return _jsonResponse({
    ok: true,
    service: 'PetServe Z Drive Hub',
    message: 'PetServe Z Drive Hub Webhook đang hoạt động.',
  });
}

/**
 * Endpoint POST chính nhận JSON từ DriveHubService trong app Flutter.
 * Payload mẫu:
 *   - {"token": "...", "action": "add_task", "ai": "@gemini", "content": "..."}
 *   - {"token": "...", "action": "add_memory", "content": "..."}
 *   - {"token": "...", "action": "get_config"}
 */
function doPost(e) {
  try {
    if (!e || !e.postData || !e.postData.contents) {
      return _jsonResponse({
        ok: false,
        error: 'Thiếu nội dung JSON trong request body.',
      });
    }

    var body;
    try {
      body = JSON.parse(e.postData.contents);
    } catch (parseErr) {
      return _jsonResponse({
        ok: false,
        error: 'Body không phải JSON hợp lệ: ' + parseErr.message,
      });
    }

    var token = (body.token || '').toString().trim();
    if (!SECRET_TOKEN || SECRET_TOKEN === 'DIEN_SECRET_TOKEN_CUA_BAN_VAO_DAY') {
      return _jsonResponse({
        ok: false,
        error: 'Chưa điền SECRET_TOKEN trong file Code.gs trên Apps Script.',
      });
    }
    if (token !== SECRET_TOKEN) {
      return _jsonResponse({
        ok: false,
        error: 'Unauthorized: Secret Token không khớp.',
      });
    }

    if (!SPREADSHEET_ID || SPREADSHEET_ID === 'DIEN_SPREADSHEET_ID_CUA_BAN_VAO_DAY') {
      return _jsonResponse({
        ok: false,
        error: 'Chưa điền SPREADSHEET_ID trong file Code.gs trên Apps Script.',
      });
    }

    var action = (body.action || '').toString().trim().toLowerCase();
    switch (action) {
      case 'add_task':
        return _handleAddTask(body);
      case 'add_memory':
        return _handleAddMemory(body);
      case 'get_capabilities':
        return _jsonResponse({ok: true, requestIdSupported: true, rules: true, chatLog: true, exportAll: true});
      case 'append_chat':
        return _handleAppendChat(body);
      case 'delete_chat_session':
        return _handleDeleteChatSession(body);
      case 'get_config':
        return _handleGetConfig();
      case 'get_tasks':
        return _handleGetTasks();
      case 'export_all':
        return _jsonResponse(_locked(_exportAll));
      default:
        return _jsonResponse({
          ok: false,
          error: 'Action không được hỗ trợ: "' + action + '".',
        });
    }
  } catch (err) {
    return _jsonResponse({
      ok: false,
      error: 'Lỗi Apps Script: ' + (err && err.message ? err.message : String(err)),
    });
  }
}

// Optional Due Date and Priority columns extend the existing queue without migrating it.
// Without Due Date, the task belongs to the day in its Timestamp column.
function _handleGetTasks() {
  return _withWriteLock(function () {
    var sheet = _ensureTaskQueueSheet(_openSpreadsheet());
    var rows = sheet.getDataRange().getValues();
    var headers = _headersWithId(sheet, rows);
    var idCol = headers.indexOf('requestid');
    var tz = Session.getScriptTimeZone() || 'Asia/Ho_Chi_Minh';
    var today = Utilities.formatDate(new Date(), tz, 'yyyy-MM-dd');
    var tasks = [];
    rows.slice(1).forEach(function (row, index) {
      function field(name) { return row[headers.indexOf(name)]; }
      var title = String(field('content') || '');
      if (!title.trim()) return;
      var raw = field('due date');
      if (raw == null || String(raw).trim() === '') raw = field('timestamp');
      var date = raw instanceof Date ? Utilities.formatDate(raw, tz, 'yyyy-MM-dd') : String(raw || '').trim().slice(0, 10);
      var status = String(field('status') || '').trim().toUpperCase();
      if (date !== today || ['DONE', 'COMPLETED', 'CANCELLED'].indexOf(status) >= 0) return;
      var priority = field('priority');
      priority = priority != null && String(priority).trim() !== '' && Number.isFinite(Number(priority)) ? Number(priority) : 3;
      var id = row[idCol] || Utilities.getUuid();
      if (!row[idCol]) sheet.getRange(index + 2, idCol + 1).setValues([[id]]);
      tasks.push({id: id, title: title, status: status, ai: field('target ai'), date: date, priority: priority});
    });
    tasks.sort(function (a, b) { return a.priority - b.priority; });
    return {ok: true, tasks: tasks.slice(0, 5)};
  });
}

function _withWriteLock(operation) {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(10000)) return _jsonResponse({ok: false, error: 'Hub đang bận.'});
  try { return _jsonResponse(operation()); }
  finally { try { SpreadsheetApp.flush(); } finally { lock.releaseLock(); } }
}

function _headersWithId(sheet, rows) {
  var headers = rows[0].map(function (name) { return String(name).trim().toLowerCase(); });
  if (headers.indexOf('requestid') < 0) {
    if (headers.length >= sheet.getMaxColumns()) sheet.insertColumnAfter(headers.length);
    sheet.getRange(1, headers.length + 1).setValues([['requestId']]);
    headers.push('requestid');
  }
  return headers;
}

function _handleAddTask(body) { return _storeEntry(body, true); }
function _handleAddMemory(body) { return _storeEntry(body, false); }

function _storeEntry(body, task) {
  var content = String(body.content || '').trim();
  var id = body.requestId == null ? Utilities.getUuid() : String(body.requestId);
  if (!content || !/^[a-zA-Z0-9_-]{1,120}$/.test(id))
    return _jsonResponse({ok: false, error: 'Nội dung hoặc mã yêu cầu không hợp lệ.'});
  return _withWriteLock(function () {
    var sheet = (task ? _ensureTaskQueueSheet : _ensureMemoryCoreSheet)(_openSpreadsheet());
    var rows = sheet.getDataRange().getValues();
    var headers = _headersWithId(sheet, rows);
    var idCol = headers.indexOf('requestid');
    var contentCol = headers.indexOf('content');
    if (contentCol < 0) throw Error('Thiếu cột Content.');
    var index = rows.findIndex(function (row, i) { return i > 0 && row[idCol] === id; });
    if (index < 0) {
      index = rows.length;
      var fields = {requestid: id, timestamp: Utilities.formatDate(new Date(), Session.getScriptTimeZone(), "yyyy-MM-dd'T'HH:mm:ssXXX"),
        'target ai': _normalizeAiTarget(body.ai), status: 'PENDING', active: true};
      var values = headers.map(function (h) { return Object.prototype.hasOwnProperty.call(fields, h) ? fields[h] : ''; });
      sheet.getRange(index + 1, idCol + 1).setNumberFormat('@');
      sheet.getRange(index + 1, 1, 1, values.length).setValues([values]);
    } else if (rows[index][contentCol] && rows[index][contentCol] !== content) {
      return {ok: false, error: 'Mã yêu cầu đã dùng cho nội dung khác.'};
    }
    if (!rows[index] || !rows[index][contentCol]) {
      var cell = sheet.getRange(index + 1, contentCol + 1);
      cell.setNumberFormat('@');
      cell.setRichTextValue(SpreadsheetApp.newRichTextValue().setText(content).build());
    }
    return {ok: true, id: id, requestId: id};
  });
}

function _handleGetConfig() {
  var ss = _openSpreadsheet();
  var configSheet = _ensureAiConfigSheet(ss);
  var memorySheet = _ensureMemoryCoreSheet(ss);

  var configMap = {};
  var cfgValues = configSheet.getDataRange().getValues();
  for (var i = 1; i < cfgValues.length; i++) {
    var rawKey = (cfgValues[i][0] || '').toString().trim();
    var rawVal = (cfgValues[i][1] || '').toString().trim();
    if (!rawKey) continue;
    configMap[_canonicalConfigKey(rawKey)] = rawVal;
  }

  var memoryLines = [];
  var memValues = memorySheet.getDataRange().getValues();
  for (var j = 1; j < memValues.length; j++) {
    var memContent = (memValues[j][1] || '').toString().trim();
    if (!memContent) continue;
    var activeCell = memValues[j][2];
    if (_isMemoryActive(activeCell)) {
      memoryLines.push(memContent);
    }
  }

  var rules = null;
  var rulesError = null;
  try {
    rules = _locked(_readRules);
  } catch (rulesErr) {
    rulesError = 'Chưa đọc được thư mục quy tắc trên Drive: ' + (rulesErr && rulesErr.message ? rulesErr.message : String(rulesErr));
  }

  return _jsonResponse({
    ok: true,
    requestIdSupported: true,
    rules: rules,
    rulesError: rulesError,
    config: {
      primaryModel: configMap.primaryModel || '',
      fallbackModel: configMap.fallbackModel || '',
      systemPrompt: configMap.systemPrompt || '',
      quickChips: configMap.quickChips || '',
    },
    memoryCore: memoryLines.join('\n'),
    message: 'Đồng bộ thành công ' + memoryLines.length + ' ghi nhớ từ Drive.',
  });
}

// ---------------------------------------------------------------------------
// M1 · Thư mục PetServe Z và bộ quy tắc
// ---------------------------------------------------------------------------

/** Runs [operation] under the script lock and returns its value. */
function _locked(operation) {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(10000)) throw Error('Hub đang bận.');
  try { return operation(); }
  finally { lock.releaseLock(); }
}

function _savedRootFolder() {
  var id = PropertiesService.getScriptProperties().getProperty(DRIVE_FOLDER_PROPERTY);
  if (id) {
    try {
      var saved = DriveApp.getFolderById(id);
      if (!saved.isTrashed()) return saved;
    } catch (missing) {}
  }
  return null;
}

function _rootFolder() {
  var saved = _savedRootFolder();
  if (saved) return saved;
  var root = DriveApp.getRootFolder();
  var found = root.getFoldersByName(DRIVE_FOLDER_NAME);
  var folder = found.hasNext() ? found.next() : root.createFolder(DRIVE_FOLDER_NAME);
  PropertiesService.getScriptProperties().setProperty(DRIVE_FOLDER_PROPERTY, folder.getId());
  return folder;
}

function _childFolder(parent, name) {
  var found = parent.getFoldersByName(name);
  return found.hasNext() ? found.next() : parent.createFolder(name);
}

function _childFile(folder, name) {
  var found = folder.getFilesByName(name);
  while (found.hasNext()) {
    var file = found.next();
    if (!file.isTrashed()) return file;
  }
  return null;
}

/** Creates the folder tree and the rule templates that are missing. Call under the lock. */
function _ensureTree() {
  var root = _rootFolder();
  DRIVE_SUBFOLDERS.forEach(function (name) { _childFolder(root, name); });
  var rules = _childFolder(root, 'rules');
  RULE_FILES.forEach(function (name) {
    if (!_childFile(rules, name)) rules.createFile(name, RULE_TEMPLATES[name], MimeType.PLAIN_TEXT);
  });
  return root;
}

/** Reads every rule file. The app decides which files it uses and how much. */
function _readRules() {
  return _readRuleFiles(_childFolder(_ensureTree(), 'rules'));
}

function _readRuleFiles(rules) {
  var result = [];
  RULE_FILES.forEach(function (name) {
    var file = _childFile(rules, name);
    if (file) result.push({
      name: name,
      text: file.getBlob().getDataAsString('UTF-8'),
      updatedAt: file.getLastUpdated().getTime(),
    });
  });
  return result;
}

// ---------------------------------------------------------------------------
// M2 · Nhật ký chat: chats/<yyyy-MM>/<thiết bị>-<yyyy-MM-dd>.jsonl
// ---------------------------------------------------------------------------

function _handleAppendChat(body) {
  var device = String(body.device || '');
  var requestId = String(body.requestId || '');
  var entries = Array.isArray(body.entries) ? body.entries : null;
  if (CHAT_DEVICES.indexOf(device) < 0 || !CHAT_ID_PATTERN.test(requestId))
    return _jsonResponse({ok: false, error: 'Thiết bị hoặc mã yêu cầu không hợp lệ.'});
  if (!entries || entries.length === 0 || entries.length > MAX_CHAT_ENTRIES)
    return _jsonResponse({ok: false, error: 'Mỗi lần gửi từ 1 đến ' + MAX_CHAT_ENTRIES + ' tin.'});
  var clean = [];
  for (var i = 0; i < entries.length; i++) {
    var entry = _cleanChatEntry(entries[i]);
    if (!entry) return _jsonResponse({ok: false, error: 'Tin chat thứ ' + (i + 1) + ' không hợp lệ.'});
    clean.push(entry);
  }
  return _withWriteLock(function () {
    var chats = _childFolder(_ensureTree(), 'chats');
    var byDay = {};
    clean.forEach(function (entry) { (byDay[entry.day] = byDay[entry.day] || []).push(entry); });
    var stored = 0;
    var skipped = 0;
    Object.keys(byDay).sort().forEach(function (day) {
      var month = _childFolder(chats, day.slice(0, 7));
      var name = device + '-' + day + '.jsonl';
      var file = _childFile(month, name);
      var existing = file ? file.getBlob().getDataAsString('UTF-8') : '';
      var seen = {};
      _chatLines(existing).forEach(function (line) { if (line.id) seen[line.id] = true; });
      var lines = [];
      byDay[day].forEach(function (entry) {
        if (seen[entry.id]) { skipped++; return; }
        seen[entry.id] = true;
        lines.push(JSON.stringify({id: entry.id, session: entry.session, role: entry.role, text: entry.text, model: entry.model, at: entry.at}));
      });
      if (!lines.length) return;
      var content = existing + (existing && existing.slice(-1) !== '\n' ? '\n' : '') + lines.join('\n') + '\n';
      if (file) file.setContent(content);
      else month.createFile(name, content, MimeType.PLAIN_TEXT);
      stored += lines.length;
    });
    return {ok: true, requestId: requestId, stored: stored, skipped: skipped};
  });
}

function _handleDeleteChatSession(body) {
  var device = String(body.device || '');
  var requestId = String(body.requestId || '');
  var session = String(body.session || '');
  var days = Array.isArray(body.days) ? body.days.map(String) : null;
  if (CHAT_DEVICES.indexOf(device) < 0 || !CHAT_ID_PATTERN.test(requestId) || !CHAT_ID_PATTERN.test(session))
    return _jsonResponse({ok: false, error: 'Thiết bị, phiên hoặc mã yêu cầu không hợp lệ.'});
  if (!days || days.length === 0 || days.length > MAX_DELETE_DAYS || days.some(function (d) { return !CHAT_DAY_PATTERN.test(d); }))
    return _jsonResponse({ok: false, error: 'Danh sách ngày không hợp lệ.'});
  return _withWriteLock(function () {
    var chats = _childFolder(_ensureTree(), 'chats');
    var removed = 0;
    days.forEach(function (day) {
      var months = chats.getFoldersByName(day.slice(0, 7));
      if (!months.hasNext()) return;
      var file = _childFile(months.next(), device + '-' + day + '.jsonl');
      if (!file) return;
      var raw = file.getBlob().getDataAsString('UTF-8');
      var kept = [];
      var dropped = 0;
      raw.split('\n').forEach(function (text) {
        if (!text.trim()) return;
        var parsed = _parseChatLine(text);
        if (parsed && parsed.session === session) { dropped++; return; }
        kept.push(text);
      });
      if (!dropped) return;
      removed += dropped;
      if (!kept.length) file.setTrashed(true);
      else file.setContent(kept.join('\n') + '\n');
    });
    return {ok: true, requestId: requestId, removed: removed};
  });
}

// ---------------------------------------------------------------------------
// G1 · Xuất toàn bộ dữ liệu cũ để app chép sang Google Drive API
// ---------------------------------------------------------------------------

/** Chỉ đọc. Gọi dưới khóa. */
function _exportAll() {
  function findFolder(parent, name) {
    if (!parent) return null;
    var found = parent.getFoldersByName(name);
    while (found.hasNext()) {
      var folder = found.next();
      if (!folder.isTrashed()) return folder;
    }
    return null;
  }
  var root = _savedRootFolder() || findFolder(DriveApp.getRootFolder(), DRIVE_FOLDER_NAME);
  var rules = findFolder(root, 'rules');
  var chats = [];
  var chatFolder = findFolder(root, 'chats');
  var months = chatFolder && chatFolder.getFolders();
  while (months && months.hasNext()) {
    var month = months.next();
    if (month.isTrashed()) continue;
    var files = month.getFiles();
    while (files.hasNext()) {
      var file = files.next();
      if (file.isTrashed() || !/\.jsonl$/.test(file.getName())) continue;
      chats.push({name: month.getName() + '/' + file.getName(), text: file.getBlob().getDataAsString('UTF-8')});
    }
  }
  var ss = _openSpreadsheet();
  var tz = Session.getScriptTimeZone();
  function values(name) {
    var sheet = ss.getSheetByName(name);
    if (!sheet || sheet.getLastRow() === 0) return [];
    return sheet.getDataRange().getValues().map(function (row) {
      return row.map(function (cell) {
        return cell instanceof Date ? Utilities.formatDate(cell, tz, "yyyy-MM-dd'T'HH:mm:ssXXX") : cell;
      });
    });
  }
  return {
    ok: true,
    rules: rules ? _readRuleFiles(rules) : [],
    chats: chats,
    sheets: {
      taskQueue: values(SHEET_TASK_QUEUE),
      memoryCore: values(SHEET_MEMORY_CORE),
      aiConfig: values(SHEET_AI_CONFIG),
    },
  };
}

function _cleanChatEntry(raw) {
  if (!raw || typeof raw !== 'object') return null;
  var id = String(raw.id || '');
  var session = String(raw.session || '');
  var role = String(raw.role || '');
  var day = String(raw.day || '');
  var text = raw.text;
  var at = Number(raw.at);
  if (!CHAT_ID_PATTERN.test(id) || !CHAT_ID_PATTERN.test(session) || CHAT_ROLES.indexOf(role) < 0) return null;
  if (!CHAT_DAY_PATTERN.test(day) || typeof text !== 'string' || text.length > MAX_CHAT_TEXT || !Number.isFinite(at)) return null;
  var model = raw.model == null ? null : String(raw.model).slice(0, 80);
  return {id: id, session: session, role: role, day: day, text: text, model: model, at: at};
}

function _parseChatLine(text) {
  try {
    var parsed = JSON.parse(text);
    return parsed && typeof parsed === 'object' ? parsed : null;
  } catch (bad) {
    return null;
  }
}

function _chatLines(content) {
  return content.split('\n').map(function (text) { return text.trim() ? _parseChatLine(text) || {} : null; })
    .filter(function (line) { return line; });
}

function _openSpreadsheet() {
  return SpreadsheetApp.openById(SPREADSHEET_ID);
}

function _ensureTaskQueueSheet(ss) {
  var sheet = ss.getSheetByName(SHEET_TASK_QUEUE);
  if (!sheet) {
    sheet = ss.insertSheet(SHEET_TASK_QUEUE);
  }
  if (sheet.getLastRow() === 0) {
    sheet.appendRow(['Timestamp', 'Target AI', 'Content', 'Status', 'Result']);
    sheet.getRange(1, 1, 1, 5).setFontWeight('bold');
    sheet.setFrozenRows(1);
  }
  return sheet;
}

function _ensureMemoryCoreSheet(ss) {
  var sheet = ss.getSheetByName(SHEET_MEMORY_CORE);
  if (!sheet) {
    sheet = ss.insertSheet(SHEET_MEMORY_CORE);
  }
  if (sheet.getLastRow() === 0) {
    sheet.appendRow(['Timestamp', 'Content', 'Active']);
    sheet.getRange(1, 1, 1, 3).setFontWeight('bold');
    sheet.setFrozenRows(1);
  }
  return sheet;
}

function _ensureAiConfigSheet(ss) {
  var sheet = ss.getSheetByName(SHEET_AI_CONFIG);
  if (!sheet) {
    sheet = ss.insertSheet(SHEET_AI_CONFIG);
  }
  if (sheet.getLastRow() === 0) {
    sheet.appendRow(['Key', 'Value']);
    sheet.getRange(1, 1, 1, 2).setFontWeight('bold');
    sheet.setFrozenRows(1);
    sheet.appendRow(['primaryModel', 'gemini-3.6-flash']);
    sheet.appendRow(['fallbackModel', 'gemini-3.5-flash-lite']);
    sheet.appendRow([
      'systemPrompt',
      'Bạn là Z, trợ lý AI cá nhân trên điện thoại. Luôn xưng là Z và trả lời bằng tiếng Việt tự nhiên, ngắn gọn trong 2–4 câu, đi thẳng vào trọng tâm, thực tế và giữ nét vui vẻ nhẹ nhàng.',
    ]);
    sheet.appendRow([
      'quickChips',
      'Giao @gemini:, Nhớ giúp mình:, Dịch nhanh:, Tóm tắt:',
    ]);
  }
  return sheet;
}

function _canonicalConfigKey(rawKey) {
  switch (rawKey.toLowerCase()) {
    case 'primarymodel':
    case 'primary_model':
      return 'primaryModel';
    case 'fallbackmodel':
    case 'fallback_model':
      return 'fallbackModel';
    case 'systemprompt':
    case 'system_prompt':
      return 'systemPrompt';
    case 'quickchips':
    case 'quick_chips':
      return 'quickChips';
    default:
      return rawKey;
  }
}

function _isMemoryActive(cellValue) {
  if (cellValue === '' || cellValue === null || cellValue === undefined) {
    return true; // Mặc định kích hoạt nếu cột Active để trống
  }
  if (typeof cellValue === 'boolean') {
    return cellValue;
  }
  var normalized = cellValue.toString().trim().toLowerCase();
  return normalized !== 'false' && normalized !== '0' && normalized !== 'no';
}

function _normalizeAiTarget(raw) {
  var trimmed = (raw || '').toString().trim().toLowerCase();
  if (!trimmed) return '@gemini';
  var normalized = trimmed.indexOf('@') === 0 ? trimmed : '@' + trimmed;
  return SUPPORTED_AI_TARGETS.indexOf(normalized) !== -1 ? normalized : '@gemini';
}

function _jsonResponse(payload) {
  return ContentService.createTextOutput(JSON.stringify(payload)).setMimeType(
    ContentService.MimeType.JSON
  );
}
