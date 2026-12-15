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
    // Khóa riêng dạng PEM.
    RegExp(
      r'-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(-----END [A-Z ]*PRIVATE KEY-----|$)',
    ),
  ];

  // "mật khẩu xxx", "password: xxx".
  static final RegExp _labelled = RegExp(
    r'(mật\s*khẩu|mat\s*khau|\bpassword|\bpasswd)(\s*(?:là|la|:|=)\s*|\s+)(\S+)',
    caseSensitive: false,
    unicode: true,
  );

  // Nhãn ngắn chỉ tính khi có dấu ":" hoặc "=": "mk: xxx", "pin=1234", "otp: 5678".
  static final RegExp _shortLabelled = RegExp(
    r'(\bmk|\bpass|\bpin|\botp)(\s*[:=]\s*)(\S+)',
    caseSensitive: false,
  );

  // 13–19 chữ số, có thể cách bằng dấu cách hoặc gạch.
  static final RegExp _cardLike = RegExp(r'(?<!\d)(?:\d[ \-]?){12,18}\d(?!\d)');

  /// Trả về [text] đã che. [known] là các chuỗi bí mật cụ thể của app
  /// (khóa đã lưu, token Hub, ID UltraViewer gần nhất…), che ở mọi chỗ.
  static String redact(String text, {Iterable<String> known = const []}) {
    var out = text;
    for (final secret in known) {
      final value = secret.trim();
      if (value.length < 4) continue;
      out = out.replaceAll(value, mask);
    }
    for (final pattern in _patterns) {
      out = out.replaceAll(pattern, mask);
    }
    for (final labelled in [_labelled, _shortLabelled]) {
      out = out.replaceAllMapped(
        labelled,
        (m) => m[3]!.startsWith('[đã') ? m[0]! : '${m[1]}${m[2]}$mask',
      );
    }
    out = out.replaceAllMapped(_cardLike, (m) {
      final digits = m[0]!.replaceAll(RegExp(r'[ \-]'), '');
      return _luhn(digits) ? mask : m[0]!;
    });
    return out;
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
