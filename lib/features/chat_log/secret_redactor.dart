/// Che chuỗi trông như khóa, thẻ hay mật khẩu trước khi ghi nhật ký chat lên Drive.
///
/// Đây là lớp chặn cuối. Khóa API, mật khẩu, mã ghép đôi, ID UltraViewer và nội
/// dung SMS vốn không được đưa vào nhật ký; bộ lọc này bắt thêm những gì lọt vào
/// tin nhắn (ví dụ Owner lỡ dán khóa vào khung chat).
class SecretRedactor {
  const SecretRedactor._();

  static const String mask = '[đã ẩn]';

  static final List<RegExp> _patterns = <RegExp>[
    // Khóa Google (Gemini, Maps…).
    RegExp(r'AIza[0-9A-Za-z_\-]{30,}'),
    // Khóa Anthropic, OpenAI và các khóa dạng sk-…
    RegExp(r'sk-(?:ant-)?[A-Za-z0-9_\-]{16,}'),
    // Token GitHub.
    RegExp(r'gh[pousr]_[A-Za-z0-9]{20,}'),
    RegExp(r'github_pat_[A-Za-z0-9_]{20,}'),
    RegExp(r'ya29\.[0-9A-Za-z_.-]+'),
    RegExp(r'Bearer\s+[A-Za-z0-9._~+/=-]{10,}', caseSensitive: false),
    RegExp(r'eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*'),
    RegExp(
      r'https://script\.google\.com/macros/s/[A-Za-z0-9_-]+(?:/(?:exec|dev))?',
      caseSensitive: false,
    ),
    RegExp(
      r'\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){2}\b',
    ),
    RegExp(r'\b(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b', caseSensitive: false),
    // Khóa riêng dạng PEM.
    RegExp(
      r'-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(-----END [A-Z ]*PRIVATE KEY-----|$)',
    ),
  ];

  // Nhóm 1 giữ nhãn và dấu phân cách. Chỉ che giá trị ở nhóm 2.
  static final List<RegExp> _labelled = [
    RegExp(
      r'([?&](?:key|api_key|token|secret|access_token)=)(\[đã ẩn\][^&\s]*|[^&\s]+)',
      caseSensitive: false,
    ),
    RegExp(
      r'("(?:password|token|secret|signSeed|agreeSeed)"\s*:\s*")((?:[^"\\]|\\.)+)"',
      caseSensitive: false,
    ),
    RegExp(
      r'((?:mật[ \t]*khẩu|mat[ \t]*khau|\bpassword|\bpasswd)\b(?:(?:[ \t]+(?!(?:và|va|rồi|hay|mã|otp|pin|mk|pass|password|mật)(?=[\s:=]))[\p{L}\p{N}_.-]+){0,5}?[ \t]*(?:(?:là|la)(?=[\s:=])[ \t]*[:=]?|[:=](?!=))\s*|[ \t]+))(\[đã ẩn\]\S*|\S+)',
      caseSensitive: false,
      unicode: true,
    ),
    RegExp(
      r'(\b(?:mk|pass|pin|otp)\b[ \t]*(?:(?:là|la)(?=[\s:=])[ \t]*[:=]?|[:=])\s*)(\[đã ẩn\]\S*|\S+)',
      caseSensitive: false,
      unicode: true,
    ),
    // Không coi phần trăm pin hay câu hỏi về pin là mã số.
    RegExp(
      r'(\b(?:otp|pin)[ \t]+)(\d{4,8})(?![\p{L}\d])',
      caseSensitive: false,
      unicode: true,
    ),
    RegExp(
      r'(\bID[ \t]+UltraViewer(?:[ \t]+(?:là|la))?[ \t]*[:=]?[ \t]*)(\d(?:[ -]?\d){5,11})',
      caseSensitive: false,
    ),
    RegExp(
      r'((?:mã|ma)[ \t]+ghép[ \t]+cặp(?:[ \t]+(?:là|la))?[ \t]*[:=]?[ \t]*)([A-Za-z0-9_-]{4,})',
      caseSensitive: false,
    ),
  ];

  // 13–19 chữ số, có thể cách bằng dấu cách hoặc gạch.
  static final RegExp _cardLike = RegExp(r'(?<!\d)(?:\d[ \-]?){12,18}\d(?!\d)');

  /// Trả về [text] đã che. [known] là các chuỗi bí mật cụ thể của app
  /// (khóa đã lưu, token Hub, ID UltraViewer gần nhất…), che ở mọi chỗ.
  static String redact(String text, {Iterable<String> known = const []}) {
    // So khớp trên bản gốc để một khóa ngắn không làm lộ phần còn lại
    // của khóa dài hơn, số thẻ, URL hoặc giá trị JSON chứa nó.
    final ranges = <(int, int)>[];
    for (final secret in known) {
      final value = secret.trim();
      if (value.length < 4) continue;
      for (final m in value.allMatches(text)) {
        ranges.add((m.start, m.end));
      }
    }
    for (final pattern in _patterns) {
      for (final m in pattern.allMatches(text)) {
        ranges.add((m.start, m.end));
      }
    }
    for (final pattern in _labelled) {
      for (final m in pattern.allMatches(text)) {
        if (m[2] == 'gì?' && m[1]!.trimRight().toLowerCase().endsWith(' là')) {
          continue;
        }
        final start = m.start + m[1]!.length;
        ranges.add((start, start + m[2]!.length));
      }
    }
    for (final m in _cardLike.allMatches(text)) {
      if (_luhn(m[0]!.replaceAll(RegExp(r'[ -]'), ''))) {
        ranges.add((m.start, m.end));
      }
    }
    if (ranges.isEmpty) return text;
    ranges.sort((a, b) => a.$1.compareTo(b.$1));
    final out = StringBuffer();
    var cursor = 0;
    for (final (start, end) in ranges) {
      if (start >= cursor) {
        out.write(text.substring(cursor, start));
        out.write(mask);
      }
      if (end > cursor) cursor = end;
    }
    return (out..write(text.substring(cursor))).toString();
  }

  static bool _luhn(String digits) {
    if (digits.length < 13 || digits.length > 19) return false;
    var sum = 0;
    var alt = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var n = digits.codeUnitAt(i) - 48;
      if (alt) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      sum += n;
      alt = !alt;
    }
    return sum % 10 == 0;
  }
}
