/**
 * ============================================================================
 * PetServe Z — Google Drive Hub (Google Apps Script Web App)
 * ============================================================================
 * Khớp 100% với DriveHubService trong Flutter App (Mốc 4 & Mốc 5):
 *   1. action = "add_task"   -> Thêm dòng vào sheet AI_Task_Queue
 *   2. action = "add_memory" -> Thêm dòng vào sheet AI_Memory_Core
 *   3. action = "get_config" -> Trả về config từ AI_Config + chuỗi memoryCore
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
 * ============================================================================
 */

const SECRET_TOKEN = 'DIEN_SECRET_TOKEN_CUA_BAN_VAO_DAY';
const SPREADSHEET_ID = 'DIEN_SPREADSHEET_ID_CUA_BAN_VAO_DAY';

const SHEET_TASK_QUEUE = 'AI_Task_Queue';
const SHEET_MEMORY_CORE = 'AI_Memory_Core';
const SHEET_AI_CONFIG = 'AI_Config';

const SUPPORTED_AI_TARGETS = ['@gemini', '@claude', '@chatgpt'];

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
        return _jsonResponse({ok: true, requestIdSupported: true});
      case 'get_config':
        return _handleGetConfig();
      case 'get_tasks':
        return _handleGetTasks();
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

  return _jsonResponse({
    ok: true,
    requestIdSupported: true,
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
