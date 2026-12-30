/// Only a user's direct request may change how subsequent turns are routed.
abstract final class InterpreterMode {
  // Google usually writes the name as it is read aloud in the training screen.
  static final greeting = RegExp(
    r'^(?:z(?:\s+ơi)?|(?:z[eé]t|d[eé]t)\s+[oơ]i|ơi)[,:!\s]+',
    caseSensitive: false,
  );
  static final _you = RegExp(r'^bạn\s+', caseSensitive: false);

  static String command(String text) {
    final line = text.trim();
    final called = line.replaceFirst(greeting, '');
    return (called == line ? line.replaceFirst(_you, '') : called).trim();
  }

  // "Dịch vụ rửa xe" is a purchase. "Dịch vụ án này sang tiếng Anh" is not.
  static bool _service(String text) =>
      RegExp(r'^(?:hãy\s+)?dịch\s+vụ(?:\s|$)', caseSensitive: false)
          .hasMatch(text) &&
      !RegExp(r'\s(?:sang|ra|qua)\s+tiếng\s', caseSensitive: false)
          .hasMatch(text);

  static bool stops(String text) => RegExp(
    r'^(?:dừng|(?:dừng|ngừng|tắt|thoát)\s+(?:chế độ\s+)?(?:phiên dịch|dịch))[.!]?$',
    caseSensitive: false,
  ).hasMatch(command(text));

  static String? after(String? current, String text) {
    final input = command(text);
    if (current != null && stops(text)) return null;
    if (RegExp(
      r'^(?:(?:hãy|giúp mình|giúp tôi|từ giờ)\s+)*(?:(?:làm|làm giúp mình|làm giúp tôi|đóng vai|bật|vào|chuyển sang)\s+(?:chế độ\s+)?(?:một\s+)?phiên dịch|phiên dịch\s+(?:cho|giúp|hai chiều)|dịch\s+(?:hai chiều|cho đoạn chat|các câu tiếp theo))',
      caseSensitive: false,
    ).hasMatch(input)) {
      return input;
    }
    if (current != null) {
      final change = RegExp(
        r'^(?:đổi|chuyển)\s+sang\s+tiếng\s+',
        caseSensitive: false,
      );
      final pair = RegExp(
        r'^(?:tiếng\s+)?[\p{L} ]{1,25}\s*[-–↔]\s*(?:tiếng\s+)?[\p{L} ]{1,25}[.!]?$',
        unicode: true,
      );
      if (change.hasMatch(input) || pair.hasMatch(input)) {
        return '${current.split('\n').first}\n$input';
      }
    }
    return current;
  }

  static bool oneTurn(String text) {
    final line = command(text);
    return !_service(line) &&
        RegExp(r'^(?:hãy\s+)?(?:dịch|translate)\s+', caseSensitive: false)
            .hasMatch(line);
  }

  static bool service(String text) => _service(command(text));
}
