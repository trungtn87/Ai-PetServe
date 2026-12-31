import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/shared_memory/commands.dart';
import 'package:petserve/features/shared_memory/model.dart';
import 'package:petserve/features/shared_memory/scope.dart';
import 'package:petserve/features/shared_memory/select.dart';

void main() {
  final vectors = jsonDecode(
    File('test/fixtures/shared_memory_vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final t = vectors['now'] as int;
  final throwsIssue = throwsA(isA<SharedMemoryIssue>());

  test('bộ mẫu chung với Z Desk', () {
    for (final c in vectors['merge'] as List) {
      final a = MemoryItem.fromJson(c['a']), b = MemoryItem.fromJson(c['b']);
      expect(mergeMemory(a, b).toJson(), c['expect'], reason: c['name']);
      expect(mergeMemory(b, a).toJson(), c['expect'], reason: c['name']);
    }
    for (final c in vectors['mergeAll'] as List) {
      final r = mergeMemories(
        mine: parseMemoryItems(c['mine']),
        theirs: parseMemoryItems(c['theirs']),
        now: c['now'] as int,
        mySync: c['mySync'] as int,
        theirSync: c['theirSync'] as int,
      );
      expect([for (final i in r.items) i.id], c['items'], reason: c['name']);
      expect([for (final i in r.review) i.id], c['review'], reason: c['name']);
    }
    for (final c in vectors['digest'] as List) {
      expect(memoryDigest(parseMemoryItems(c['items'])), c['hash']);
    }
    final items = parseMemoryItems(vectors['selectItems']);
    for (final c in vectors['select'] as List) {
      final picked = selectMemories(items, c['query'] as String, t).items;
      expect([for (final i in picked) i.id], c['ids'], reason: c['query']);
    }
    for (final c in vectors['refusal'] as List) {
      expect(
        memoryRefusal(c['text'] as String) != null,
        c['refused'],
        reason: c['text'],
      );
    }
  });

  test('thêm, sửa, ghim, quên, lấy lại và câu bị từ chối', () {
    var r = MemoryEdits(
      const [],
      t,
    ).add('  Báo cáo   tuần dưới 80 từ ', MemoryKind.how);
    expect(r.item.text, 'Báo cáo tuần dưới 80 từ');
    expect(
      MemoryEdits(
        r.items,
        t,
      ).add('báo cáo tuần dưới 80 từ', MemoryKind.how).items,
      hasLength(1),
    );
    final id = r.item.id;
    for (final text in [
      '',
      'x' * 301,
      'mật khẩu wifi là hoa-sen-88',
      'thẻ 4111 1111 1111 1111',
      'OTP 123456',
      'khóa AIza${'a' * 35}',
      'hôm nay chi 50k cà phê',
      'cân nặng 70kg',
    ]) {
      expect(
        () => MemoryEdits(r.items, t).add(text, MemoryKind.how),
        throwsIssue,
        reason: text,
      );
      expect(() => MemoryEdits(r.items, t).edit(id, text: text), throwsIssue);
    }
    r = MemoryEdits(r.items, t + 1).forget(id);
    expect(() => MemoryEdits(r.items, t + 2).pin(id, true), throwsIssue);
    const day = 86400000;
    final back = MemoryEdits(r.items, t + 6 * day).restore(id).item;
    expect((back.gen, back.state), (1, MemoryState.on));
    expect(tidyMemories(r.items, t + 8 * day).single.text, '');
    expect(
      () => MemoryEdits(
        tidyMemories(r.items, t + 8 * day),
        t + 8 * day,
      ).restore(id),
      throwsIssue,
    );
    expect(tidyMemories(r.items, t + 182 * day), isEmpty);
    final now = MemoryEdits(
      const [],
      t,
    ).add('Đang chờ bản mới', MemoryKind.now);
    expect(
      selectMemories(now.items, 'bản mới', t + 13 * day).items,
      hasLength(1),
    );
    expect(selectMemories(now.items, 'bản mới', t + 15 * day).items, isEmpty);
    var items = <MemoryItem>[];
    for (var i = 0; i < 4; i++) {
      items = MemoryEdits(
        items,
        t,
      ).add('$i ${'chữ ' * 70}', MemoryKind.how).items;
    }
    expect(() {
      for (final i in List.of(items)) {
        items = MemoryEdits(items, t).pin(i.id, true).items;
      }
    }, throwsIssue);
  });

  test('N8: 300 mục giả, phần gửi AI không quá 2.000 ký tự', () {
    var items = <MemoryItem>[];
    for (var i = 0; i < 299; i++) {
      items = MemoryEdits(items, t)
          .add(
            'Ghi chú số $i về dự án mẫu ${'nội dung dài ' * 18}',
            i < 5 ? MemoryKind.me : MemoryKind.project,
          )
          .items;
    }
    items = MemoryEdits(
      items,
      t,
    ).add('Máy bay trực thăng sơn màu cam', MemoryKind.project).items;
    expect(
      () => MemoryEdits(items, t).add('mục 301', MemoryKind.how),
      throwsIssue,
    );
    final s = selectMemories(items, 'truc thang mau gi, du an mau noi dung', t);
    expect(s.text.length, lessThanOrEqualTo(maxMemorySection));
    expect(s.text, contains('trực thăng sơn màu cam'));
    expect(s.overflow, isTrue);
  });

  test('ghép ngẫu nhiên thì hai máy giống hệt nhau', () {
    final random = Random(7);
    for (var round = 0; round < 40; round++) {
      var mine = <MemoryItem>[], theirs = <MemoryItem>[];
      var now = t;
      // Phía PC dùng đúng phép sửa của điện thoại rồi đổi sang bộ đếm của PC.
      List<MemoryItem> asDesk(List<MemoryItem> old, MemoryEdit e) => [
        for (final i in e.items)
          if (i.id != e.item.id)
            i
          else
            MemoryItem(
              id: i.id,
              gen: i.gen,
              p: old.where((o) => o.id == i.id).firstOrNull?.p ?? 0,
              d: (old.where((o) => o.id == i.id).firstOrNull?.d ?? 0) + 1,
              at: i.at,
              by: MemorySide.desk,
              from: i.from,
              kind: i.kind,
              text: i.text,
              pin: i.pin,
              state: i.state,
              until: i.until,
              alt: i.alt,
            ),
      ];
      for (var step = 0; step < 40; step++) {
        now += random.nextInt(1000);
        final phone = random.nextBool();
        final items = phone ? mine : theirs;
        final edits = MemoryEdits(items, phone ? now : now - 60000);
        final old = items.isEmpty ? null : items[random.nextInt(items.length)];
        final MemoryEdit e;
        switch (random.nextInt(5)) {
          case _ when old != null && !old.live:
            e = edits.restore(old.id);
          case 1 when old != null:
            e = edits.forget(old.id);
          case 2 when old != null:
            e = edits.edit(old.id, text: 'sửa $round $step');
          case 3:
            mine = mergeMemories(
              mine: mine,
              theirs: theirs,
              now: now,
              mySync: 0,
              theirSync: 0,
            ).items;
            continue;
          default:
            e = edits.add('câu $round $step', MemoryKind.how);
        }
        if (phone) {
          mine = e.items;
        } else {
          theirs = asDesk(theirs, e);
        }
      }
      final a = mergeMemories(
        mine: mine,
        theirs: theirs,
        now: now,
        mySync: 0,
        theirSync: 0,
      ).items;
      final b = mergeMemories(
        mine: theirs,
        theirs: mine,
        now: now,
        mySync: 0,
        theirSync: 0,
      ).items;
      expect(jsonEncode(a), jsonEncode(b));
    }
  });

  test('lệnh nhớ, hỏi, quên có dấu và không dấu', () {
    for (final (input, text) in [
      ('Nhớ giúp mình: báo cáo tuần dưới 80 từ', 'báo cáo tuần dưới 80 từ'),
      ('nho giup minh bao cao tuan duoi 80 tu', 'bao cao tuan duoi 80 tu'),
      ('Ghi nhớ mình thích trả lời ngắn', 'mình thích trả lời ngắn'),
      ('Ghi nhớ giúp mình: Đang chờ bản mới', 'Đang chờ bản mới'),
      ('Z nhớ là 22Mau dùng Flutter', '22Mau dùng Flutter'),
      ('Z ơi, ghi nhớ: gọi mình là Trung', 'gọi mình là Trung'),
      ('Nhớ giúp mình:', ''),
    ]) {
      expect(
        MemoryCommand.parse(input),
        isA<Remember>().having((c) => c.text, 'text', text),
        reason: input,
      );
    }
    for (final (input, topic) in [
      ('Z nhớ gì về 22Mau?', '22Mau'),
      ('z nho gi ve bao cao tuan', 'bao cao tuan'),
      ('Z nhớ những gì', ''),
      ('Z nhớ gì?', ''),
    ]) {
      expect(
        MemoryCommand.parse(input),
        isA<AskMemory>().having((c) => c.topic, 'topic', topic),
        reason: input,
      );
    }
    for (final (input, topic) in [
      ('Quên chuyện báo cáo tuần đi', 'báo cáo tuần đi'),
      ('quen chuyen TNT.Hub', 'TNT.Hub'),
      ('Z quên điều về màn ví.', 'màn ví'),
    ]) {
      expect(
        MemoryCommand.parse(input),
        isA<ForgetMemory>().having((c) => c.topic, 'topic', topic),
        reason: input,
      );
    }
    for (final input in [
      'Nhắc mình 8 giờ tối họp',
      'nhớ mua sữa',
      'Quên mật khẩu rồi',
      'Hôm nay làm gì?',
      'ghi chú riêng: nhớ là mai nghỉ',
      'Z ơi mấy giờ rồi',
      'đừng quên chuyện hôm qua',
    ]) {
      expect(MemoryCommand.parse(input), isNull, reason: input);
    }
  });

  test('đoán nhóm và tách ghi nhớ cũ thành từng điều', () {
    expect(MemoryCommand.guess('Đang chờ thử bản mới'), MemoryKind.now);
    expect(MemoryCommand.guess('Tên mình là Trung'), MemoryKind.me);
    expect(MemoryCommand.guess('Dự án Mẫu dùng Flutter'), MemoryKind.project);
    expect(MemoryCommand.guess('Trả lời ngắn gọn'), MemoryKind.how);
    final old = splitLegacy(
      'Hồ sơ mẫu: 1. Tên mình là An. 2. Dự án Mẫu A dùng Flutter; Dự án Mẫu B đã dừng\n'
      '- Trả lời ngắn gọn\n- Mật khẩu wifi là hoa-sen-88\n- Trả lời ngắn gọn.',
    );
    expect(
      [for (final i in old.items) i.text],
      [
        'Hồ sơ mẫu:',
        'Tên mình là An',
        'Dự án Mẫu A dùng Flutter',
        'Dự án Mẫu B đã dừng',
        'Trả lời ngắn gọn',
      ],
    );
    expect(old.skipped, 1);
    final long = splitLegacy('Câu rất dài không có dấu chấm ' * 30);
    expect(long.items.every((i) => i.text.length <= maxMemoryText), isTrue);
  });
}
