/// Only a user's direct request may change how subsequent turns are routed.
abstract final class InterpreterMode {
  static String command(String text) => text
      .trim()
      .replaceFirst(
        RegExp(r'^(?:z(?:\s+ơi)?[,:!\s]+|bạn\s+)', caseSensitive: false),
        '',
      )
      .trim();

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

  static bool oneTurn(String text) => RegExp(
    r'^(?:hãy\s+)?(?:dịch|translate)\s+',
    caseSensitive: false,
  ).hasMatch(command(text));
}
