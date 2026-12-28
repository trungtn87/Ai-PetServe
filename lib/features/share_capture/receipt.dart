import '../chat_log/vietnamese_fold.dart';
import '../personal_memory/note_store.dart';

/// Conservative, local hints. No OCR string is ever interpreted as a command.
class ReceiptHints {
  const ReceiptHints({this.shop, this.day, this.total});
  final String? shop, day;
  final int? total;
  bool get empty => shop == null && day == null && total == null;

  static ReceiptHints read(String text) {
    final names = <String>{};
    final dates = <String>{};
    final amounts = <int>{};
    for (final raw in text.split('\n')) {
      final line = foldVietnamese(raw.trim());
      if (RegExp(r'^(?:cua hang|sieu thi|nha sach|nha thuoc|quan|cong ty)\s+\S')
              .hasMatch(line) &&
          raw.trim().length <= 100) {
        names.add(raw.trim());
      }
      for (final m in RegExp(
        r'\b(\d{1,2})[/-](\d{1,2})[/-](\d{4})\b',
      ).allMatches(line)) {
        final year = int.parse(m[3]!),
            month = int.parse(m[2]!),
            day = int.parse(m[1]!);
        final date = DateTime.utc(year, month, day);
        if (year >= 1900 &&
            year <= 2199 &&
            date.month == month &&
            date.day == day) {
          dates.add(date.toIso8601String().split('T').first);
        }
      }
      final total = RegExp(
        r'^(?:tong tien(?: thanh toan)?|tong cong|can thanh toan|thanh tien)\s*:?\s*(\d{1,3}(?:[., ]\d{3})+|\d+)\s*(?:d|vnd|₫)?$',
      ).firstMatch(line);
      if (total != null) {
        final amount = int.tryParse(total[1]!.replaceAll(RegExp(r'\D'), ''));
        if (amount != null && amount > 0) amounts.add(amount);
      }
    }
    return ReceiptHints(
      shop: names.singleOrNull,
      day: dates.singleOrNull,
      total: amounts.singleOrNull,
    );
  }

  NoteFields draft(String text) =>
      NoteFields(title: shop ?? '', body: text, day: day);
}
