import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';

import 'helpers.dart';
import 'phase9b_campaign_test.dart' hide main;

void main() {
  test('11 · Bốn tiến trình riêng từ bài 5 đến Chương 60 có bản đồ', () {
    final last = ChapterReport(loadChapter(), compare: false).experts.last.game;
    final fixed = campaign(Strategy.fixed, last, maps: true);
    final fresh = campaign(Strategy.fixedNew, last, maps: true);
    final skilled = campaign(Strategy.skilled, last, maps: true);
    final normal = campaign(Strategy.normal, last, maps: true);
    // ignore: avoid_print
    print(
      'Thường thắng đầu ${normal.firstWins}/245 · Cố định 3★ đầu ${fixed.count}/245 · Cố định có tháp mới 3★ đầu ${fresh.count}/245 · Giỏi 3★ trong 3 lượt ${skilled.count}/245',
    );
    // ignore: avoid_print
    print(
      'Bản đồ | Chương | Thường thắng đầu | Cố định 3★ đầu (cũ / mới) | Giỏi 3★ ≤3 | Lượt tối đa (thường / cố định / mới / giỏi)',
    );
    for (final m in MapLayout.values) {
      // ignore: avoid_print
      print(
        '${m.label} | ${skilled.layouts[m] ?? 0} | ${normal.mapSuccesses[m] ?? 0}/${normal.mapLevels[m] ?? 0} | ${fixed.mapSuccesses[m] ?? 0} / ${fresh.mapSuccesses[m] ?? 0} | ${skilled.mapSuccesses[m] ?? 0} | ${normal.mapMost[m]} / ${fixed.mapMost[m]} / ${fresh.mapMost[m]} / ${skilled.mapMost[m]}',
      );
    }
    for (final (name, r) in [
      ('Thường', normal),
      ('Cố định', fixed),
      ('Cố định mới', fresh),
      ('Giỏi', skilled),
    ]) {
      // ignore: avoid_print
      print(
        '$name · nhiều nhất ${r.maxAttempts} lượt ở bài ${r.hardest} · kẹt ${r.stuck}',
      );
    }
    for (final (name, r) in [
      ('Thường', normal),
      ('Cố định', fixed),
      ('Cố định mới', fresh),
      ('Giỏi', skilled),
    ]) {
      expect(r.total.values.reduce((a, b) => a + b), 245);
      expect(r.layouts.values.reduce((a, b) => a + b), 49);
      expect(r.layouts.keys, containsAll(MapLayout.values));
      expect(r.stuck, isEmpty, reason: name);
      // Đội cố định không đổi tháp chỉ để đo sao, lượt gỡ của nó ghi trong bảng.
      if (r == fixed) continue;
      for (final m in MapLayout.values) {
        expect(r.mapMost[m], lessThanOrEqualTo(3), reason: '$name ${m.label}');
      }
    }
    expect(normal.firstWins * 100, inInclusiveRange(40 * 245, 70 * 245));
    expect(fixed.count * 100, lessThanOrEqualTo(60 * 245));
    expect(fresh.count * 100, lessThanOrEqualTo(60 * 245));
    expect(skilled.count * 100, greaterThanOrEqualTo(90 * 245));
    for (final m in MapLayout.values) {
      expect(
        (skilled.mapSuccesses[m] ?? 0) * 100,
        greaterThanOrEqualTo(85 * skilled.mapLevels[m]!),
        reason: m.label,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 15)));
}
