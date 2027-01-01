import 'dart:convert';

import 'package:moneyflow/command.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat_log/vietnamese_fold.dart';
import 'guess.dart';
import 'plan.dart';

/// Một cách nói người dùng đã bấm Làm. Số và tên việc được chừa chỗ, nên "canh
/// 15 phút 8 hiệp" cũng hiểu được "canh 20 phút 3 hiệp".
class LearnedPhrase {
  const LearnedPhrase(this.heard, this.pattern, this.command);

  static LearnedPhrase? load(Object? row) => switch (row) {
    {
      'heard': final String heard,
      'pattern': final String pattern,
      'command': final String command,
    } =>
      LearnedPhrase(heard, pattern, command),
    _ => null,
  };

  /// Câu gốc, chỉ để hiện trong Cài đặt.
  final String heard;
  final String pattern, command;

  Map<String, String> toJson() => {
    'heard': heard,
    'pattern': pattern,
    'command': command,
  };

  static const _title = '{t}';
  static final _dated = RegExp(r'\d/\d|ngày \d');
  static String _clean(String text) => Planner.normalize(
    composeVietnamese(text),
  ).replaceAll(RegExp(r'[{}]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  static String _heard(String text) => _clean(text)
      .replaceFirst(RegExp(r'(?: (?:nhé|nha|nhá|ạ|đi|với))+$'), '')
      .replaceAll(RegExp(r'\s*,\s*'), ' ');

  static LearnedPhrase? from(String heard, String command) {
    var said = _heard(heard), todo = _clean(command);
    if (said.isEmpty || said.length > 200 || said == todo) return null;
    final plan = Planner.parse(command, 0, DateTime.now());
    if (plan == null) return null;
    final step = plan.steps.length == 1 ? plan.steps.single : null;
    if (step?.kind == Kind.remind) {
      final title = _clean(step!.label);
      final at = RegExp('(?<=^| )${RegExp.escape(title)}(?= |\$)');
      if (title.length > 1 &&
          at.allMatches(said).length == 1 &&
          at.allMatches(todo).length == 1) {
        final open = said.replaceFirst(at, _title);
        // Mẫu chỉ còn một hai chữ sẽ khớp nhầm gần như mọi câu.
        if (RegExp(r'\p{L}+', unicode: true)
                .allMatches(open.replaceFirst(_title, ''))
                .length >=
            2) {
          said = open;
          todo = todo.replaceFirst(at, _title);
        }
      }
    }
    var slot = 0;
    final digits = RegExp(r'(?<![\d{])\d+(?![\d}])');
    for (final number in {for (final m in digits.allMatches(todo)) m[0]!}) {
      final at = RegExp('(?<![\\d{])$number(?![\\d}])');
      if (at.allMatches(said).length != 1 || at.allMatches(todo).length != 1) {
        continue;
      }
      said = said.replaceFirst(at, '{$slot}');
      todo = todo.replaceFirst(at, '{$slot}');
      slot++;
    }
    // "Thứ 6 này" thành một ngày cụ thể thì lần sau đã sai.
    if (_dated.hasMatch(todo) && step?.data['rule'] == null) return null;
    return LearnedPhrase(heard.trim(), said, todo);
  }

  /// Câu lệnh ứng với [text], hoặc null khi không khớp.
  String? apply(String text) {
    final slots = <String>[];
    final body = pattern.splitMapJoin(
      RegExp(r'\{(?:t|\d+)\}'),
      onMatch: (m) {
        slots.add(m[0]!);
        return m[0] == _title ? '(.{2,100}?)' : r'(\d{1,5})';
      },
      onNonMatch: RegExp.escape,
    );
    final found = RegExp('^$body\$').firstMatch(_heard(text));
    if (found == null) return null;
    var filled = command;
    for (final (i, slot) in slots.indexed) {
      filled = filled.replaceAll(slot, found[i + 1]!);
    }
    return Guess.usable(filled);
  }

  bool get open => pattern.contains(_title);
}

/// Các cách nói đã học, chỉ nằm trên điện thoại này.
abstract final class PhraseBook {
  static const _key = 'petserve.learned_phrases';
  static const maxPhrases = 100;

  static Future<List<LearnedPhrase>> list() async {
    final prefs = await SharedPreferences.getInstance();
    // App và Z nổi chạy hai engine riêng.
    await prefs.reload();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      return [
        for (final row in jsonDecode(raw) as List) ?LearnedPhrase.load(row),
      ];
    } on FormatException {
      return [];
    }
  }

  static Future<void> _save(List<LearnedPhrase> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(items));
  }

  static Future<void> learn(String heard, String command) async {
    try {
      final item = LearnedPhrase.from(heard, command);
      if (item == null) return;
      final items = await list()
        ..removeWhere((old) => old.pattern == item.pattern)
        ..insert(0, item);
      await _save(items.take(maxPhrases).toList());
    } catch (_) {
      // Chưa nhớ được thì lần sau hỏi AI lại. Việc vừa làm vẫn xong.
    }
  }

  static Future<void> forget(LearnedPhrase item) async => _save(
    await list()
      ..removeWhere((old) => old.pattern == item.pattern),
  );

  static Future<String?> find(String text) async {
    if (text.length > 200 || text.contains('\n')) return null;
    // Khoản thu chi rõ ràng luôn vào MoneyFlow.
    final money = MoneyCommand.parse(text);
    if (money != null && money.action != 'home') return null;
    try {
      final items = await list();
      for (final item in [
        ...items.where((p) => !p.open),
        ...items.where((p) => p.open),
      ]) {
        final command = item.apply(text);
        if (command != null) return command;
      }
    } catch (_) {
      // Không đọc được thì coi như chưa học câu nào.
    }
    return null;
  }
}
