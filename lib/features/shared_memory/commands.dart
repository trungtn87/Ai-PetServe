import '../chat_log/vietnamese_fold.dart';
import 'model.dart';

/// Lệnh về Điều Z nhớ, xử lý trên máy, không gọi AI.
sealed class MemoryCommand {
  const MemoryCommand();

  static final _call = RegExp(r'^(?:z oi|z)[\s,:!]+(?=(?:nho|ghi|quen)\b)');
  static final _remember = RegExp(
    r'^(?:(?:hay )?(?:nho|ghi nho)(?: giup| ho| cho)(?: minh| toi| anh| em| to)?(?: la| rang)?|(?:hay )?ghi nho(?: la| rang)?|z nho (?:la|rang))(?:\s*[:,]\s*|\s+|$)',
  );
  static final _ask = RegExp(
    r'^z (?:con |co |dang )?nho (?:nhung )?(?:gi|dieu gi)(?: (?:ve|den|cua)\s+(.+?))?(?: (?:khong|vay|the|nhi))?\s*[?.!]*$',
  );
  static final _forget = RegExp(
    r'^(?:z )?(?:hay )?quen (?:di )?(?:chuyen|dieu|viec|ghi nho)(?: ve)?(?:\s*[:,]\s*|\s+)(.+)$',
  );

  static MemoryCommand? parse(String input) {
    final source = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    // Bỏ dấu từng chữ và giữ vị trí, để lấy lại đúng phần chữ có dấu.
    final folded = StringBuffer();
    final at = <int>[];
    for (var i = 0; i < source.length; i++) {
      final f = foldVietnamese(source[i]);
      for (var k = 0; k < f.length; k++) {
        at.add(i);
      }
      folded.write(f);
    }
    at.add(source.length);
    var text = folded.toString();
    String tail(int start, [int? end]) =>
        source.substring(at[start], end == null ? null : at[end]).trim();

    final ask = _ask.firstMatch(text);
    if (ask != null) {
      final topic = ask[1];
      if (topic == null) return const AskMemory('');
      final start = text.indexOf(topic, ask[0]!.indexOf('nho'));
      return AskMemory(tail(start, start + topic.length));
    }
    var offset = _call.firstMatch(text)?.end ?? 0;
    // "Z nhớ là …" là một lệnh, không phải lời gọi "Z ơi".
    if (text.startsWith(RegExp('z nho (?:la|rang)'))) offset = 0;
    text = text.substring(offset);
    final remember = _remember.firstMatch(text);
    if (remember != null) {
      return Remember(tail(offset + remember.end));
    }
    final forget = _forget.firstMatch(text);
    if (forget != null) {
      return ForgetMemory(
        tail(offset + forget.end - forget[1]!.length)
            .replaceFirst(RegExp(r'[?.!]+$'), '')
            .trim(),
      );
    }
    return null;
  }

  static final _me = RegExp(
    r'\b(?:ten (?:minh|toi|cua minh|cua toi)|(?:minh|toi) ten|sinh nhat (?:minh|toi)|mui gio|(?:minh|toi) (?:la|o|song o|lam nghe|di ung)|nha (?:minh|toi)|xe (?:minh|toi)|dien thoai (?:minh|toi))\b',
  );
  static final _project = RegExp(r'\b(?:du an|repo|app|phan mem|ma nguon)\b');
  static final _now = RegExp(r'^dang\b|\bdang (?:cho|lam|thu|doi|viet|sua)\b');

  /// Đoán nhóm từ chữ. Người dùng đổi được ngay trên thẻ.
  static MemoryKind guess(String text) {
    final t = foldVietnamese(text);
    if (_now.hasMatch(t)) return MemoryKind.now;
    if (_me.hasMatch(t)) return MemoryKind.me;
    if (_project.hasMatch(t)) return MemoryKind.project;
    return MemoryKind.how;
  }
}

class Remember extends MemoryCommand {
  const Remember(this.text);
  final String text;
}

class AskMemory extends MemoryCommand {
  const AskMemory(this.topic);

  /// Trống khi hỏi chung "Z nhớ gì".
  final String topic;
}

class ForgetMemory extends MemoryCommand {
  const ForgetMemory(this.topic);
  final String topic;
}

/// Tách các dòng cũ trong trang MemoryCore thành từng điều để xem lại.
/// Điều có bí mật, số tiền hay số đo sức khỏe bị bỏ ngay ở đây.
({List<({String text, MemoryKind kind})> items, int skipped}) splitLegacy(
  String core,
) {
  final items = <({String text, MemoryKind kind})>[];
  final seen = <String>{};
  var skipped = 0;
  final parts = core
      .replaceAll(
        RegExp(r'(?:^|\s)(?:[-•*]|\(?\d{1,2}[.)])\s+', multiLine: true),
        '\n',
      )
      .split(RegExp(r'[\n;]+'))
      .expand(_sentences);
  for (final part in parts) {
    final text = part.trim().replaceFirst(RegExp(r'[.,]+$'), '').trim();
    if (text.length < 4 || !seen.add(foldVietnamese(text))) continue;
    try {
      items.add((text: cleanMemoryText(text), kind: MemoryCommand.guess(text)));
    } on SharedMemoryIssue {
      skipped++;
    }
  }
  return (items: items, skipped: skipped);
}

Iterable<String> _sentences(String part) sync* {
  var buffer = '';
  for (final s in part.split(RegExp(r'(?<=[.!?])\s+'))) {
    if (buffer.isNotEmpty && buffer.length + s.length + 1 > 160) {
      yield buffer;
      buffer = '';
    }
    buffer = buffer.isEmpty ? s : '$buffer $s';
    while (buffer.length > maxMemoryText) {
      var cut = buffer.lastIndexOf(' ', maxMemoryText);
      if (cut < 1) cut = maxMemoryText;
      yield buffer.substring(0, cut);
      buffer = buffer.substring(cut).trim();
    }
  }
  if (buffer.isNotEmpty) yield buffer;
}
