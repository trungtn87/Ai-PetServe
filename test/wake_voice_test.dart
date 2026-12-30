import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/memory/memory_repository.dart';
import 'package:petserve/features/pet_overlay/voice_input.dart';
import 'package:petserve/features/pet_overlay/voice_mode.dart';
import 'package:petserve/features/pet_overlay/wake_settings.dart';
import 'package:petserve/features/pet_overlay/wake_voice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_dashboard/capture.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const wake = WakeVoice.channel;
  const alarm = MethodChannel('com.petserve/alarm');
  loadFonts();

  group('Personal wake phrase', () {
    late Map<String, dynamic> state;
    late List<String> calls;
    Completer<bool>? pending;

    setUp(() {
      pending = null;
      state = {
        'count': 0,
        'microphone': false,
        'notifications': false,
        'running': false,
      };
      calls = [];
      messenger.setMockMethodCallHandler(wake, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'status':
            return state;
          case 'permission':
            if (call.arguments['notify'] == true) {
              state['notifications'] = true;
            } else {
              state['microphone'] = true;
            }
          case 'learn':
            if (pending != null) return pending!.future;
            final cue = call.arguments['cue'];
            if (cue != null) {
              state['controls'][cue]++;
            } else {
              state['count']++;
            }
          case 'arm':
            state['running'] = true;
            state['inlineActive'] = call.arguments['inline'];
            state['controlsActive'] = call.arguments['controls'];
          case 'stop':
            state['running'] = false;
          case 'delete':
            state['count'] = 0;
          case 'test':
            return true;
          case 'cancel':
            pending?.complete(false);
        }
        return null;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(wake, null));

    Future<void> tap(WidgetTester t, String label) async {
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    Future<void> open(WidgetTester t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(370, 690);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        RepaintBoundary(
          key: const Key('capture'),
          child: MaterialApp(
            theme: AppTheme.light(),
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              appBar: AppBar(title: const Text('Z nổi')),
              body: const SingleChildScrollView(
                padding: EdgeInsets.all(12),
                child: WakeSettings(),
              ),
            ),
          ),
        ),
      );
      expect(calls, isEmpty);
      await tap(t, 'Gọi “Z ơi”');
      expect(calls, ['status']);
    }

    testWidgets(
      'Training never arms the service, test is local and consent is separate',
      (t) async {
        await open(t);
        await tap(t, 'Cấp quyền mic');
        await tap(t, 'Thu mẫu 1/3');
        await capture(t, '01-hoc-giong');
        await tap(t, 'Thu mẫu 2/3');
        await tap(t, 'Thu mẫu 3/3');
        await tap(t, 'Thử nhận giọng');
        expect(find.textContaining('Đã nhận đúng'), findsOneWidget);
        expect(calls, isNot(contains('arm')));
        await tap(t, 'Bật thông báo để có nút Dừng');
        await capture(t, '02-thu-giong');
        await tap(t, 'Bật nghe “Z ơi”');
        await capture(t, '03-quyen-mic');
        await tap(t, 'Hủy');
        expect(calls, isNot(contains('arm')));
        await tap(t, 'Bật nghe “Z ơi”');
        await tap(t, 'Bật mic');
        expect(state['running'], true);
        await capture(t, '04-dung');
        await tap(t, 'Dừng');
        expect(state['running'], false);
        await tap(t, 'Xóa mẫu giọng');
        await tap(t, 'Hủy');
        expect(state['count'], 3);
        await tap(t, 'Xóa mẫu giọng');
        await tap(t, 'Xóa');
        expect(state['count'], 0);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      'V4 controls require training, explicit consent, reset on stop',
      (t) async {
        state.addAll({
          'microphone': true,
          'notifications': true,
          'count': 3,
          'inlineSupported': true,
          'controls': {'stop': 0, 'repeat': 0, 'short': 0},
        });
        await open(t);
        await capture(t, '05-V4');
        expect(
          t.widget<SwitchListTile>(find.byKey(const Key('wake-inline'))).value,
          false,
        );
        await tap(t, 'Nói liền sau “Z ơi”');
        await tap(t, 'Ngắt lời khi Z đọc');
        expect(find.text('Cho phép ngắt lời'), findsNothing);
        for (var i = 1; i <= 3; i++) {
          await tap(t, 'Thu “Dừng” $i/3');
        }
        expect(state['count'], 3);
        expect(calls, isNot(contains('arm')));
        await tap(t, 'Cho phép ngắt lời');
        await capture(t, '06-ngat-loi');
        await tap(t, 'Bật nghe “Z ơi”');
        expect(find.textContaining('Khi tách sai'), findsOneWidget);
        await capture(t, '07-quyen-V4');
        await tap(t, 'Bật mic');
        expect(state['inlineActive'], true);
        expect(state['controlsActive'], true);
        await capture(t, '08-nghe-lien');
        await tap(t, 'Dừng');
        expect(
          t.widget<SwitchListTile>(find.byKey(const Key('wake-inline'))).value,
          false,
        );
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets('Android 12 retains V3 and never arms inline capture', (
      t,
    ) async {
      state.addAll({
        'microphone': true,
        'notifications': true,
        'count': 3,
        'inlineSupported': false,
        'controls': {'stop': 0, 'repeat': 0, 'short': 0},
      });
      await open(t);
      expect(find.byKey(const Key('wake-inline')), findsNothing);
      expect(find.textContaining('cần Android 13'), findsOneWidget);
      await tap(t, 'Bật nghe “Z ơi”');
      await tap(t, 'Bật mic');
      expect(state['inlineActive'], false);
      expect(state['controlsActive'], false);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('Leaving during training cancels the sample', (t) async {
      state['microphone'] = true;
      pending = Completer<bool>();
      await open(t);
      await tap(t, 'Thu mẫu 1/3');
      expect(find.text('Hủy nghe'), findsOneWidget);
      await tap(t, 'Gọi “Z ơi”');
      expect(calls, contains('cancel'));
      expect(state['count'], 0);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets(
      'Notification stop and permission changes are reflected in settings',
      (t) async {
        state.addAll({
          'count': 3,
          'running': true,
          'notifications': true,
          'microphone': true,
        });
        await open(t);
        expect(find.text('Dừng'), findsOneWidget);
        state.addAll({'running': false, 'microphone': false});
        await t.pump(const Duration(seconds: 2));
        await t.pumpAndSettle();
        expect(find.text('Cấp quyền mic'), findsOneWidget);
        expect(calls.toSet(), {'status'});
        await t.pumpWidget(const SizedBox());
      },
    );
  });

  group('Wake to direct commands', () {
    late WakeVoice host;
    late List<String> calls, words, speech;
    late int starts;
    late bool valid;
    Completer<String?>? held;
    late List<Object> readControls;
    late List<Object?> heard;
    setUp(() {
      heard = [];
      messenger.setMockMethodCallHandler(wake, (call) async {
        if (call.method == 'heard') heard.add(call.arguments);
        return null;
      });
      SharedPreferences.setMockInitialValues({});
      starts = 0;
      readControls = [];
      valid = true;
      held = null;
      calls = [];
      speech = [];
      words = [];
      host = WakeVoice(InMemoryChatRepository())..attach();
      messenger.setMockMethodCallHandler(VoiceInput.channel, (call) async {
        calls.add(call.method);
        if (call.method == 'beginCommands') {
          expect(call.arguments, {'wakeId': 'ticket'});
          return 'owner';
        }
        expect(call.arguments['command'], 'owner');
        switch (call.method) {
          case 'commandReady':
            return valid;
          case 'listen':
            if (held != null) return held!.future;
            return words.isEmpty ? null : words.removeAt(0);
          case 'speak':
            speech.add(call.arguments['text'] as String);
            return readControls.isEmpty ? true : readControls.removeAt(0);
          default:
            return null;
        }
      });
      messenger.setMockMethodCallHandler(alarm, (call) async {
        switch (call.method) {
          case 'getCountdown':
            return null;
          case 'startCountdown':
            starts++;
            return null;
          default:
            throw StateError(call.method);
        }
      });
    });
    tearDown(() {
      host.dispose();
      messenger.setMockMethodCallHandler(wake, null);
      messenger.setMockMethodCallHandler(VoiceInput.channel, null);
      messenger.setMockMethodCallHandler(alarm, null);
    });
    Future<Object?> detect([Object? id = 'ticket']) async {
      Object? reply;
      await messenger.handlePlatformMessage(
        wake.name,
        wake.codec.encodeMethodCall(MethodCall('detected', id)),
        (data) {
          reply = wake.codec.decodeEnvelope(data!);
        },
      );
      return reply;
    }

    test(
      'Replay and shorten never execute the original command twice',
      () async {
        words = ['Đếm ngược 1 phút'];
        readControls = ['repeat', 'short', true];
        expect(await detect(), 'ok');
        expect(starts, 1);
        expect(speech, hasLength(3));
        expect(speech[1], speech[0]);
        expect(calls.where((name) => name == 'listen'), hasLength(1));
      },
    );
    test('The transcript is shown, a private note is not', () async {
      words = ['Hãy kể một câu chuyện'];
      await detect();
      await pumpEventQueue();
      expect(heard, [
        {'id': 'ticket', 'text': 'Hãy kể một câu chuyện'},
      ]);
      for (final note in ['Ghi chú riêng Vé xe', 'Zét ơi ghi chú riêng Vé']) {
        words = [note];
        await detect();
      }
      await pumpEventQueue();
      expect(heard, hasLength(1));
      expect(speech.join(), isNot(contains('Vé')));
    });
    test('Stop during speech prevents the next turn', () async {
      await VoiceSettings.setMenuConversation(true);
      words = ['Đếm ngược 1 phút', 'Đếm ngược 2 phút'];
      readControls = ['stop'];
      await detect();
      expect(starts, 1);
      expect(words, hasLength(1));
    });
    test(
      'Only a final command can start the timer, one turn by default',
      () async {
        words = ['Đếm ngược 1 phút', 'Đếm ngược 2 phút'];
        expect(await detect(), 'ok');
        expect(starts, 1);
        expect(speech, hasLength(1));
        expect(words, hasLength(1));
        expect(calls.last, 'endCommands');
      },
    );
    test('Conversation can stop listening by voice', () async {
      await VoiceSettings.setMenuConversation(true);
      words = ['Đếm ngược 1 phút', 'Dừng nghe'];
      expect(await detect(), 'stop');
      expect(starts, 1);
      expect(speech.last, 'Đã dừng nghe.');
    });
    test('Silence, invalid ticket and unknown speech cannot send or start an action', () async {
      expect(await detect(''), isNull);
      expect(calls, isEmpty);
      expect(await detect(), 'cancel');
      expect(speech, isEmpty);
      words = ['Hãy kể một câu chuyện'];
      expect(await detect(), 'ok');
      expect(speech.single, contains('chưa hiểu'));
      expect(starts, 0);
    });
    test(
      'Overlapping detection and a result arriving after Stop are discarded',
      () async {
        held = Completer<String?>();
        final running = detect();
        await pumpEventQueue();
        expect(calls.last, 'listen');
        expect(await detect(), isNull);
        valid = false;
        held!.complete('Đếm ngược 1 phút');
        await running;
        expect(starts, 0);
        expect(speech, isEmpty);
        expect(calls.where((c) => c == 'beginCommands'), hasLength(1));
      },
    );
  });
}
