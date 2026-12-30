import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/actions/coordinator.dart';
import 'package:petserve/features/actions/plan.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/voice_conversation.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('test/voice-agenda');
  final date = DateTime.now();
  final nine = DateTime(date.year, date.month, date.day + 1, 9);
  late List<Json> tasks;
  late List<Json> updates;
  late VoiceConversation voice;
  late ActionSlot slot;
  late bool alive;

  Future<VoiceConversation> open({bool continuous = true}) async =>
      VoiceConversation(
        runner: ActionRunner(slot, platform: AlarmPlatform(channel: channel)),
        revision: await slot.repo.revision(),
        ready: () async => alive,
        show: (_, _) {},
        continuous: continuous,
      );

  setUp(() async {
    alive = true;
    slot = ActionSlot(InMemoryChatRepository());
    tasks = [
      {
        'title': 'Họp nhóm mẫu',
        'id': 'mau-1',
        'version': 3,
        'at': nine.millisecondsSinceEpoch,
        'next_at': nine.millisecondsSinceEpoch,
        'note': 'Phòng A',
        'ring': 1,
        'rule': 'once',
      },
    ];
    updates = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'listReminders':
          return tasks;
        case 'putReminder':
          final change = Map<String, dynamic>.from(call.arguments);
          updates.add(change);
          tasks.single.addAll({
            ...change,
            'next_at': change['at'],
            'version': 4,
          });
          return 'exact';
        default:
          throw StateError(call.method);
      }
    });
    voice = await open();
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    expect((await slot.repo.readConversation()).messages, isEmpty);
  });

  test('Tomorrow follow-up keeps id, day, version, note and ring and changes only once', () async {
    final result = await voice.hear('Z ơi, mai mình có việc gì?');
    expect(result.text, contains('Họp nhóm mẫu'));
    final question = await voice.hear('Dời sang mười giờ nhé.');
    expect(question.text, contains('09:00'));
    expect(question.text, contains('10:00'));
    expect((await voice.hear('Nói lại')).text, question.text);
    expect((await voice.hear('Nói ngắn thôi')).text, question.text);
    await voice.hear('Đúng rồi?');
    expect(updates, isEmpty);
    expect((await voice.hear('Đúng rồi.')).text, contains('Đã đặt'));
    await voice.hear('Đồng ý');
    final update = updates.single;
    expect(update['id'], 'mau-1');
    expect(update['version'], 3);
    expect(
      update['at'],
      DateTime(nine.year, nine.month, nine.day, 10).millisecondsSinceEpoch,
    );
    expect(update['ring'], true);
    expect(update['note'], 'Phòng A');
    expect(update['title'], 'Họp nhóm mẫu');
  });
  test(
    'Short summaries do not change the full answer or start a write',
    () async {
      tasks.addAll([
        for (final n in [2, 3])
          {
            ...tasks.first,
            'id': 'task-$n',
            'title': 'Xem lại báo cáo mẫu số $n',
          },
      ]);
      final full = await voice.hear('Mai mình có việc gì?');
      final brief = await voice.hear('Nói ngắn thôi');
      expect(brief.text, 'Ngày mai có 3 việc.');
      expect((await voice.hear('Nói lại')).text, full.text);
      expect(updates, isEmpty);
    },
  );
  test(
    'A changed time needs fresh approval and replaces the first choice',
    () async {
      await voice.hear('Mai mình có việc gì?');
      await voice.hear('Dời sang 10 giờ');
      final question = await voice.hear('Dời sang 3 giờ chiều');
      expect(question.text, contains('09:00'));
      expect(question.text, contains('15:00'));
      expect(updates, isEmpty);
      await voice.hear('Xác nhận');
      expect(
        updates.single['at'],
        DateTime(nine.year, nine.month, nine.day, 15).millisecondsSinceEpoch,
      );
    },
  );
  test('A time without morning or afternoon is asked, never guessed', () async {
    await voice.hear('Mai mình có việc gì?');
    final question = await voice.hear('Dời sang 3 giờ');
    expect(question.text, '3 giờ sáng hay 3 giờ chiều?');
    expect((await slot.read()).$2, isNull);
    expect((await voice.hear('Đồng ý')).text, question.text);
    expect(updates, isEmpty);
    expect((await voice.hear('Chiều')).text, contains('15:00'));
    expect(updates, isEmpty);
    await voice.hear('Đồng ý');
    expect(
      updates.single['at'],
      DateTime(nine.year, nine.month, nine.day, 15).millisecondsSinceEpoch,
    );
  });
  test('A full time answers the question', () async {
    await voice.hear('Mai mình có việc gì?');
    await voice.hear('Dời sang 10 giờ');
    await voice.hear('Dời sang 3 giờ');
    expect((await slot.read()).$2, isNull);
    expect((await voice.hear('4 giờ chiều')).text, contains('16:00'));
    expect((await voice.hear('Dời sang 15 giờ')).text, contains('15:00'));
    expect(updates, isEmpty);
  });
  test('An invalid correction cannot authorize the old time', () async {
    await voice.hear('Mai mình có việc gì?');
    await voice.hear('Dời sang 10 giờ');
    await voice.hear('Đổi thành 25 giờ');
    await voice.hear('Đồng ý');
    expect(updates, isEmpty);
    expect((await slot.read()).$2, isNull);
  });
  for (final reason in [
    'none',
    'multiple',
    'repeat',
    'stale',
    'new session',
    'locked',
    'new task',
    'cancel',
    'one turn',
    'invalid time',
    'disabled',
    'different card',
  ]) {
    test('No agenda write for $reason', () async {
      if (reason == 'none') tasks.clear();
      if (reason == 'repeat') tasks.single['rule'] = 'daily';
      if (reason == 'multiple') tasks.add({...tasks.single, 'id': 'second'});
      if (reason == 'one turn') voice = await open(continuous: false);
      if (reason == 'disabled') await slot.enable(false);
      await voice.hear('Ngày mai có việc gì?');
      if (reason == 'new session') voice = await open();
      await voice.hear(
        reason == 'invalid time' ? 'Dời sang 45 giờ' : 'Dời sang 10 giờ',
      );
      if (reason == 'stale') tasks.single['version'] = 4;
      if (reason == 'new task') tasks.add({...tasks.single, 'id': 'new'});
      if (reason == 'locked') alive = false;
      if (reason == 'cancel') await voice.hear('Hủy');
      if (reason == 'different card') {
        final current = (await slot.read()).$2!;
        await slot.swap(current, current.copy());
      }
      await voice.hear('Đồng ý');
      expect(updates, isEmpty);
    });
  }
}
