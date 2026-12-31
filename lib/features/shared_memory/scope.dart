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

/// Câu hỏi về thu chi hay sức khỏe thì không kèm bộ nhớ chung.
bool isPrivateTopic(String query) {
  final t = foldVietnamese(query);
  return _moneyTopic.hasMatch(t) ||
      _healthTopic.hasMatch(t) ||
      memoryRefusal(query) != null;
}
