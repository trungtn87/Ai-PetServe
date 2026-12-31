import '../chat_log/secret_redactor.dart';
import 'model.dart';
import 'scope.dart';

// Tiếp chuyện: vài lượt chat gần nhất được chuyển sang máy kia khi người dùng
// bấm. Bản TypeScript: desktop/src/memory/talk.ts.

const talkKeep = Duration(hours: 12);
const talkExchanges = 3;
const talkChars = 1500;

typedef TalkTurn = ({bool user, String text});

/// Một câu hỏi và câu trả lời của nó.
typedef TalkExchange = ({String question, String answer, int at, bool private});

class Talk {
  const Talk({
    required this.id,
    required this.from,
    required this.at,
    required this.turns,
  });

  /// Đọc gói từ máy kia. Sai dạng thì bỏ qua, không làm hỏng Điều Z nhớ.
  static Talk? parse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], at = json['at'], turns = json['turns'];
    final from = MemorySide.values.asNameMap()[json['from']];
    if (id is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{6,40}$').hasMatch(id) ||
        from == null ||
        at is! int ||
        at < 0 ||
        turns is! List ||
        turns.isEmpty ||
        turns.length > talkExchanges * 2 ||
        turns.length.isOdd) {
      return null;
    }
    final out = <TalkTurn>[];
    var chars = 0;
    for (final (n, t) in turns.indexed) {
      final user = n.isEven;
      if (t is! Map || t['role'] != (user ? 'user' : 'model')) return null;
      final text = t['text'];
      if (text is! String || text.trim().isEmpty) return null;
      chars += text.length;
      out.add((user: user, text: text));
    }
    if (chars > talkChars) return null;
    return Talk(id: id, from: from, at: at, turns: out);
  }

  final String id;
  final MemorySide from;
  final int at;
  final List<TalkTurn> turns;

  bool aliveAt(int now) =>
      now - at <= talkKeep.inMilliseconds && at - now < 3600000;

  Map<String, Object?> toJson() => {
    'id': id,
    'from': from.name,
    'at': at,
    'turns': [
      for (final t in turns)
        {'role': t.user ? 'user' : 'model', 'text': t.text},
    ],
  };
}

bool _kept(String text) =>
    SecretRedactor.redact(text) == text &&
    !isPrivateTopic(text) &&
    !carriesSecret(text);

/// Chọn các lượt được chuyển. Trống nếu không còn lượt nào hợp.
List<TalkTurn> pickTalk(List<TalkExchange> exchanges, int now) {
  final usable = [
    for (final e in exchanges)
      if (!e.private &&
          now - e.at <= talkKeep.inMilliseconds &&
          e.question.trim().isNotEmpty &&
          e.answer.trim().isNotEmpty &&
          _kept(e.question) &&
          _kept(e.answer))
        e,
  ];
  final picked = <TalkTurn>[];
  var room = talkChars;
  for (final e in usable.reversed.take(talkExchanges)) {
    final question = e.question.trim();
    var answer = e.answer.trim();
    if (question.length + answer.length > room) {
      // Lượt mới nhất quá dài thì cắt bớt câu trả lời, các lượt cũ hơn thì bỏ.
      if (picked.isNotEmpty || question.length > room - 200) break;
      answer =
          '${answer.substring(0, room - question.length - 1).trimRight()}…';
    }
    room -= question.length + answer.length;
    picked.insertAll(0, [
      (user: true, text: question),
      (user: false, text: answer),
    ]);
  }
  return picked;
}
