import '../chat_log/vietnamese_fold.dart';
import 'plan.dart';

// Câu Z chưa hiểu thì nhờ AI viết lại thành một câu lệnh mẫu. Máy đọc câu mẫu đó
// bằng chính phần nhận lệnh, nên AI không chạy được gì và không thêm được việc
// Z không có. Người dùng bấm Làm thì mới chạy.

/// Phần thêm vào lời nhắc của AI. Bản TypeScript ở desktop/src/assistants/chat.ts,
/// hai bên so với test/fixtures/command_guide.txt.
const commandGuide =
    '--- VIỆC Z LÀM ĐƯỢC ---\n'
    'Nếu người dùng muốn Z làm một việc dưới đây, kể cả nói vòng hay nói tắt, chỉ viết đúng một dòng, không thêm chữ nào khác: [[VIỆC]] câu lệnh theo mẫu. Máy sẽ hỏi lại người dùng trước khi chạy.\n'
    '- Đếm ngược 15 phút 8 lượt nghỉ 2 phút. Hủy bộ đếm. Bộ đếm còn bao lâu.\n'
    '- Nhắc gọi mẹ lúc 9 giờ sáng mai. Thay "mai" bằng hôm nay, ngày 8/1, mỗi ngày, mỗi thứ 2, mỗi tháng ngày 5 hoặc mỗi năm ngày 5/3. Nhắc tắt bếp sau 15 phút. Thêm "có chuông" ở cuối nếu cần đánh thức hoặc reo.\n'
    '- Hoãn việc gọi mẹ 15 phút. Xong việc gọi mẹ. Hủy nhắc gọi mẹ. Hôm nay còn việc gì. Ngày mai có việc gì. Xem báo thức. Tắt báo thức 6 giờ sáng. Bật báo thức 6 giờ sáng.\n'
    '- Mở nhạc. Mở bài Tên Bài. Tạm dừng nhạc. Tắt nhạc. Bài sau. Bài trước. Phát ngẫu nhiên.\n'
    'Giữ đúng số, giờ và tên việc người dùng nói. Giờ luôn viết bằng số, kèm chữ giờ và buổi. Không tự đoán phần còn thiếu.\n'
    'Nếu thiếu thời lượng, thiếu giờ, hoặc câu hiểu được nhiều cách: viết [[CHƯA RÕ]] một câu hỏi ngắn, rồi tối đa 3 dòng [[CHỌN]], mỗi dòng một câu lệnh đầy đủ theo mẫu trên. Không đoán được lựa chọn nào thì bỏ các dòng [[CHỌN]].\n'
    'Người dùng đang trả lời câu hỏi lại ở tin trước thì ghép hai tin thành một câu lệnh.\n'
    'Việc khác mà Z chưa làm được thì nói bằng chữ là Z chưa làm được, không viết các dòng trên.\n'
    'Câu hỏi, trò chuyện, nhờ viết hoặc dịch thì trả lời như thường và không nhắc tới phần này.';

/// Điều AI hiểu từ một câu.
sealed class Guess {
  const Guess();

  static const maxCommand = 200, maxQuestion = 200, maxChoices = 3;

  static final _mark = RegExp(
    r'\[\[\s*(việc|viec|chưa rõ|chua ro|chọn|chon)\s*\]\]',
    caseSensitive: false,
    unicode: true,
  );
  static final _markLike = RegExp(
    r'\[\[\s*(?:việc|viec|chưa rõ|chua ro|chọn|chon)(?!\p{L})',
    caseSensitive: false,
    unicode: true,
  );
  static const _kinds = {
    Kind.remind,
    Kind.tasksToday,
    Kind.lunarAnswer,
    Kind.taskDone,
    Kind.taskSnooze,
    Kind.taskEdit,
    Kind.taskStop,
    Kind.music,
    Kind.countdown,
    Kind.cancelCountdown,
    Kind.remaining,
    Kind.alarms,
    Kind.alarmChange,
  };

  static String _trim(String text) => text
      .replaceAll(RegExp(r'[*_\x60"“”]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'^[\s:>•-]+'), '')
      .replaceFirst(RegExp(r'[\s.]+$'), '')
      .trim();

  /// Câu lệnh Z tự làm được trọn vẹn, viết hoa chữ đầu. Null khi có phần nào Z
  /// không có hoặc chưa hiểu.
  static String? usable(String raw) {
    final text = _trim(raw);
    if (text.isEmpty || text.length > maxCommand || text.contains('[[')) {
      return null;
    }
    final plan = Planner.parse(text, 0, DateTime.now());
    if (plan == null ||
        plan.steps.any(
          (s) =>
              !_kinds.contains(s.kind) ||
              s.stage != Stage.draft ||
              s.label.trim().isEmpty,
        )) {
      return null;
    }
    return text[0].toUpperCase() + text.substring(1);
  }

  /// Null khi AI trả lời bình thường, không nhờ Z làm việc nào.
  static Guess? read(String answer) {
    final text = composeVietnamese(answer);
    if (!_markLike.hasMatch(text)) return null;
    final found = _mark.allMatches(text).toList();
    final actions = <String>[], choices = <String>[];
    var question = '';
    for (final (i, m) in found.indexed) {
      final end = i + 1 < found.length ? found[i + 1].start : text.length;
      final body = text.substring(m.end, end).trim().split('\n').first;
      switch (foldVietnamese(m[1]!)) {
        case 'viec':
          actions.add(_trim(body));
        case 'chon':
          final choice = usable(body);
          if (choice != null && !choices.contains(choice)) choices.add(choice);
        default:
          if (question.isEmpty) question = body.trim();
      }
    }
    if (question.length > maxQuestion || question.contains('[[')) question = '';
    if (question.isNotEmpty || choices.isNotEmpty) {
      return GuessAsk(
        question.isEmpty ? 'Bạn muốn Z làm việc nào?' : question,
        choices.take(maxChoices).toList(),
      );
    }
    final command = actions.isEmpty || actions.length > 3
        ? null
        : usable(actions.join(', '));
    return command == null ? const GuessNone() : GuessDo(command);
  }
}

/// AI hiểu được trọn câu.
class GuessDo extends Guess {
  const GuessDo(this.command);
  final String command;
}

/// Còn thiếu hoặc có nhiều cách hiểu. [choices] là các câu lệnh đầy đủ.
class GuessAsk extends Guess {
  const GuessAsk(this.question, this.choices);
  final String question;
  final List<String> choices;
}

/// AI muốn Z làm gì đó nhưng viết sai dạng hoặc gọi việc Z không có.
class GuessNone extends Guess {
  const GuessNone();
}
