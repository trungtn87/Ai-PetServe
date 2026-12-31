import 'dart:async';

import 'package:flutter/services.dart';

import '../actions/coordinator.dart';
import '../ai_brain/ai_brain_provider.dart';
import '../ai_brain/chat_question.dart';
import '../memory/memory_repository.dart';
import 'voice_mode.dart';
import 'voice_session.dart';

/// Only the main engine handles detections. Android must grant a fresh,
/// single-use ticket before any recognition or command can start.
class WakeVoice {
  WakeVoice(this.repo, {this.brain = const DisabledAiBrain()});
  final ChatMemoryRepository repo;
  final AiBrainProvider brain;
  static const channel = MethodChannel('petserve/wake');
  VoiceSession? _session;

  void attach() => channel.setMethodCallHandler(_detected);

  void dispose() {
    channel.setMethodCallHandler(null);
    _session?.cancel();
    _session = null;
  }

  Future<void> _heard(String id, String words) async {
    try {
      await channel.invokeMethod<void>('heard', {'id': id, 'text': words});
    } on PlatformException {
      // The transcript is only a hint on the notification.
    } on MissingPluginException {
      // No wake service on this platform.
    }
  }

  Future<String?> _detected(MethodCall call) async {
    final id = call.arguments;
    if (call.method != 'detected' ||
        id is! String ||
        id.isEmpty ||
        _session != null) {
      return null;
    }

    final session = _session = VoiceSession();
    var heard = false, review = false, stop = false;
    try {
      await session.run(
        wakeId: id,
        questions: ChatQuestion(repo, brain),
        runner: ActionRunner(ActionSlot(repo)),
        revision: await repo.revision(),
        continuous: await VoiceSettings.menuConversation(),
        active: () => _session == session,
        // MainActivity may be behind another app. commandReady checks the
        // actual display, lock, service, call and alarm state on Android.
        foreground: () => true,
        microphone: (_, _) async {},
        heard: (words) => unawaited(_heard(id, words)),
        show: (plan, temporary) {
          review =
              !temporary &&
              plan != null &&
              plan.steps.any((step) => step.editable);
        },
        present: (reply) {
          heard = true;
          stop = reply.stopWake;
          return reply.handsFree;
        },
      );
      if (stop) return 'stop';
      if (review) return 'review';
      return heard ? 'ok' : 'cancel';
    } catch (_) {
      return null;
    } finally {
      if (_session == session) _session = null;
    }
  }
}
