import '../chat_log/vietnamese_fold.dart';
import '../memory/models/chat_message.dart';

enum HealthPart { steps, sleep, rides }

const healthPrefix = 'Sức khỏe:';
const _window = Duration(minutes: 10);

class HealthQuestion {
  const HealthQuestion(this.parts, [this.history = const []]);
  final Set<HealthPart> parts;
  final List<ChatMessage> history;
}

// Validate the spelling before folding for matching. A word without accents
// may be dictation, but a different accented word (e.g. ảnh) is not "anh".
final _vocabulary =
    '''
mình tôi anh em z ơi ạ à ah nhé nha giúp xem cho của
hôm nay này qua đêm sáng tối tuần tháng ngày trước rồi dạo gần đây bữa đó trong vừa mới
ngủ giấc giờ đi bộ bước chân số đạp xe chuyến km cây tổng quãng đường sức khỏe khoẻ vận động mục tiêu đạt trung bình thời lượng liệu lần
bao nhiêu lâu xa mấy thế nào như sao ra có không đủ chưa ít hơn kém tốt ổn ngon đều thay đổi với được
nhận xét phân tích chi tiết đánh giá thống kê báo cáo tình hình kết quả kiểm tra sánh tóm tắt nhất
và hay là thì lúc tiếng phút cũng nên thêm lười cần làm gì mỗi một kì kỳ luôn vẫn
còn vậy vì tại lại tăng giảm cao thấp thiếu nhiều so khoảng quá nhỉ
'''
        .trim()
        .split(RegExp(r'\s+'))
        .toSet();
final _plainVocabulary = _vocabulary.map(foldVietnamese).toSet();
final _separator = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
final _number = RegExp(r'^\d+$');
final _prefix = RegExp(r'^(?:sức\s+kh(?:oẻ|ỏe)|suc\s+khoe)\s*:');

String _words(String input) =>
    input.toLowerCase().replaceAll(_separator, ' ').trim();

bool _allowed(String original, String words) {
  // Choose one spelling mode for the sentence. "con" must not mean
  // "còn" inside a sentence with accents.
  final plain = original == words;
  final vocabulary = plain ? _plainVocabulary : _vocabulary;
  final tokens = original.split(' ');
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    if (_number.hasMatch(token)) {
      if (i + 1 == tokens.length ||
          !_units.contains(foldVietnamese(tokens[i + 1]))) {
        return false;
      }
    } else if (!vocabulary.contains(token)) {
      return false;
    }
  }
  // Only allow ambiguous fragments in their metric phrases. In particular,
  // chi and tiêu on their own belong to the ordinary MoneyFlow routing.
  final rest = words
      .replaceAll(RegExp(r'\b(chi tiet|muc tieu|gan day|thoi luong)\b'), '')
      .replaceFirst(RegExp(r'^((?:the|vay) )?con '), '');
  if (_contains(rest, 'chi|tiet|tieu|day|con|thoi|luong')) return false;
  // With no accents, "con minh" could refer to someone else's data.
  return !plain ||
      !RegExp(r'^(?:(?:the|vay) )?con (minh|toi|anh|em) ').hasMatch(words);
}

const _units = {
  'buoc',
  'km',
  'cay',
  'chuyen',
  'lan',
  'gio',
  'tieng',
  'phut',
  'ngay',
  'dem',
  'tuan',
  'thang',
};
bool _contains(String words, String pattern) =>
    RegExp(' (?:$pattern) ').hasMatch(' $words ');

Set<HealthPart> _topics(String words, {required bool explicit}) {
  final parts = {
    if (_contains(words, 'buoc|di bo')) HealthPart.steps,
    if (_contains(words, 'ngu|giac dem')) HealthPart.sleep,
    if (_contains(words, 'dap')) HealthPart.rides,
  };
  if (parts.isEmpty && (explicit || _contains(words, 'suc khoe|van dong'))) {
    return HealthPart.values.toSet();
  }
  return parts;
}

const _period =
    'hom nay|bua nay|hom qua|dem qua|toi qua|sang nay|dao nay|gan day|'
    '(?:tuan|thang|ngay|dem) (?:nay|truoc|qua|vua roi|gan nhat)|'
    '[0-9]+ (?:ngay|dem|tuan|thang) (?:qua|gan day|vua qua)';
const _review =
    'nhan xet|phan tich|thong ke|bao cao|tinh hinh|danh gia|'
    'xem|kiem tra|trung binh|so sanh|tom tat';
const _metric =
    'buoc chan|so buoc(?: chan)?|muc tieu buoc(?: chan)?|'
    'giac ngu|gio ngu|thoi luong ngu|chuyen dap(?: xe)?|'
    'quang duong dap(?: xe)?|suc khoe|van dong';
const _owner = '(?:cua )?(?:minh|toi|anh|em)';
final _nominal = RegExp(
  '^(?:z oi )?(?:(?:$_period) )?(?:$_metric)'
  '(?:(?: $_owner)?(?: (?:$_period))?| (?:$_period) $_owner)\$',
);

bool _asks(String words) =>
    _contains(
      words,
      'bao nhieu|bao lau|bao xa|may|the nao|nhu nao|ra sao|sao|du chua|'
      'tong|so voi|nen lam gi|can lam gi|co (?:.+ )?khong|$_review',
    ) ||
    RegExp(
      r' (?:du|dat|ngon|on|tot|kem|nhieu|it|hon(?: (?:tuan|thang|ngay|dem) truoc)?|buoc|km|tieng|gio|chuyen|muc tieu)'
      r' (?:khong|chua)(?: (?:nhi|a|nhe|nha))?$',
    ).hasMatch(words);

bool _follow(String words) => RegExp(
  '^(?:con|the con|vay|nhu vay|so voi|vi sao|tai sao|(?:the )?(?:$_period) (?:thi |nhu )?(?:sao|the nao))(?: |\$)',
).hasMatch(words);

bool _recent(ChatMessage message, DateTime now) {
  final elapsed = now.millisecondsSinceEpoch - message.createdAt;
  return message.private && elapsed >= 0 && elapsed <= _window.inMilliseconds;
}

bool mayAskHealth(String input) {
  final words = foldVietnamese(_words(input));
  return _follow(words) ||
      _contains(words, 'suc khoe|van dong|buoc|di bo|ngu|giac dem|dap');
}

HealthQuestion? healthQuestion(
  String input,
  List<ChatMessage> messages,
  DateTime now,
) {
  final original = _words(input);
  final words = foldVietnamese(original);
  final explicit = _prefix.hasMatch(input.trim().toLowerCase());
  final topics = _topics(words, explicit: explicit);
  if (explicit) return HealthQuestion(topics);
  if (!_allowed(original, words)) return null;
  // “Xe đạp” may denote the bike itself. Require evidence of a ride.
  if (_contains(words, 'xe dap') &&
      !_contains(words, 'di xe dap|chuyen|km|cay so|quang duong|bao xa')) {
    return null;
  }

  final follow =
      _follow(words) &&
      messages.isNotEmpty &&
      messages.last.role == ChatRole.model &&
      _recent(messages.last, now);
  final asks = _asks(words);
  // "Còn tuần trước" and "còn đạp xe" are elliptical questions.
  final contrast = RegExp(
    '^(?:(?:the|vay) )?con (?:$_period|(?:$_metric|dap xe|di bo|ngu)(?: (?:$_period))?)\$',
  ).hasMatch(words);
  if (follow && (asks || contrast)) {
    final context = <ChatMessage>[];
    Set<HealthPart>? previous;
    for (var i = messages.length - 1; i >= 1; i -= 2) {
      final question = messages[i - 1], reply = messages[i];
      if (question.role != ChatRole.user ||
          reply.role != ChatRole.model ||
          !question.private ||
          !reply.private) {
        break;
      }
      final prior = foldVietnamese(_words(question.content));
      final prefixed = _prefix.hasMatch(question.content.trim().toLowerCase());
      final named = _topics(prior, explicit: prefixed);
      if (named.isNotEmpty) previous ??= named;
      if (context.length < 6 && _recent(question, now) && _recent(reply, now)) {
        context.insertAll(0, [question, reply]);
      }
      if (prefixed || !_follow(prior)) break;
    }
    if (topics.isNotEmpty) return HealthQuestion(topics, context);
    if (previous != null) return HealthQuestion(previous, context);
    return null;
  }

  if (topics.isEmpty) return null;
  final personal =
      _contains(words, 'minh|anh|em|$_period|$_review') ||
      _contains(original, 'tôi|toi') ||
      _contains(words, 'suc khoe (?:the nao|ra sao|sao)');
  if (!personal || !(asks || _nominal.hasMatch(words))) return null;
  return HealthQuestion(topics);
}
