import '../chat_log/vietnamese_fold.dart';

// Bản TypeScript: desktop/src/memory/scope.ts. Hai bên chạy chung bộ mẫu
// test/fixtures/shared_memory_vectors.json.

const _amount =
    r'\d[\d.,]*\s*(?:k|nghin|ngan|trieu|tr|ty|dong|vnd|d)';
final _money = RegExp(
  r'\b(?:chi|tieu|mua|tra|nop|thu|nhan|luong|thuong|no|vay|chuyen khoan|so du|tiet kiem)\b.*\b'
  '$_amount'
  r'\b',
);
final _health = RegExp(
  r'\b(?:nhip tim|huyet ap|duong huyet|can nang|nang|calo|ngu|di bo|dap xe)\b.*\d|'
  r'\b\d[\d.,]*\s*(?:buoc|calo|kcal|bpm|mmhg)\b|'
  r'\b(?:nhip tim|huyet ap|duong huyet|buoc chan|giac ngu|ngu it|ngu nhieu)\b',
);
final _moneyTopic = RegExp(
  r'\b(?:thu chi|chi tieu|so du|moneyflow|tieu bao nhieu|chi bao nhieu)\b',
);
final _healthTopic = RegExp(
  r'\b(?:suc khoe|nhip tim|huyet ap|duong huyet|can nang|buoc chan|giac ngu|calo|may buoc|bao nhieu buoc|ngu may|ngu bao nhieu|ngu duoc)\b',
);

/// Lý do một câu không thuộc bộ nhớ chung: số tiền và số đo sức khỏe ở lại
/// phần riêng của chúng.
String? memoryRefusal(String text) {
  final t = foldVietnamese(text);
  if (_money.hasMatch(t)) {
    return 'Khoản tiền thuộc MoneyFlow nên không đưa vào Điều Z nhớ.';
  }
  if (_health.hasMatch(t)) {
    return 'Số đo sức khỏe ở phần Sức khỏe nên không đưa vào Điều Z nhớ.';
  }
  return null;
}

const _label =
    r'(?:mat khau|mat ma|passcode|password|passwd|pass|mk|otp|ma (?:pin|mo|cua|khoa|bao ve|bao mat|xac nhan|xac minh|dang nhap|ghep|so)|pin (?:the|dien thoai|sim)|wifi|cccd|cmnd|can cuoc|ho chieu|stk|so tai khoan|so the|token|api key|khoa api|secret|dang nhap|ultraviewer)';
final _longNumber = RegExp(r'\d(?:[ .-]?\d){5,}');
final _secretHint = RegExp('\\b$_label\\b');
final _secretValue = RegExp('\\b$_label\\b.{0,40}?\\d');

/// Câu nói tới mật khẩu, giấy tờ, số thẻ hoặc có dãy số dài: Z không tự nhớ gì
/// từ câu đó.
bool hintsSecret(String text) =>
    _longNumber.hasMatch(text) || _secretHint.hasMatch(foldVietnamese(text));

/// Câu có vẻ mang cả giá trị bí mật mà bộ lọc che không nhận ra.
bool carriesSecret(String text) =>
    _longNumber.hasMatch(text) || _secretValue.hasMatch(foldVietnamese(text));

/// Câu hỏi về thu chi hay sức khỏe thì không kèm bộ nhớ chung.
bool isPrivateTopic(String query) {
  final t = foldVietnamese(query);
  return _moneyTopic.hasMatch(t) ||
      _healthTopic.hasMatch(t) ||
      memoryRefusal(query) != null;
}
