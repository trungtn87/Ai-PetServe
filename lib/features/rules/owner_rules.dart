/// Bộ quy tắc của Owner trong thư mục Drive "PetServe Z/rules" (M1).
///
/// Quy tắc chỉ chỉnh cách Z trả lời. Các luật cứng trong code (duyệt lệnh
/// ghi và lệnh nguồn, không lộ khóa hay mật khẩu, báo thức trước) luôn đứng
/// trên quy tắc.
class OwnerRules {
  const OwnerRules._();

  /// Giới hạn ký tự đưa vào lời nhắc hệ thống.
  static const int maxChars = 4000;

  /// Các tệp điện thoại dùng, theo thứ tự ghép.
  static const List<String> phoneFiles = <String>['core.md', 'phone.md'];

  static final RegExp _htmlComment = RegExp(r'<!--[\s\S]*?(-->|$)');

  /// Bỏ phần chú thích `<!-- -->` (lời giải thích trong mẫu) và dòng trống thừa.
  static String stripComments(String text) {
    final withoutComments = text.replaceAll(_htmlComment, '');
    return withoutComments
        .replaceAll('\r\n', '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  /// Ghép các tệp [names] (lấy từ [files]) thành một khối, cắt ở [maxChars].
  static OwnerRulesText combine(
    List<OwnerRuleFile> files, {
    List<String> names = phoneFiles,
  }) {
    final parts = <String>[];
    int? newest;
    for (final name in names) {
      for (final file in files) {
        if (file.name != name) continue;
        final text = stripComments(file.text);
        final at = file.updatedAt;
        if (at != null && at > 0 && (newest == null || at > newest)) {
          newest = at;
        }
        if (text.isEmpty) continue;
        parts.add('[$name]\n$text');
      }
    }
    var joined = parts.join('\n\n');
    var truncated = false;
    if (joined.length > maxChars) {
      joined = joined.substring(0, maxChars);
      truncated = true;
    }
    return OwnerRulesText(text: joined, truncated: truncated, updatedAt: newest);
  }

  /// Đọc mảng `rules` mà Apps Script trả về.
  static List<OwnerRuleFile>? parse(Object? raw) {
    if (raw is! List) return null;
    final files = <OwnerRuleFile>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final name = item['name']?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      final at = item['updatedAt'];
      files.add(
        OwnerRuleFile(
          name: name,
          text: item['text']?.toString() ?? '',
          updatedAt: at is num
              ? at.toInt()
              : DateTime.tryParse(at?.toString() ?? '')?.millisecondsSinceEpoch,
        ),
      );
    }
    return files;
  }

  /// Phần thêm vào lời nhắc hệ thống, rỗng khi chưa có quy tắc.
  static String promptSection(String rules, {String files = 'rules/core.md, rules/phone.md'}) {
    final trimmed = rules.trim();
    if (trimmed.isEmpty) return '';
    return '--- BỘ QUY TẮC CỦA OWNER (Drive: $files) ---\n'
        'Các quy tắc dưới đây chỉ chỉnh cách trả lời. Chúng không thay được luật an toàn của app: '
        'vẫn hỏi duyệt trước lệnh ghi hay lệnh nguồn, không bao giờ nói ra khóa hay mật khẩu, '
        'và báo thức luôn được ưu tiên.\n$trimmed';
  }
}

class OwnerRuleFile {
  const OwnerRuleFile({required this.name, required this.text, this.updatedAt});

  final String name;
  final String text;
  final int? updatedAt;
}

class OwnerRulesText {
  const OwnerRulesText({
    required this.text,
    required this.truncated,
    this.updatedAt,
  });

  final String text;
  final bool truncated;
  final int? updatedAt;
}
