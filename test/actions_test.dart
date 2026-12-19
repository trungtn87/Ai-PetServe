import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/features/actions/action_card.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/sqlite_memory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const example = 'Z, anh đổ xăng 100k và mai 8 giờ sáng nhắc anh bảo dưỡng xe.';
Plan parse(String text) => Planner.parse(text, 0, DateTime.now())!;
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  for (final (input, kind, amount) in [
    ('mua trà sữa mười hai nghìn và bật nhạc', Kind.expense, 12000),
    ('thu lương mười một triệu và mở nhạc', Kind.income, 11000000),
    ('chi hai mươi lăm nghìn và bật nhạc', Kind.expense, 25000),
    ('chi một trăm hai mươi tư ngàn và bật nhạc', Kind.expense, 124000),
  ]) {
    test('spoken amount in "$input"', () {
      final steps = parse(input).steps;
      expect(steps.map((step) => step.kind), [kind, Kind.music]);
      expect(steps.first.data['amount'], amount);
    });
  }

  test('spoken numbers from 11 to 99 keep both digits', () {
    const tens = [
      '',
      'mười',
      'hai mươi',
      'ba mươi',
      'bốn mươi',
      'năm mươi',
      'sáu mươi',
      'bảy mươi',
      'tám mươi',
      'chín mươi',
    ];
    const ones = [
      '',
      'mốt',
      'hai',
      'ba',
      'bốn',
      'lăm',
      'sáu',
      'bảy',
      'tám',
      'chín',
    ];
    for (var n = 11; n <= 99; n++) {
      final unit = n == 11 ? 'một' : ones[n % 10];
      final words = '${tens[n ~/ 10]} $unit'.trim();
      expect(Planner.normalize('$words giây'), '$n giây', reason: words);
    }
  });

  test('spoken numbers are converted only with a supported unit', () {
    expect(Planner.normalize('mười chín giờ ba mươi phút'), '19 giờ 30 phút');
    expect(Planner.normalize('mười hai hộp'), 'mười hai hộp');
  });

  test('money, date and follow-up edits stay separate', () {
    final p = Planner.parse(example, 0, DateTime(2026, 8, 12, 14))!;
    expect(p.steps.map((s) => s.kind), [Kind.expense, Kind.remind]);
    expect(p.steps.first.data['amount'], 100000);
    expect(p.steps.last.label, 'bảo dưỡng xe');
    expect(p.steps.last.at, DateTime(2026, 8, 13, 8));
    expect(p.correct('Nhầm, tiền xăng 120k.'), isNull);
    expect(p.steps.first.data['amount'], 120000);
    expect(p.correct('Đổi sang 9 giờ sáng.'), isNull);
    expect(p.steps.last.at, DateTime(2026, 8, 13, 9));
    expect(p.correct('Chỉ nhắc thôi, không cần ghi tiền.'), isNull);
    expect(p.chosen.single.kind, Kind.remind);
    expect(p.correct('ok'), isNotNull);
  });
  test('preserves decimal currency, compound nouns and speech numerals', () {
    expect(
      parse('mua bánh và sữa 70k rồi mở nhạc').steps.first.data['amount'],
      70000,
    );
    expect(
      parse('chi 1,5 triệu và tạm dừng nhạc').steps.first.data['amount'],
      1500000,
    );
    expect(
      parse('đổ xăng một trăm nghìn, mai tám rưỡi sáng nhắc anh gọi thợ')
          .steps
          .last
          .at!
          .minute,
      30,
    );
    expect(
      parse('ghi 100k tiền xăng, mai 8 giờ sáng nhắc bảo dưỡng xe')
          .steps
          .length,
      2,
    );
    expect(parse('mở nhạc, đếm ngược 10 phút và xem báo thức').steps.length, 3);
    expect(Planner.parse('Sáng nay ăn phở 45k', 0, DateTime.now()), isNull);
  });
  test(
    'no silent partial batch, negation, translation or remote forwarding',
    () {
      expect(
        parse('Đừng ghi tiền xăng, chỉ nhắc bảo dưỡng xe').steps.single.kind,
        Kind.remind,
      );
      expect(
        parse('nếu nhận lương 10 triệu thì mua xe và mở nhạc').chosen,
        isEmpty,
      );
      expect(
        parse('mở nhạc, bài sau, bài trước, đếm ngược 5 phút').chosen,
        isEmpty,
      );
      expect(parse('Dịch câu “mua xăng 100k” sang tiếng Anh').chosen, isEmpty);
      expect(
        Planner.parse(example, 0, DateTime.now(), interpreter: true)!.chosen,
        isEmpty,
      );
      expect(
        Planner.parse(example, 0, DateTime.now(), enabled: false)!.chosen,
        isEmpty,
      );
      final mixed = Planner.parse(
        'chi 20k và máy tính mở báo cáo',
        0,
        DateTime.now(),
        desk: true,
      )!;
      expect(mixed.steps.last.kind, Kind.desk);
      expect(mixed.steps.last.checked, isFalse);
      expect(mixed.steps.last.label, isNot(contains('20k')));
    },
  );
  test('negation after a time or polite prefix skips only that command', () {
    for (final input in [
      'Mai đừng nhắc anh 8 giờ sáng',
      'Hôm nay không cần nhắc Mẫu A lúc 8 giờ sáng',
      'Làm ơn đừng nhắc anh gọi lại lúc 8 giờ sáng',
    ]) {
      expect(parse(input).chosen, isEmpty, reason: input);
    }
    final plan = parse('Sáng nay không ghi mua phở 50k và bật nhạc');
    expect(plan.steps.single.kind, Kind.music);
    expect(plan.chosen.single.kind, Kind.music);
    final reversed = parse('Bật nhạc và sáng nay không ghi mua phở 50k');
    expect(reversed.steps.single.kind, Kind.music);
  });

  test('negation in the reminder body stays in the title', () {
    final step = parse('Nhắc anh không quên mang chìa khóa lúc 8 giờ sáng')
        .chosen
        .single;
    expect(step.kind, Kind.remind);
    expect(step.label, 'không quên mang chìa khóa');
    expect(step.data['localTime'], '08:00');
    expect(step.ready, isTrue);
    final reminder = parse('Nhắc anh không ghi nhầm tên lúc 8 giờ sáng');
    expect(reminder.chosen.single.label, 'không ghi nhầm tên');
  });

  test('period corrections keep the draft date and minutes', () {
    final now = DateTime(2026, 8, 12, 14);
    final noon = Planner.parse('Nhắc anh họp mai lúc 11 giờ 30', 0, now)!;
    expect(noon.correct('trưa'), isNull);
    expect(noon.steps.single.at, DateTime(2026, 8, 13, 11, 30));
    expect(noon.steps.single.ready, isTrue);

    final evening = Planner.parse('Nhắc anh họp mai lúc 20:00', 0, now)!;
    expect(evening.correct('sáng'), isNull);
    expect(evening.steps.single.at, DateTime(2026, 8, 13, 8));
    expect(evening.correct('đêm'), isNull);
    expect(evening.steps.single.at, DateTime(2026, 8, 13, 20));
  });

  test('midnight corrections only advance an undated reminder once', () {
    final now = DateTime(2026, 12, 31, 14);
    final plan = Planner.parse('Nhắc anh họp lúc 12 giờ', 0, now)!;
    expect(plan.correct('đêm'), isNull);
    expect(plan.steps.single.at, DateTime(2027, 1, 1));
    expect(plan.correct('12 giờ tối'), isNull);
    expect(plan.steps.single.at, DateTime(2027, 1, 1));

    final dated = Planner.parse('Nhắc anh họp ngày 31/12 lúc 12 giờ', 0, now)!;
    expect(dated.correct('đêm'), isNull);
    expect(dated.steps.single.at, DateTime(2026, 12, 31));
  });

  test('recurring corrections preview from plan creation', () {
    final now = DateTime(2026, 8, 12, 14);
    final plan = Planner.parse('Nhắc anh họp mỗi ngày lúc 8 giờ tối', 0, now)!;
    expect(plan.correct('sáng'), isNull);
    expect(plan.steps.single.at, DateTime(2026, 8, 13, 8));
  });

  test('asks for missing period, relative reminder and count down', () {
    final at = DateTime(2026, 8, 12, 14);
    final p = Planner.parse('Mai 8 giờ nhắc anh đi làm', 0, at)!;
    expect(p.steps.single.ready, isFalse);
    expect(p.correct('tối'), isNull);
    expect(p.steps.single.at, DateTime(2026, 8, 13, 20));
    expect(
      Planner.parse(
        'Nhắc mình kiểm tra báo cáo sau 30 phút',
        0,
        at,
      )!.steps.single.at,
      DateTime(2026, 8, 12, 14, 30),
    );
    expect(
      parse('bật nhạc và đếm ngược 1 phút 30 giây').steps.last.data['seconds'],
      90,
    );
  });

  test(
    'two windows share a private slot and stale sessions cannot confirm',
    () async {
      final dir = await Directory.systemTemp.createTemp('z-slot');
      final repo = SqliteMemoryRepository(customPath: '${dir.path}/chat.db');
      final a = ActionSlot(repo);
      final b = ActionSlot(SqliteMemoryRepository(customPath: repo.customPath));
      try {
        final p = parse(example);
        expect(await a.swap(null, p), isTrue);
        final old = (await b.read()).$2!;
        final edited = p.copy()..correct('120k');
        expect(await a.swap(p, edited), isTrue);
        expect(await b.swap(old, old.copy()), isFalse);
        expect(await repo.countMessages(), 0);
        expect(await repo.sessions(), isEmpty);
        await repo.clearHistory();
        expect((await b.read()).$2, isNull);
        expect(await a.swap(edited, edited.copy()), isFalse);
        await a.enable(false);
        expect((await b.read()).$1, isFalse);
      } finally {
        await repo.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test('dictation without commas, follow-up clock keeps original day', () {
    final spoken = parse(
      'Hôm nay anh đổ xăng một trăm nghìn mai tám giờ sáng nhắc anh đi bảo dưỡng xe',
    );
    expect(spoken.steps.map((s) => s.kind), [Kind.expense, Kind.remind]);
    expect(spoken.steps.first.data['amount'], 100000);
    final p = Planner.parse(
      'Nhắc anh mai đi khám',
      0,
      DateTime(2026, 8, 12, 15),
    )!;
    expect(p.steps.single.ready, isFalse);
    expect(p.correct('tám rưỡi sáng'), isNull);
    expect(p.steps.single.at, DateTime(2026, 8, 13, 8, 30));
  });

  test(
    'ambiguous edits and financial Desk clauses never send automatically',
    () {
      final p = parse('Mua bánh 40k và uống trà 20k');
      expect(p.correct('sửa thành 30k'), isNotNull);
      expect(p.steps.map((s) => s.data['amount']), [40000, 20000]);
      expect(
        parse('bật nhạc và máy tính tổng hợp tiền lương 10 triệu')
            .steps
            .last
            .kind,
        Kind.unknown,
      );
      expect(parse('nhắc kiểm tra mỗi tuần').chosen, isEmpty);
      expect(
        parse('nhắc anh sau 5 phút gọi mẹ và ghi nhớ anh thích trà')
            .steps
            .last
            .kind,
        Kind.memory,
      );
    },
  );

  group('local execution', () {
    late MoneyStore db;
    late ActionSlot slot;
    late ActionRunner runner;
    late Plan p;
    late List<Json> reminders;
    var mode = 'blocked';
    var settingsOpened = 0;
    const channel = MethodChannel('test/z-actions');
    setUp(() async {
      db = MoneyStore.memory();
      await db.addBook('Test');
      await db.addAccount(
        (await db.books()).single['id'],
        'Ví',
        AccountKind.cash,
      );
      reminders = [];
      mode = 'blocked';
      settingsOpened = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'putReminder') {
              if (mode == 'past') return mode;
              reminders.add(Map<String, dynamic>.from(call.arguments));
              return mode;
            }
            if (call.method == 'reminderSettings') {
              settingsOpened++;
              return null;
            }
            if (call.method == 'listReminders') return reminders;
            if (call.method == 'moneyChanged') return null;
            throw StateError(call.method);
          });
      slot = ActionSlot(InMemoryChatRepository());
      runner = ActionRunner(
        slot,
        ledger: db,
        platform: AlarmPlatform(channel: channel),
      );
      p = parse(example);
      p.steps.first.data.addAll((await runner.sources(p.steps.first)).single);
      expect(await slot.swap(null, p), isTrue);
    });
    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await db.close();
    });
    test('concurrent confirms save a blocked reminder only once', () async {
      await Future.wait([runner.run(p, (_) {}), runner.run(p.copy(), (_) {})]);
      final saved = (await slot.read()).$2!;
      expect(saved.steps.first.result, contains('Đã ghi'));
      expect(saved.steps.last.stage, Stage.done);
      expect(saved.chosen, isEmpty);
      expect(reminders.single['id'], p.steps.last.id);
      expect(await db.rows('SELECT * FROM transactions'), hasLength(1));
      mode = 'exact';
      await runner.run(saved, (_) {});
      expect((await slot.read()).$2!.steps.last.stage, Stage.done);
      expect(reminders, hasLength(1));
      expect(await db.rows('SELECT * FROM transactions'), hasLength(1));
      expect(
        await db.rows('SELECT * FROM transactions WHERE id=?', [
          p.steps.first.id,
        ]),
        hasLength(1),
      );
    });
    testWidgets('blocked reminder offers settings and no retry or cancel', (
      tester,
    ) async {
      final single = p.copy()..correct('chỉ nhắc thôi');
      expect(await slot.swap(p, single), isTrue);
      await runner.run(single, (_) {});
      final saved = (await slot.read()).$2!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActionCard(
              plan: saved,
              runner: runner,
              locked: false,
              onEdit: (_) {},
              onRun: () {},
              onClose: () {},
              onDesk: (_) {},
              onMemory: (_) {},
            ),
          ),
        ),
      );
      expect(
        find.text('Đã lưu việc, nhưng thông báo đang tắt.'),
        findsOneWidget,
      );
      expect(find.text('Sửa hoặc hủy trong màn Việc'), findsOneWidget);
      expect(find.text('Xong'), findsOneWidget);
      expect(find.text('Hủy'), findsNothing);
      expect(find.byKey(const Key('confirm-actions')), findsNothing);
      await tester.tap(find.text('Mở cài đặt thông báo'));
      await tester.pump();
      expect(settingsOpened, 1);
      expect(reminders, hasLength(1));
    });
    test('only an unsaved past reminder can be retried in the batch', () async {
      mode = 'past';
      await runner.run(p, (_) {});
      final saved = (await slot.read()).$2!;
      expect(saved.chosen.single.stage, Stage.retry);
      expect(reminders, isEmpty);
      mode = 'exact';
      await runner.run(saved, (_) {});
      expect((await slot.read()).$2!.steps.last.stage, Stage.done);
      expect(reminders, hasLength(1));
      expect(await db.rows('SELECT * FROM transactions'), hasLength(1));
    });
    test(
      'recovery recognizes a saved blocked reminder without replay',
      () async {
        final interrupted = p.copy();
        final step = interrupted.steps.last;
        step.stage = Stage.running;
        step.data['started'] = DateTime.now().millisecondsSinceEpoch - 50000;
        expect(await slot.swap(p, interrupted), isTrue);
        reminders.add({
          'id': step.id,
          'title': step.label,
          'registration': 'blocked',
        });
        final restored = await runner.recover(interrupted);
        expect(restored.steps.last.stage, Stage.done);
        expect(
          restored.steps.last.result,
          'Đã lưu việc, nhưng thông báo đang tắt.',
        );
        expect(restored.steps.last.data['registration'], 'blocked');
        expect(reminders, hasLength(1));
      },
    );
    test(
      'recovery reads receipt after interruption and never replays',
      () async {
        final interrupted = p.copy();
        final step = interrupted.steps.first;
        step.stage = Stage.running;
        step.data['started'] = DateTime.now().millisecondsSinceEpoch - 50000;
        expect(await slot.swap(p, interrupted), isTrue);
        await db.record(
          Operation.expense,
          100000,
          step.data['source'],
          id: step.id,
          note: step.label,
          category: step.data['category'],
          date: step.data['date'],
        );
        final restored = await runner.recover(interrupted);
        expect(restored.steps.first.stage, Stage.done);
        expect(restored.steps.last.stage, Stage.draft);
        expect(await db.rows('SELECT * FROM transactions'), hasLength(1));
      },
    );
    test('an unchecked transaction is skipped and cannot be retried', () async {
      final single = p.copy()..correct('chỉ nhắc thôi');
      expect(await slot.swap(p, single), isTrue);
      mode = 'exact';
      await runner.run(single, (_) {});
      expect((await slot.read()).$2!.steps.first.stage, Stage.skipped);
      expect(await db.rows('SELECT * FROM transactions'), isEmpty);
      expect(reminders, hasLength(1));
    });

    test('restore invalidates selected source', () async {
      final events = await db.backupEvents();
      await db.replaceFromDrive(events, events);
      await runner.run(p, (_) {});
      expect(await db.rows('SELECT * FROM transactions'), isEmpty);
      expect((await slot.read()).$2!.steps.first.data['source'], isNull);
    });
    test('disable or cancel invalidates pending approval', () async {
      await slot.enable(false);
      await runner.run(p, (_) {});
      expect(await db.rows('SELECT * FROM transactions'), isEmpty);
      expect(reminders, isEmpty);
    });
  });
}
