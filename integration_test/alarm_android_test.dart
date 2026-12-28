import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:petserve/features/pet_overlay/voice_input.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/main.dart';
import 'package:petserve/core/bridge/overlay_bridge.dart';
import 'package:petserve/core/bridge/overlay_message.dart';
import 'package:petserve/core/permissions/overlay_permission_service.dart';
import 'package:petserve/core/storage/secure_key_storage.dart';
import 'package:petserve/features/ai_brain/mock_ai_brain_provider.dart';
import 'package:petserve/features/alarm/presentation/alarm_mission_screen.dart';
import 'package:integration_test/integration_test.dart';
import 'package:petserve/features/alarm/data/alarm_platform.dart';
import 'package:petserve/features/alarm/domain/alarm_state.dart';
import 'package:petserve/features/alarm/domain/manage_alarm_tool.dart';

class _NoKey implements SecureKeyStorage {
  @override
  Future<String?> readApiKey() async => null;
  @override
  Future<bool> hasApiKey() async => false;
  @override
  Future<void> saveApiKey(String value) async {}
  @override
  Future<void> deleteApiKey() async {}
}

class _NoOverlayPermission implements OverlayPermissionService {
  @override
  Future<bool> isGranted() async => false;
  @override
  Future<bool> request() async => false;
}

class _NoOverlay implements OverlayBridge {
  @override
  Stream<OverlayMessage> get messages => const Stream.empty();
  @override
  Future<void> send(OverlayMessage message) async {}
  @override
  Future<void> dispose() async {}
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android countdown expires outside chat and isolates cancelled timer IDs',
    (tester) async {
      final platform = AlarmPlatform.instance;
      Future<Map?> status() => platform.invoke<Map>('getCountdown');
      try {
        await platform.invoke<void>('startCountdown', {'seconds': 30});
        final first = (await status())!;
        expect(first['seconds'], inInclusiveRange(1, 30));
        await expectLater(
          platform.invoke<void>('startCountdown', {'seconds': 2}),
          throwsA(isA<Exception>()),
        );
        await platform.invoke<void>('cancelCountdown', {'id': first['id']});
        expect(await status(), isNull);
        await platform.invoke<void>('startCountdown', {'seconds': 3});
        final second = (await status())!;
        expect(second['id'], isNot(first['id']));
        await platform.invoke<void>('cancelCountdown', {'id': first['id']});
        final running = (await status())!;
        expect(running['id'], second['id']);
        expect(running['state'], 'running');
        await Future<void>.delayed(const Duration(seconds: 8));
        final ringing = (await status())!;
        expect(ringing['id'], second['id']);
        expect(ringing['state'], 'ringing');
        expect(ringing['seconds'], 0);
        expect(await platform.active(), isNull);
        await platform.invoke<void>('silenceCountdown', {'id': second['id']});
        expect(await status(), isNull);
        expect(await platform.active(), isNull);
      } finally {
        final timer = await status();
        if (timer != null) {
          await platform.invoke<void>('cancelCountdown', {'id': timer['id']});
        }
      }
    },
  );
  testWidgets(
    'T1 native edit matrix retains ID, switch and old settings and rejects stale edits',
    (tester) async {
      final platform = AlarmPlatform.instance;
      for (final enabled in [true, false]) {
        for (final field in ['label', 'time', 'days', 'mission']) {
          final id = 'v11_matrix_${enabled}_$field';
          final when = DateTime.now()
              .add(const Duration(hours: 2))
              .millisecondsSinceEpoch;
          try {
            await platform.invoke<void>('scheduleAlarm', {
              'id': id,
              'label': 'first',
              'repeat_days': [1],
              'time_hhmm': '06:00',
              'triggerAtMillis': when,
              'volumePercent': 46,
              'ringtoneUri': 'sample-tone',
            });
            if (!enabled) {
              await platform.invoke<void>('cancelAlarm', {'id': id});
            }
            final old = (await platform.list()).singleWhere(
              (a) => a['id'] == id,
            );
            final edit = {
              'id': id,
              'expectedRevision': old['revision'],
              if (field == 'mission') 'englishMission': false,
              'label': field == 'label' ? 'second' : 'first',
              'time_hhmm': field == 'time' ? '07:00' : '06:00',
              'repeat_days': field == 'days' ? [2] : [1],
              'triggerAtMillis': when,
            };
            await platform.invoke<void>('editAlarm', edit);
            final updated = (await platform.list()).singleWhere(
              (a) => a['id'] == id,
            );
            expect(updated['enabled'], enabled);
            expect(updated['englishMission'], field != 'mission');
            expect(updated['ringtoneUri'], 'sample-tone');
            expect(updated['volumePercent'], 46);
            expect(updated['label'], edit['label']);
            expect(updated['time_hhmm'], edit['time_hhmm']);
            expect(updated['repeat_days'], edit['repeat_days']);
            await expectLater(
              platform.invoke<void>('editAlarm', edit),
              throwsA(isA<Exception>()),
            );
            if (!enabled) {
              await ManageAlarmTool(
                platform,
              ).execute({'action': 'toggle', 'alarm_id': id, 'enabled': true});
              final reenabled = (await platform.list()).singleWhere(
                (a) => a['id'] == id,
              );
              expect(reenabled['enabled'], true);
              expect(reenabled['englishMission'], field != 'mission');
              expect(
                reenabled['triggerAtMillis'] as int,
                greaterThan(DateTime.now().millisecondsSinceEpoch),
              );
              expect(reenabled['time_hhmm'], edit['time_hhmm']);
              expect(reenabled['ringtoneUri'], 'sample-tone');
            }
          } finally {
            await platform.invoke<void>('cancelAlarm', {
              'id': id,
              'delete': true,
            });
          }
        }
      }
    },
  );
  testWidgets(
    'real app opens alarm route and completes offline mission into briefing',
    (tester) async {
      final native = AlarmPlatform.instance;
      const id = 'z_integration_ui';
      await tester.pumpWidget(
        PetserveApp(
          bridge: _NoOverlay(),
          permissionService: _NoOverlayPermission(),
          keyStorage: _NoKey(),
          aiBrain: MockAiBrainProvider(),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> waitForText(String text) async {
        for (var i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 200));
          if (find.text(text).evaluate().isNotEmpty) return;
        }
        final screens = tester.widgetList<AlarmMissionScreen>(
          find.byType(AlarmMissionScreen),
        );
        final controller = screens.firstOrNull?.controller;
        fail(
          'Expected "$text". Native: ${await native.active()}, '
          'Flutter: ${controller?.stage}, busy: ${controller?.busy}, feedback: ${controller?.feedback}',
        );
      }

      Future<void> tapSubmit() async {
        FocusManager.instance.primaryFocus?.unfocus();
        final button = find.widgetWithText(FilledButton, 'Gửi');
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 120));
          await tester.ensureVisible(button);
          if (tester.widget<FilledButton>(button).onPressed != null &&
              button.hitTestable().evaluate().isNotEmpty) {
            await tester.tap(button);
            return;
          }
        }
        fail('Submit button did not become interactive.');
      }

      try {
        await native.invoke<void>('scheduleAlarm', {
          'id': id,
          'triggerAtMillis': DateTime.now().millisecondsSinceEpoch + 2000,
          'label': 'UI integration',
          'volumePercent': 80,
        });
        await waitForText('LÀM NHIỆM VỤ VỚI Z');
        await tester.tap(find.text('LÀM NHIỆM VỤ VỚI Z'));
        await waitForText('Đánh thức cùng Z');
        var controller = tester
            .widget<AlarmMissionScreen>(find.byType(AlarmMissionScreen))
            .controller;
        for (var i = 0; controller.word == null && i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(controller.word, isNotNull);
        await tester.enterText(
          find.byType(TextField).first,
          'Today I use ${controller.word!.word} in my own sentence.',
        );
        await tapSubmit();
        await waitForText('Nhiệm vụ ngoại tuyến');
        controller = tester
            .widget<AlarmMissionScreen>(find.byType(AlarmMissionScreen))
            .controller;
        await tester.enterText(
          find.byType(TextField).at(0),
          controller.word!.word,
        );
        await tester.enterText(
          find.byType(TextField).at(1),
          '${controller.math[0].$2}',
        );
        await tester.enterText(
          find.byType(TextField).at(2),
          '${controller.math[1].$2}',
        );
        await tapSubmit();
        await waitForText('Chào ngày mới!');
        expect(await native.active(), isNull);
        await tester.ensureVisible(find.text('Xong, bắt đầu ngày mới'));
        await tester.tap(find.text('Xong, bắt đầu ngày mới'));
        await tester.pumpAndSettle();
        expect(find.text('Chào ngày mới!'), findsNothing);
      } finally {
        final active = await native.active();
        if (active?['alarmId'] == id) {
          await native.invoke<void>('dismissAlarmPermanently', {'id': id});
        }
        await native.invoke<void>('cancelAlarm', {'id': id, 'delete': true});
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );
  testWidgets(
    'Android native alarm fires, owns deadlines, rejects late AI and queues simultaneous alarms',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Text('Z Alarm native integration')),
        ),
      );
      final native = AlarmPlatform.instance;
      expect(native.supported, true);
      final permissions = await native.permissions();
      expect(
        permissions['exactAlarm'],
        true,
        reason: 'Grant exact-alarm access before running this device test.',
      );
      const id = 'z_integration_primary', nextId = 'z_integration_queued';
      Future<Map<String, dynamic>> waitFor(
        bool Function(Map<String, dynamic>) condition,
      ) async {
        final end = DateTime.now().add(const Duration(seconds: 20));
        while (DateTime.now().isBefore(end)) {
          final active = await native.active();
          if (active != null && condition(active)) return active;
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        throw StateError(
          'Native alarm did not reach expected state: ${await native.active()}',
        );
      }

      try {
        await native.invoke<void>('scheduleAlarm', {
          'id': id,
          'triggerAtMillis': DateTime.now().millisecondsSinceEpoch + 2500,
          'label': 'Integration alarm',
          'volumePercent': 80,
        });
        final first = await waitFor(
          (s) => s['alarmId'] == id && s['stage'] == 'RINGING',
        );
        final session = first['sessionId'];
        expect(first['englishMission'], true);
        await expectLater(
          native.invoke<Map>('dismissAlarmPermanently', {
            'id': id,
            'sessionId': session,
            'direct': true,
          }),
          throwsA(isA<PlatformException>()),
        );
        final busy = throwsA(
          isA<PlatformException>().having((e) => e.code, 'code', 'BUSY'),
        );
        await expectLater(
          VoiceInput.channel.invokeMethod<String>('listen', {
            'language': 'vi-VN',
          }),
          busy,
        );
        await expectLater(
          VoiceInput.channel.invokeMethod<void>('speak', {
            'text': 'Thử âm thanh',
          }),
          busy,
        );
        await expectLater(
          native.invoke<void>('dismissAlarmPermanently', {
            'id': id,
            'sessionId': 'stale-session',
          }),
          throwsA(isA<Exception>()),
        );
        expect((await native.active())?['sessionId'], session);
        expect(
          (await native.list()).firstWhere((a) => a['id'] == id)['enabled'],
          false,
        );
        await native.invoke<Map>('pauseRingtoneForMission', {'durationSec': 1});
        expect((await native.active())!['stage'], 'GRACE_MUTE');
        await native.invoke<void>('setAnswerPaused', {
          'sessionId': session,
          'paused': true,
        });
        final frozen = (await native.active())!['remainingMillis'];
        await Future<void>.delayed(const Duration(milliseconds: 1300));
        final writing = (await native.active())!;
        expect(writing['stage'], 'GRACE_MUTE');
        expect(writing['remainingMillis'], frozen);
        await native.invoke<void>('setAnswerPaused', {
          'sessionId': session,
          'paused': false,
        });
        await waitFor((s) => s['stage'] == 'RINGING');
        expect((await native.active())!['sessionId'], session);
        await native.invoke<Map>('pauseRingtoneForMission', {
          'durationSec': 60,
        });
        await native.invoke<Map>('beginEvaluation');
        await waitFor((s) => s['stage'] == 'OFFLINE_FALLBACK');
        expect(
          await native.invoke<bool>('finishEvaluation', {'passed': true}),
          false,
        );
        expect((await native.active())!['sessionId'], session);
        await native.invoke<void>('scheduleAlarm', {
          'id': nextId,
          'triggerAtMillis': DateTime.now().millisecondsSinceEpoch + 2000,
          'label': 'Queued alarm',
          'englishMission': false,
          'volumePercent': 80,
        });
        await Future<void>.delayed(const Duration(seconds: 3));
        expect((await native.active())!['alarmId'], id);
        await native.invoke<void>('resumeRingtoneImmediately');
        await native.invoke<void>('beginEmergencyEscape');
        await expectLater(
          native.invoke<void>('dismissAlarmPermanently', {
            'id': id,
            'emergencyConfirmation': 'wrong',
          }),
          throwsA(anything),
        );
        await native.invoke<void>('dismissAlarmPermanently', {
          'id': id,
          'emergencyConfirmation': AlarmSessionController.emergencyPhrase,
        });
        final queued = await waitFor((s) => s['alarmId'] == nextId);
        expect(queued['sessionId'], isNot(session));
        expect(queued['englishMission'], false);
        expect(
          await native.invoke<Map>('dismissAlarmPermanently', {
            'id': nextId,
            'sessionId': queued['sessionId'],
            'direct': true,
          }),
          isNull,
        );
        expect(await native.active(), isNull);
      } finally {
        final active = await native.active();
        if (active != null && [id, nextId].contains(active['alarmId'])) {
          await native.invoke<void>('dismissAlarmPermanently', {
            'id': active['alarmId'],
          });
        }
        for (final alarm in [id, nextId]) {
          await native.invoke<void>('cancelAlarm', {
            'id': alarm,
            'delete': true,
          });
        }
      }
    },
  );
}
