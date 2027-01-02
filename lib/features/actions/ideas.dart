part of 'plan.dart';

/// Chạy được ngay khi bấm Làm, cần viết thêm trong ô nhập, mở MoneyFlow, hoặc
/// giao PC tải một link YouTube.
enum IdeaUse { run, fill, money, download }

typedef Idea = ({String label, String text, IdeaUse use});

/// Gợi ý vài việc gần giống khi không hỏi được AI: mất mạng, AI tắt, hoặc câu có
/// chuyện tiền bạc và ghi chú riêng. Chỉ đọc chữ trên máy.
abstract final class Ideas {
  static const localChoice =
      'Câu này có chuyện riêng nên Z không gửi cho AI. Bạn muốn Z làm gì?';
  static const nearby = 'Z chưa hiểu chắc. Bạn muốn làm việc nào dưới đây?';

  static final _timing = RegExp(
    r'(?:^| )(?:canh|dem|hen|bam|timer|dong ho|luot|hiep|set|pomodoro|nghi)(?= |$)',
  );
  static final _wanting = RegExp(
    r'(?:^| )(?:nhắc|nhớ|quên|lịch|gọi|hẹn|báo|kêu|réo|đánh thức|dậy|hạn|nhac|nho|quen|lich)(?= |$)',
  );
  static final _music = RegExp(
    r'(?:^| )(?:nhạc|bài hát|ca khúc|nghe (?:gì|bài|chút))(?= |$)',
  );
  static final _asking = RegExp(
    r'(?:^| )(?:là gì|thế nào|như nào|tại sao|vì sao|làm sao|bao nhiêu|ở đâu|ai là|khi nào)(?= |$)|\?\s*$',
  );
  static final _lead = RegExp(
    r'^(?:(?:z|ơi|ê|này|giúp|hộ|hãy|nhớ|đừng|để|quên|vụ|làm ơn|cho|mình|tôi|em|anh|tao|tớ|tui|có gì|báo|kêu|réo|hẹn|lên|đặt|tạo|lịch|nhắc|canh|là|rằng)(?: |$))+',
  );

  // "Réo tao", "nhớ" nằm giữa câu, và lời đệm ở cuối.
  static final _inside = RegExp(
    r'(?<=^| )(?:(?:gọi|báo|kêu|réo|nhắc|hú) (?:mình|tôi|em|anh|tao|tớ|tui)|nhớ)(?= |$)',
  );
  static final _tail = RegExp(
    r'(?: (?:nhé|nha|nhá|ạ|đi|với|(?:cho|giúp) (?:mình|tôi|em|anh|tao|tớ)))+$',
  );
  static final _clockwork = RegExp(
    r'hen gio|dong ho|bo dem|dem nguoc|canh gio|bam gio|timer|luot|hiep',
  );

  static String _length(int seconds) => [
    if (seconds >= 3600) '${seconds ~/ 3600} giờ',
    if (seconds ~/ 60 % 60 > 0) '${seconds ~/ 60 % 60} phút',
    if (seconds % 60 > 0) '${seconds % 60} giây',
  ].join(' ');

  static const aboutLink = 'Bạn muốn làm gì với link này?';

  static List<Idea> near(String input) {
    final video = readYoutube(input);
    if (video != null) {
      return [
        (
          label: 'Tải nhạc từ link này',
          text: 'Tải nhạc ${video.link}',
          use: IdeaUse.download,
        ),
      ];
    }
    if (input.length > 300 || input.contains('\n')) return [];
    final private = Planner.keepsLocal(input);
    final said = OfflineCommands.stripGreeting(input);
    final line = Planner.normalize(said);
    if (!private && _asking.hasMatch(input.trim().toLowerCase())) return [];
    final folded = OfflineCommands._durationWords(foldVietnamese(line));
    final span = RegExp('(?<= |^)${Phrases._span}(?= |\$)').firstMatch(folded);
    final seconds = span == null ? null : OfflineCommands._seconds(span[0]!);
    final rounds = Phrases._rounds.firstMatch(folded);
    final count = rounds == null
        ? null
        : int.tryParse(
            OfflineCommands._durationWords(
              '${rounds[1] ?? rounds[2]} giay',
            ).split(' ').first,
          );
    final between = Phrases._rest.firstMatch(folded)?[1];
    final pause = between == null ? null : OfflineCommands._seconds(between);
    final timing = _timing.hasMatch(folded) || count != null;
    final wanting = _wanting.hasMatch(line);
    final music = _music.hasMatch(line);

    final note = foldVietnamese(line).contains('ghi chu');

    final ideas = <Idea>[];
    void run(String command) {
      final text = Guess.usable(command);
      if (text != null && !ideas.any((i) => i.text == text)) {
        ideas.add((label: text, text: text, use: IdeaUse.run));
      }
    }

    void fill(String label, String text) =>
        ideas.add((label: label, text: text, use: IdeaUse.fill));

    if (seconds != null && timing) {
      run(
        'Đếm ngược ${_length(seconds)}'
        '${pause == null || count == null ? '' : ' nghỉ ${_length(pause)}'}'
        '${count != null && count > 1 ? ' $count lượt' : ''}',
      );
    }
    if (music && !private) {
      run('Mở nhạc');
      run('Tạm dừng nhạc');
      run('Bài sau');
    } else if (wanting &&
        !note &&
        !(ideas.isNotEmpty && _clockwork.hasMatch(folded))) {
      final rest = line
          .replaceFirst(_tail, '')
          .replaceFirst(_lead, '')
          .replaceAll(_inside, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      // "Tuần sau" chưa phải một ngày: giữ lại trong câu để người dùng ghi rõ.
      final vague = Days._vague.firstMatch(rest)?[0] ?? '';
      final plain = rest.replaceFirst(Days._vague, ' ').trim();
      final step = plain.isEmpty
          ? null
          : Planner._remind('nhắc $plain', said, DateTime.now());
      final title = step?.kind == Kind.remind ? step!.label : '';
      if (title.isNotEmpty && title.length <= 80) {
        if (vague.isNotEmpty) {
          fill('Nhắc việc này lúc…', 'Nhắc $title $vague lúc ');
        } else if (step!.at != null) {
          run('Nhắc $rest');
        } else if (seconds != null && seconds % 60 == 0) {
          run('Nhắc $title sau ${seconds ~/ 60} phút');
        } else {
          fill('Nhắc việc này lúc…', 'Nhắc $title lúc ');
        }
      }
    }
    if (private) {
      if (note) {
        fill('Viết ghi chú riêng…', 'Ghi chú riêng: ');
      } else {
        ideas.add((label: 'Mở MoneyFlow', text: '', use: IdeaUse.money));
      }
    } else if (timing && seconds == null) {
      fill('Đếm ngược…', 'Đếm ngược ');
    }
    return ideas.take(3).toList();
  }
}
