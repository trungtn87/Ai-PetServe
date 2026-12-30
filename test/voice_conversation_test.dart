import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/voice_conversation.dart';
import 'package:petserve/features/remote_desktop/desk_jobs.dart';

class _Desk implements DeskJobController {
  final sent = <String>[];
  bool loseReply = false;
  @override
  bool enabled = true;
  @override
  bool get busy => false;
  @override
  bool get available => true;
  @override
  String get deskName => 'Máy mẫu';
  @override
  Future<bool> submit(String text) async {
    sent.add(text);
    if (loseReply) throw StateError('network');
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('test/voice');
  late _Desk desk;
  late MoneyStore ledger;
  late VoiceConversation voice;
  late List<Json> writes, changes;
  late ActionSlot slot;
  late String book;
  late bool ready;
  late int timers;
  Future<VoiceConversation> create({bool continuous = true}) async =>
      VoiceConversation(
        runner: ActionRunner(
          slot,
          ledger: ledger,
          platform: AlarmPlatform(channel: channel),
        ),
        revision: await slot.repo.revision(),
        ready: () async => ready,
        show: (_, _) {},
        continuous: continuous,
        desk: desk,
      );
  setUp(() async {
    slot = ActionSlot(InMemoryChatRepository());
    desk = _Desk();
    ready = true;
    timers = 0;
    ledger = MoneyStore.memory();
    await ledger.addBook('Sổ mẫu');
    book = (await ledger.books()).single['id'];
    await ledger.addAccount(book, 'Ví', AccountKind.cash, initial: 1000000);
    writes = [];
    changes = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'taskZone':
          return 'UTC';
        case 'listReminders':
          return writes;
        case 'putReminder':
          writes.add(Map<String, dynamic>.from(call.arguments));
          return 'exact';
        case 'changeTask':
          changes.add(Map<String, dynamic>.from(call.arguments));
          return true;
        case 'getCountdown':
          return timers > 0 ? {'seconds': 30, 'id': 'one'} : null;
        case 'startCountdown':
          timers++;
          return null;
        case 'moneyChanged':
          return null;
        default:
          throw StateError(call.method);
      }
    });
    voice = await create();
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    expect((await slot.repo.readConversation()).messages, isEmpty);
    await ledger.close();
  });
  test(
    'read back the corrected time, reject partial assent, commit only once',
    () async {
      final ask = await voice.hear(
        'Z ơi, mai 3 giờ chiều nhắc anh gọi khách hàng',
      );
      expect(ask.text, contains('15:00'));
      expect((await voice.hear('Nói lại')).text, ask.text);
      final edited = await voice.hear('Sửa thành bốn giờ chiều');
      expect(edited.text, contains('16:00'));
      await voice.hear('đồng ý nhưng đổi thành 11 giờ');
      await voice.hear('Bạn đồng ý?');
      await voice.hear('Đồng ý?');
      expect(writes, isEmpty);
      expect((await voice.hear('Đồng ý.')).text, contains('Đã đặt'));
      await voice.hear('đồng ý');
      await voice.hear('Nói lại');
      expect(DateTime.fromMillisecondsSinceEpoch(writes.single['at']).hour, 16);
    },
  );
  test('ask for missing time then cancel without writing', () async {
    expect((await voice.hear('Nhắc anh tưới cây')).text, contains('lúc nào'));
    await voice.hear('Đồng ý');
    expect((await voice.hear('Mai 16 giờ')).text, contains('16:00'));
    await voice.hear('Hủy');
    expect((await slot.read()).$2, isNull);
    expect(writes, isEmpty);
  });
  test(
    'V1 never approves a pending reminder, even if new voice says yes',
    () async {
      final once = await create(continuous: false);
      expect((await once.hear('Mai 16 giờ nhắc anh gọi điện')).finish, isTrue);
      await voice.hear('Đồng ý');
      expect(writes, isEmpty);
      expect((await slot.read()).$2!.chosen, hasLength(1));
    },
  );
  test('a waiting card keeps its place while other commands work', () async {
    final once = await create(continuous: false);
    await once.hear('Mai 16 giờ nhắc anh gọi điện');
    final card = (await slot.read()).$2!.encode();
    for (final continuous in [false, true]) {
      timers = 0;
      final next = await create(continuous: continuous);
      expect(
        (await next.hear('Đếm ngược một phút')).text,
        contains('Đã bắt đầu'),
      );
      expect(timers, 1);
      expect((await next.hear('Còn bao lâu')).text, contains('30 giây'));
      expect((await next.hear('Mai có việc gì')).text, contains('Ngày mai'));
      expect(
        (await next.hear('Hôm nay còn việc gì')).text,
        contains('Hôm nay'),
      );
      final blocked = await next.hear('17 giờ nhắc anh tưới cây');
      expect(blocked.text, contains('nhắc gọi điện'));
      expect(blocked.text, contains('Hủy thẻ'));
      await next.hear('Dời sang 10 giờ');
      await next.hear('Đồng ý');
      await next.hear('Hủy');
      expect((await slot.read()).$2!.encode(), card);
    }
    expect(writes, isEmpty);
    final last = await create(continuous: false);
    expect(
      (await last.hear('Hủy thẻ')).text,
      contains('Đã bỏ thẻ nhắc gọi điện'),
    );
    expect((await slot.read()).$2, isNull);
    expect((await last.hear('Bỏ thẻ')).text, contains('Không có thẻ'));
    expect(writes, isEmpty);
  });
  test('voice never removes a card with an unknown result', () async {
    await (await create(
      continuous: false,
    )).hear('Mai 16 giờ nhắc anh gọi điện');
    final stored = (await slot.read()).$2!;
    final unsure = stored.copy();
    unsure.steps.single.stage = Stage.uncertain;
    expect(await slot.swap(stored, unsure), isTrue);
    final next = await create();
    expect((await next.hear('Hủy thẻ')).text, contains('chưa rõ'));
    expect((await slot.read()).$2!.encode(), unsure.encode());
  });
  test('the name read aloud in training also starts and approves', () async {
    final ask = await voice.hear('Zét ơi, mai 3 giờ chiều nhắc anh gọi khách');
    expect(ask.text, contains('15:00'));
    expect((await voice.hear('Zét ơi, đồng ý')).text, contains('Đã đặt'));
    expect(writes, hasLength(1));
  });
  test('spoken amounts without a unit are read back, never guessed', () async {
    for (final (words, amount) in [
      ('Vừa ăn sáng hết 35.000', '35.000'),
      ('Dịch vụ rửa xe hết 50k', '50.000'),
    ]) {
      expect((await voice.hear(words)).text, contains(amount));
      await voice.hear('Hủy');
    }
    expect(
      (await voice.hear('Vừa ăn sáng hết 35')).text,
      contains('nói lại cả câu'),
    );
    expect((await slot.read()).$2, isNull);
  });
  for (final reason in ['card', 'chat', 'lock']) {
    test('approval invalidated by $reason', () async {
      await voice.hear('Mai 16 giờ nhắc anh gọi điện');
      final stored = (await slot.read()).$2!;
      switch (reason) {
        case 'card':
          expect(await slot.swap(stored, stored.copy()), isTrue);
        case 'chat':
          await slot.repo.clearHistory();
        case 'lock':
          ready = false;
      }
      expect((await voice.hear('Đúng rồi')).finish, isTrue);
      expect(writes, isEmpty);
    });
  }
  test('voice expense and correction write only after confirmation', () async {
    final ask = await voice.hear('Vừa ăn sáng hết ba mươi lăm nghìn');
    expect(ask.text, contains('35.000'));
    expect(
      (await voice.hear('Sửa thành bốn mươi nghìn')).text,
      contains('40.000'),
    );
    expect(
      await ledger.rows(
        "SELECT * FROM transactions WHERE operation <> 'opening'",
      ),
      isEmpty,
    );
    expect((await voice.hear('đúng rồi')).text, contains('Đã ghi'));
    await voice.hear('đồng ý');
    expect(
      await ledger.rows(
        "SELECT * FROM transactions WHERE operation <> 'opening'",
      ),
      hasLength(1),
    );
  });
  test(
    'two sources require explicit choice before an independent yes',
    () async {
      await ledger.addAccount(
        book,
        'Ví hai',
        AccountKind.cash,
        initial: 1000000,
      );
      expect(
        (await voice.hear('Chi ăn sáng 35 nghìn')).text,
        contains('Chọn nguồn'),
      );
      await voice.hear('Đồng ý');
      expect(
        await ledger.rows(
          "SELECT * FROM transactions WHERE operation <> 'opening'",
        ),
        isEmpty,
      );
      expect((await voice.hear('Nguồn hai')).text, contains('đồng ý'));
      await voice.hear('Đồng ý');
      expect(
        await ledger.rows(
          "SELECT * FROM transactions WHERE operation <> 'opening'",
        ),
        hasLength(1),
      );
    },
  );
  test('02D explicit voice requests also stay local', () async {
    expect(
      (await voice.hear('Máy tính mở thư mục mẫu')).draft,
      contains('mở thư mục mẫu'),
    );
    expect(desk.sent, isEmpty);
    await voice.hear('Đồng ý');
    await voice.hear('Đồng ý');
    expect(desk.sent, isEmpty);
  });
  test(
    'ambiguous task names stay manual and cannot be voice-approved',
    () async {
      writes.addAll([
        for (final id in ['a', 'b'])
          {'id': id, 'title': 'Mẫu A', 'rule': 'once', 'version': 1},
      ]);
      final answer = await voice.hear('Xong việc Mẫu A');
      expect(answer.finish, isTrue);
      await voice.hear('Đồng ý');
      expect(changes, isEmpty);
    },
  );
  test('a unique task may be snoozed only with explicit approval', () async {
    writes.add({'id': 'a', 'title': 'Mẫu A', 'rule': 'once', 'version': 1});
    final answer = await voice.hear('Hoãn Mẫu A hai mươi phút');
    expect(answer.text, contains('20 phút'));
    expect(changes, isEmpty);
    await voice.hear('Đồng ý');
    expect(changes.single, {
      'id': 'a',
      'version': 1,
      'action': 'snooze',
      'minutes': 20,
    });
  });
  test('unavailable PC never gets a pending job to retry', () async {
    desk.loseReply = true;
    await voice.hear('Máy tính mở thư mục mẫu');
    await voice.hear('Đồng ý');
    await voice.hear('Đồng ý');
    expect(desk.sent, isEmpty);
    expect((await slot.read()).$2, isNull);
  });
  test('PC disabled after asking, and private text stays local', () async {
    expect((await voice.hear('Ghi chú riêng Vé xe')).note, isNotNull);
    expect((await voice.hear('Máy tính ghi chú riêng vé xe')).draft, isNotNull);
    await voice.hear('Máy tính mở thư mục mẫu');
    desk.enabled = false;
    await voice.hear('Đồng ý');
    expect(desk.sent, isEmpty);
  });
  test('translation, unknown questions and negations never execute', () async {
    for (final s in [
      'Dịch đếm ngược 10 phút',
      'Trời mưa không',
      'Đừng đếm ngược 3 phút',
      'Ví dụ đếm ngược 2 phút',
      'Giả sử, đếm ngược một phút',
    ]) {
      expect((await voice.hear(s)).draft, s);
    }
    expect(writes, isEmpty);
    expect(desk.sent, isEmpty);
  });
}
