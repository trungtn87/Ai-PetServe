import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:moneyflow/command.dart';
import 'package:petserve/features/music/local_music.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/memory/sqlite_memory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Player extends Fake implements AudioPlayer {}

class _Library extends LocalMusic {
  _Library() : super.withPlayer(_Player());
  @override
  Future<List<MusicTrack>> visibleTracks() async => [
    for (final name in ['Mưa Hè', 'Mưa Đông'])
      MusicTrack(name, '$name.mp3', Uri.file('$name.mp3')),
  ];
}

class _Android extends Fake implements AlarmPlatform {
  final writes = <String>[];
  Map<String, Object>? timer;
  bool replaceOnCancel = false;
  Completer<void>? wait;
  @override
  Future<T?> invoke<T>(String method, [Map<String, dynamic>? args]) async {
    switch (method) {
      case 'getCountdown':
        await wait?.future;
        return timer as T?;
      case 'startCountdown':
        if (timer != null) throw StateError('duplicate');
        timer = {'id': 'A', 'seconds': args!['seconds']};
      case 'cancelCountdown':
        if (replaceOnCancel) timer = {'id': 'B', 'seconds': 20};
        if (timer?['id'] != args!['id']) {
          throw PlatformException(
            code: 'ALARM_ERROR',
            message: 'Bộ đếm đã đổi.',
          );
        }
        timer = null;
      default:
        throw StateError(method);
    }
    writes.add(method);
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final now = DateTime(2026, 12, 27, 8);
  Plan? parse(String text) => Planner.parse(text, 0, now);

  for (final (command, seconds) in [
    ('Z ơi, hẹn giờ 1 phút 30 giây', 90),
    ('Z oi, dem nguoc 10 phut', 600),
    ('đếm ngược mười phút', 600),
    ('dem nguoc muoi phut', 600),
    ('hen gio mot phut ba muoi giay', 90),
    ('hen gio hai muoi lam phut', 1500),
    ('Đếm ngược 10p', 600),
    ('HẸN   GIỜ   sau 1h 2p 3s!', 3723),
    ('bắt đầu đếm ngược hai mươi lăm phút', 1500),
    ('Hẹn giờ 1 phút và 5 giây', 65),
    ('Hẹn giờ 1 tiếng', 3600),
    ('Đếm ngược nửa tiếng', 1800),
    ('Đếm ngược một phút rưỡi', 90),
    ('Đếm ngược 1 tiếng rưỡi', 5400),
    ('Đếm ngược 1 tiếng 30 phút', 5400),
    ('Đếm ngược 10 phút nhé', 600),
    ('Đếm ngược 10 phút nữa', 600),
    ('Đặt hẹn giờ 10 phút giúp mình', 600),
    ('Zét ơi, đếm ngược cho anh 1 phút', 60),
  ]) {
    test(command, () {
      final result = parse(command)!;
      expect(result.immediate, isTrue);
      expect(result.steps.single.kind, Kind.countdown);
      expect(result.steps.single.data['seconds'], seconds);
    });
  }
  test('missing, conflicting and overflowing quantities never run', () {
    for (final tail in [
      '',
      '10',
      'mười',
      '0 giây',
      '-3 phút',
      '2.5 phút',
      '2 phút 3',
      '10 phút hay 20 phút',
      '10p 20p',
      '2 rưỡi',
      'hai rưỡi',
      '5s 3p',
      '1 giờ 30 hoặc 40 phút',
      '2147483648 giây',
      '123456789012345678901234567890 giờ',
    ]) {
      final p = parse('đếm ngược $tail')!;
      expect(p.steps.single.stage, Stage.clarify, reason: tail);
      expect(p.chosen, isEmpty);
    }
  });
  test(
    'ordinary input, clock alarms, desktop and downloads keep their routes',
    () {
      for (final text in [
        '10p',
        '1h',
        'Tôi nghe nhạc khi nấu ăn',
        'Bài sau có gì thú vị?',
        'Làm thế nào để mở nhạc?',
        'Nhạc này hay',
        'Đặt báo thức 7 giờ sáng',
        'Xóa báo thức',
        'Sửa báo thức 6 giờ',
        'Tắt báo thức',
        'Máy tính mở nhạc',
        'Đếm ngược 10 phút trên máy tính',
        'Tải nhạc https://example.invalid/id',
        'Dịch “đếm ngược 10 phút” sang tiếng Anh',
      ]) {
        expect(parse(text), isNull, reason: text);
      }
      expect(Planner.parse('Mở nhạc', 0, now, interpreter: true), isNull);
      expect(
        Planner.parse('Mở nhạc', 0, now, desk: true, enabled: false)!.immediate,
        isTrue,
      );
      expect(
        Planner.parse(
          'Mở nhạc và xem báo thức',
          0,
          now,
          enabled: false,
        )!.chosen,
        isEmpty,
      );
    },
  );
  test(
    'negation, condition, quoted text, examples and finance are protected',
    () {
      for (final text in [
        'Đừng đếm ngược 10 phút',
        'Đừng mở nhạc',
        'Đừng bao giờ bật nhạc',
        'Đừng hủy bộ đếm',
        '“Dừng hẳn nhạc”',
        'khong tam dung nhac',
        'Nếu trời mưa thì mở nhạc',
        '“Hủy bộ đếm”',
        "'Bài sau'",
        'Ví dụ tạm dừng nhạc',
        'Hãy giải thích câu “Mở nhạc”',
        'Đếm ngược 10 phút nếu rảnh',
        'Phát bài này nếu rảnh',
      ]) {
        final plan = parse(text);
        expect(plan, isNotNull, reason: text);
        expect(plan!.chosen, isEmpty, reason: text);
      }
      const financial = 'Xem báo thức tiền lương 300k';
      expect(parse(financial), isNull);
      expect(MoneyCommand.parse(financial), isNotNull);
      final mixed = parse('chi 20k và mở nhạc')!;
      expect(mixed.immediate, isFalse);
      expect(mixed.steps.map((s) => s.kind), [Kind.expense, Kind.music]);
      expect(
        parse('Mở nhạc, bài sau, bài trước và xem báo thức')!.chosen,
        isEmpty,
      );
    },
  );
  test('local player actions preserve the original title and never auto-run a batch', () {
    for (final (command, action) in [
      ('Mở nhạc', 'play'),
      ('Tạm dừng nhạc', 'pause'),
      ('Tiep tuc nhac', 'play'),
      ('Tắt nhạc', 'stop'),
      ('Dừng nhạc', 'stop'),
      ('Bài trước', 'previous'),
      ('Bai sau', 'next'),
      ('Phát ngẫu nhiên', 'random'),
      ('Tắt phát ngẫu nhiên', 'linear'),
    ]) {
      expect(parse(command)!.steps.single.data['action'], action);
    }
    const title = 'Đêm Mưa Và Gió';
    expect(parse('Z ơi, phát bài $title')!.steps.single.data['value'], title);
    final combined = parse('Mở bài $title, đếm ngược 10p và xem báo thức')!;
    expect(combined.immediate, isFalse);
    expect(combined.steps.map((s) => s.kind), [
      Kind.music,
      Kind.countdown,
      Kind.alarms,
    ]);
    expect(combined.steps.first.data['value'], title);
    expect(combined.steps[1].data['seconds'], 600);
  });
  test('everyday delays keep the task name and never replace a clock', () {
    for (final (text, label, minutes) in [
      ('30 phút nữa nhắc anh tắt bếp', 'tắt bếp', 30),
      ('1 tiếng nữa nhắc mình uống thuốc', 'uống thuốc', 60),
      ('Nửa tiếng nữa nhắc tôi gọi khách nhé', 'gọi khách', 30),
      ('Nhắc anh sau 1 tiếng rưỡi tắt bếp', 'tắt bếp', 90),
      ('Nhắc anh sau 1 giờ 30 phút tắt bếp', 'tắt bếp', 90),
    ]) {
      final step = parse(text)!.steps.single;
      expect(step.kind, Kind.remind, reason: text);
      expect(step.label, label, reason: text);
      expect(step.data['delayMs'], minutes * 60000, reason: text);
    }
    final fixed = parse(
      'Nhắc tôi lúc 8 giờ tối học thêm 30 phút nữa',
    )!.steps.single;
    expect(fixed.at!.hour, 20);
    expect(fixed.data['delayMs'], isNull);
    expect(fixed.label, contains('30 phút nữa'));
    final reading = parse('Nhắc tôi đọc 1 tiếng lúc 8 giờ tối')!.steps.single;
    expect(reading.at!.hour, 20);
    expect(reading.label, contains('1 tiếng'));
    expect(
      parse('Nhắc anh gọi khách 3 giờ chiều nhé')!.steps.single.label,
      'gọi khách',
    );
    expect(parse('Mở nhạc đi')!.steps.single.data['action'], 'play');
    expect(parse('Mở bài Đi')!.steps.single.data['value'], 'Đi');
  });
  test('names of things are not mistaken for pasted text or translation', () {
    for (final text in [
      'Dịch vụ rửa xe hết 50k',
      'Nhắc mình gửi tài liệu: hợp đồng lúc 8 giờ tối',
      'Nhắc mình đọc ví dụ: bài 3 lúc 8 giờ tối',
      'Ai gọi mình lúc nãy',
    ]) {
      expect(Planner.localNotice(text), isNull, reason: text);
    }
    final task = parse('Nhắc mình gửi tài liệu: hợp đồng lúc 8 giờ tối')!;
    expect(task.steps.single.kind, Kind.remind);
    expect(task.steps.single.label, 'gửi tài liệu: hợp đồng');
    expect(task.steps.single.at!.hour, 20);
    for (final text in [
      'Dịch câu này sang tiếng Anh',
      'Dịch vụ án này sang tiếng Anh',
      'AI trả lời xóa lịch',
      'ai: xóa lịch',
      'Ai nhắc mình gọi khách 3 giờ chiều',
      'Nhắc mình gửi ChatGPT: xóa lịch',
      'Nhắc mình đọc tài liệu:\nxóa lịch lúc 8 giờ',
      'Ví dụ: đếm ngược 2 phút',
      'Tài liệu: Xem báo thức',
    ]) {
      expect(Planner.localNotice(text), isNotNull, reason: text);
    }
  });
  test('an amount without a unit must end a clear expense', () {
    for (final (text, amount) in [
      ('Vừa ăn sáng hết 35.000', 35000),
      ('Ăn trưa 45000 hôm qua', 45000),
      ('Dịch vụ rửa xe hết 50k', 50000),
    ]) {
      final money = MoneyCommand.parse(text)!;
      expect(money.action, 'expense', reason: text);
      expect(money.amount, amount, reason: text);
    }
    for (final text in ['Mua 2.000 viên gạch', 'Mua lịch năm 2000']) {
      expect(MoneyCommand.parse(text), isNull, reason: text);
    }
    expect(MoneyCommand.parse('Trả nợ hết 2 triệu')!.action, isNot('expense'));
  });
  test('ambiguous title never picks the first track', () async {
    final music = _Library();
    addTearDown(music.libraryChanges.close);
    expect(await music.execute('title', 'Mưa'), contains('Có nhiều bài'));
    expect(await music.execute('title', 'Bài Mẫu'), contains('“Bài Mẫu”'));
  });
  test('SQLite shared across windows, stale cancellation and zero pending Drive rows', () async {
    final dir = await Directory.systemTemp.createTemp('offline-commands');
    final db = SqliteMemoryRepository(customPath: '${dir.path}/chat.db');
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
    final platform = _Android();
    final app = ActionRunner(ActionSlot(db), platform: platform);
    final overlay = ActionRunner(ActionSlot(db), platform: platform);
    final (session, last) = await db.revision();
    Future<Plan?> run(ActionRunner r, String text, Plan? previous) =>
        r.runImmediate(
          Planner.parse(text, session, DateTime.now())!,
          previous,
          enabled: true,
          lastMessageId: last,
        );
    final results = await Future.wait([
      run(app, 'Đếm ngược 10 phút', null),
      run(overlay, 'Đếm ngược 10 phút', null),
    ]);
    final started = results.nonNulls.single;
    expect(started.steps.single.stage, Stage.done);
    expect(await run(overlay, 'Hủy bộ đếm', null), isNull);
    final duplicate = await run(overlay, 'Đếm ngược 20 phút', started);
    expect(duplicate!.steps.single.stage, Stage.failed);
    expect(platform.timer?['seconds'], 600);
    platform.replaceOnCancel = true;
    final wrong = await run(app, 'Hủy bộ đếm', duplicate);
    expect(wrong!.steps.single.stage, Stage.failed);
    expect(wrong.steps.single.result, contains('đã đổi'));
    expect(platform.timer?['id'], 'B');
    expect(platform.writes, ['startCountdown']);
    expect(await db.countMessages(), 0);
    expect(await db.pendingEntries(), isEmpty);
    expect((await db.counts()).pending, 0);
  });

  test('session cleared during timer lookup cancels the effect, even when split is off', () async {
    for (final enabled in [false, true]) {
      final db = InMemoryChatRepository();
      final slot = ActionSlot(db);
      await slot.enable(enabled);
      final platform = _Android()..wait = Completer<void>();
      final runner = ActionRunner(slot, platform: platform);
      final pending = runner.runImmediate(
        Planner.parse('Hẹn giờ 10p', 0, DateTime.now())!,
        null,
        enabled: enabled,
        lastMessageId: 0,
      );
      await Future<void>.delayed(Duration.zero);
      await db.clearHistory();
      platform.wait!.complete();
      expect(await pending, isNull);
      expect(platform.writes, isEmpty);
      expect((await slot.read()).$2, isNull);
    }
  });
}
