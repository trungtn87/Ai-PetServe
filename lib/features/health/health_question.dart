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

// Keep clearly different accented words distinct before folding dictation.
String _words(String text) {
  final tokens = text
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{M}0-9]+', unicode: true), ' ')
      .trim()
      .split(' ');
  return tokens
      .map(
        (token) => switch (token) {
          'ngữ' ||
          'ngư' ||
          'ngụ' ||
          'ngũ' ||
          'đáp' ||
          'đập' ||
          'dập' ||
          'buộc' => 'other',
          _ => foldVietnamese(token),
        },
      )
      .join(' ');
}

bool _contains(String words, String pattern) =>
    RegExp(' (?:$pattern) ').hasMatch(' $words ');

Set<HealthPart> _topics(String input, String words, {required bool explicit}) {
  final original = input
      .toLowerCase()
      .split(RegExp(r'[^\p{L}]+', unicode: true))
      .toSet();
  bool has(String pattern) => _contains(words, pattern);
  final parts = {
    if (has(
          'buoc chan|so buoc|dem buoc|di bo|bao nhieu buoc|may buoc|[0-9]+ buoc|'
          'buoc di bo|muc tieu buoc|tong buoc|buoc hom nay|buoc tuan nay|'
          'buoc trung binh|buoc thi sao',
        ) ||
        (explicit && has('buoc')) ||
        (has('buoc') && has('di duoc|di bao xa|dat muc tieu|hom nay di')))
      HealthPart.steps,
    if (original.contains('ngủ') ||
        has(
          'giac ngu|gio ngu|di ngu|ngu dem|ngu trua|ngu du|ngu ngon|ngu kem|ngu it|'
          'ngu nhieu|ngu qua it|ngu qua nhieu|ngu may tieng|ngu bao lau|ngu bao nhieu|ngu duoc|ngu the nao|'
          'ngu ra sao|ngu muon|ngu som|ngu trung binh|ngu thi sao|giac dem|'
          'thoi luong ngu|ngu on|ngu co du|ngu co ngon|ngu tot|ngu sao|ngu bao gio|'
          'ngu co tot|ngu nhu the nao|ngu co it|ngu [0-9]+',
        ) ||
        has('ngu') &&
            (explicit ||
                has(
                  'dem qua|[0-9]+ tieng|giac|ngu tuan nay|ngu thang nay|ngu hom nay',
                )))
      HealthPart.sleep,
    if (original.contains('đạp') ||
        has(
          'dap xe|chuyen dap|xe dap|dap duoc|dap bao lau|dap bao nhieu|dap may chuyen|'
          'dap may km|dap thi sao|dap [0-9]+|dap nhieu|dap it|dap xa|dap the nao|'
          'dap ra sao|dap co nhieu|dap bao xa',
        ) ||
        has('dap') && (explicit || has('km|cay so|chuyen|may lan')))
      HealthPart.rides,
  };
  if (parts.isEmpty && (explicit || has('suc khoe|van dong'))) {
    return HealthPart.values.toSet();
  }
  return parts;
}

final _prefix = RegExp(r'^suc\s+khoe\s*:');
bool _explicit(String input) => _prefix.hasMatch(foldVietnamese(input.trim()));

bool _follow(String words) =>
    RegExp(r'^(con|the con|vay|so voi|vi sao|tai sao)( |$)').hasMatch(words);

// When no metric is named, only allow follow-ups about time, comparison
// and interpretation. An unrelated subject must never inherit consent.
final _followWords =
    ('con the vay so voi vi sao tai tuan nay truoc hom qua thang nam ngay dem do sau gan day dao '
            'thi nhu nao ra la ma lai it nhieu hon kem tot tang giam cao thap du chua co khong duoc '
            'nen lam gi minh toi anh em z ban oi trung binh bao may tieng gio phut ly gian khac biet '
            'bat thuong nhi a ha dung khuyen nghi thieu lieu sanh muc dat can cai thien de nhe '
            'nho giup 7 30 dau nua duoi tren them giu nguyen phai')
        .split(' ')
        .toSet();

// “Còn tháng này mình tiêu bao nhiêu” vẫn thuộc MoneyFlow.
bool _continuation(String words) =>
    words.replaceAll('muc tieu', 'muc').split(' ').every(_followWords.contains);

bool _recent(ChatMessage message, DateTime now) {
  final elapsed = now.millisecondsSinceEpoch - message.createdAt;
  return message.private && elapsed >= 0 && elapsed <= _window.inMilliseconds;
}

bool mayAskHealth(String input) {
  final words = _words(input);
  return _follow(words) ||
      _contains(words, 'suc khoe|van dong|buoc|di bo|ngu|giac dem|dap');
}

HealthQuestion? healthQuestion(
  String input,
  List<ChatMessage> messages,
  DateTime now,
) {
  final words = _words(input);
  bool has(String pattern) => _contains(words, pattern);
  final explicit = _explicit(input);
  if (!explicit &&
      (RegExp(
            r'^(?:con|cháu|bé) (?:tôi|mình|anh|em) ',
            caseSensitive: false,
          ).hasMatch(input.trim()) ||
          has(
            'nhac|bai hat|bao thuc|dat lich|hen gio|dem nguoc|ghi nho|ghi lai|luu lai|'
            'tao viec|them viec|tao lich|goi minh day|luu vao|'
            'moneyflow|khoan vay|tra no|chi [0-9]+|phong ngu|giuong ngu|tui ngu|thuoc ngu|'
            'dap may bay|dap chuyen bay|dap nuoc|bao hiem suc khoe|kham suc khoe|'
            'cai dat|huong dan|quy trinh|cong thuc|lam banh|lam theo|buoc cua ke hoach|'
            'ke chuyen|ru ngu|chuc ngu ngon|chuc minh ngu|chuc em ngu|chuc anh ngu|'
            'phien dich|dich sang|giao viec|bao toi|ghi vao|nho giup|minh muon nho|'
            'giup minh nho|ghi chu|them lich|'
            'dap bong|dap cua|dap do|dap ga|dap chan|dap phai|tai chinh|kinh te|'
            'san van dong|van dong vien|mua xe dap|ban xe dap|sua xe dap|ngan sach|'
            'gia xe|ngu ngoc|nau pho|lam mon|con cua toi|con cua minh|me toi|ba toi|'
            'me minh|ba minh|doanh nghiep|cong ty|pin|o cung|he thong|tai khoan|may tinh|'
            'thi truong|du an|thoi tiet|gia vang|chung khoan|chi tieu|tien|cac buoc|'
            'buoc tiep|buoc dau|buoc vao|buoc ra|buoc qua|giai dap|dap an|hoi dap|'
            'dap lai|dap ung|dap phanh|ngon ngu|tu ngu|thanh ngu|ngoai ngu|ngu phap|'
            'ngu nghia|nguoi lon|tre em|tre nho|la du|thi du',
          ) ||
          RegExp(r'^(?:z oi )?(?:dich|mo|bat|tat|phat|choi|hen|dat) ')
              .hasMatch(words))) {
    return null;
  }

  if (!explicit &&
      !input.toLowerCase().contains('ngủ') &&
      has('ngu qua|ngu that|ngu vay|ngu the|ngu nhu|ngu tieng') &&
      !has(
        'ngu the nao|ngu nhu the nao|giac ngu|gio ngu|ngu qua it|ngu qua nhieu',
      )) {
    return null;
  }
  final topics = _topics(input, words, explicit: explicit);
  final follow =
      !explicit &&
      _follow(words) &&
      messages.isNotEmpty &&
      messages.last.role == ChatRole.model &&
      _recent(messages.last, now);
  final context = <ChatMessage>[];
  if (follow && (topics.isNotEmpty || _continuation(words))) {
    for (var i = messages.length - 1; i >= 1 && context.length < 6; i -= 2) {
      final question = messages[i - 1], reply = messages[i];
      if (question.role != ChatRole.user ||
          reply.role != ChatRole.model ||
          !_recent(question, now) ||
          !_recent(reply, now)) {
        break;
      }
      context.insertAll(0, [question, reply]);
      if (!_follow(_words(question.content))) break;
    }
    if (topics.isEmpty) {
      for (final message in messages.reversed) {
        if (!message.private) break;
        if (message.role == ChatRole.model) continue;
        final previous = _topics(
          message.content,
          _words(message.content),
          explicit: _explicit(message.content),
        );
        if (previous.isNotEmpty) return HealthQuestion(previous, context);
      }
      return null;
    }
  }
  if (topics.isEmpty) return null;
  if (!explicit &&
      !follow &&
      !has(
        'minh|toi|anh|em|hom nay|hom qua|dem qua|toi qua|sang nay|tuan nay|'
        'tuan truoc|tuan qua|thang nay|thang truoc|thang qua|dao nay|gan day|'
        'bao nhieu|so voi|trung binh|[0-9]+ ngay qua|[0-9]+ dem qua',
      )) {
    return null;
  }
  return HealthQuestion(topics, context);
}
