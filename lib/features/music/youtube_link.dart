import '../chat_log/vietnamese_fold.dart';

// Link YouTube trong Chat được nhận ngay trên máy, không cần AI. Link trơn hoặc
// kèm vài chữ nhờ tải thì tải luôn. Câu nào còn lạ thì Z hỏi lại.

/// [clear] là tải được ngay. [wanted] là nhiều khả năng muốn tải, nhưng còn chữ
/// Z chưa hiểu, ví dụ tên bài, nên phải hỏi lại.
typedef YoutubeAsk = ({String link, bool clear, bool wanted});

final _link = RegExp(
  r'(?:^|(?<=[\s("“‘,:]))(?:https?://)?(?:www\.|m\.|music\.)?'
  r'(?:youtube\.com|youtu\.be)/[^\s<>"“”]+',
  caseSensitive: false,
);
final _otherLink = RegExp(r'https?://|www\.', caseSensitive: false);

/// Chữ YouTube hoặc trình duyệt thêm vào khi chia sẻ.
final _shared = RegExp(
  r'''^(?:(?:hãy )?(?:xem|nghe)|watch|check out|listen to) ["“'].+["”'] (?:trên|on) youtube(?: music)?[\s.!:,-]*$|^.+ - youtube(?: music)?$''',
  caseSensitive: false,
);

const _verbs = {'tai', 'down', 'download', 'load', 'keo', 'lay', 'chep'};
const _things = {
  ...{'bai', 'hat', 'nhac', 'ca', 'khuc', 'cai', 'nay', 'no', 'link', 'video'},
  ...{'clip', 'mp3', 'audio', 'youtube', 'yt', 'z', 'oi', 'e', 'a', 'day', 'ne'},
  ...{'nhe', 'nha', 'di', 'voi', 'pc', 'may', 'tinh', 'cho'},
};
const _around = {
  ...{'am', 'thanh', 'tieng', 'giup', 'gium', 'dum', 'ho', 'minh', 'toi', 'em'},
  ...{'anh', 'tao', 'tui', 'to', 'ban', 'vui', 'long', 'lam', 'on', 'nho', 'bao'},
  ...{'keu', 'muon', 'can', 've', 'xuong', 'vao', 'sang', 'tren', 'bang', 'tu'},
  ...{'qua', 'laptop', 'desk', 'dien', 'thoai', 'dt', 'de', 'nghe', 'sau'},
  ...{'luon', 'ngay', 'them', 'mot', '1', 'nhanh', 'duoi', 'o', 'hay'},
};

// "Tải giúp mình được không" là lời nhờ, không phải câu phủ định.
final _polite = RegExp(r'(?:được|đc|dc|duoc) (?:không|ko|k|khong|hông|hem)');
final _refused = RegExp(
  r'(?:^| )(?:đừng|không|ko|khong|chớ|chưa|khỏi|thôi|ngừng|dừng|hủy|huỷ|xóa|xoá|dung tai|chua)(?= |$)',
);
final _misread = RegExp(r'(?:^| )(?:nhớ|tai nghe)(?= |$)|[?"“”]');
final _wanted = RegExp(
  r'(?:^| )(?:tải|down|download|load|kéo|lưu|lấy|nghe|mở|phát|bật|tai|keo|luu|lay|mo|phat|bat)(?= |$)',
);

final _question = RegExp(
  r'\?|(?:^| )(?:gì|nào|sao|ai|đâu|mấy|bao nhiêu|không|ko)(?= |$)',
);
// Nhờ việc khác với đoạn chữ có link, không phải nhờ tải.
final _elsewhere = RegExp(
  r'(?:^| )(?:tóm tắt|dịch|giải thích|viết|phân tích|rút gọn|kể|nhận xét|so sánh|tìm|nhắc|hẹn|đặt|gửi|giao|nhớ|ghi|lời bài|lyrics?|tom tat|dich|nhac toi|nhac minh|nho)(?= |$)',
);

List<String> _words(String text) => foldVietnamese(text)
    .split(RegExp(r'[^a-z0-9]+'))
    .where((word) => word.isNotEmpty)
    .toList();

String _tidy(String text) => composeVietnamese(text)
    .toLowerCase()
    .replaceAll(RegExp(r'[\s,.!;:()-]+'), ' ')
    .trim();

/// Các link YouTube trong [text], viết lại thành https và bỏ dấu câu ở cuối.
List<String> youtubeLinks(String text) => {
  for (final m in _link.allMatches(text))
    m[0]!
        .replaceFirst(RegExp(r'^(?:https?://)?', caseSensitive: false), 'https://')
        .replaceFirst(RegExp(r'''[.,!?;:)\]'’…]+$'''), ''),
}.toList();

/// Null khi không có đúng một link YouTube, hoặc câu bảo đừng tải.
YoutubeAsk? readYoutube(String text) {
  final links = youtubeLinks(text);
  if (links.length != 1) return null;
  final rest = composeVietnamese(text.replaceAll(_link, ' ')).trim();
  if (_otherLink.hasMatch(rest)) return null;
  if (!rest.contains('\n') && rest.length <= 220 && _shared.hasMatch(rest)) {
    return (link: links.single, clear: true, wanted: true);
  }
  final line = _tidy(rest);
  final kind = line.replaceAll(_polite, ' ');
  if (_refused.hasMatch(kind)) return null;
  final words = _words(rest);
  final clear =
      !_misread.hasMatch(line) &&
      (words.every(_things.contains) ||
          words.any(_verbs.contains) &&
              words.every(
                (word) =>
                    _verbs.contains(word) ||
                    _things.contains(word) ||
                    _around.contains(word),
              ));
  return (
    link: links.single,
    clear: clear,
    wanted:
        clear ||
        rest.length <= 220 &&
            !_elsewhere.hasMatch(line) &&
            (_wanted.hasMatch(kind.replaceAll('tai nghe', ' ')) ||
                !_question.hasMatch(line)),
  );
}

/// Dán nhiều link một lúc mà không nhờ việc gì khác.
bool manyYoutube(String text) {
  final links = youtubeLinks(text);
  return links.length > 1 &&
      (readYoutube('${text.replaceAll(_link, ' ')} ${links.first}')?.clear ??
          false);
}

/// "Tải nhạc", "tải bài này cho mình" mà chưa kèm link nào.
bool asksMusicWithoutLink(String text) {
  final line = _tidy(text), words = _words(text);
  return words.length <= 12 &&
      !_misread.hasMatch(line) &&
      words.any(const {'tai', 'down', 'download', 'load'}.contains) &&
      words.any(const {'nhac', 'bai', 'youtube', 'yt', 'mp3'}.contains) &&
      words.every(
        (word) =>
            _verbs.contains(word) ||
            _things.contains(word) ||
            _around.contains(word),
      );
}
