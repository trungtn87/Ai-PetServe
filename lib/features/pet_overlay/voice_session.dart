import 'dart:async';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../actions/coordinator.dart';
import '../actions/plan.dart';
import '../ai_brain/chat_question.dart';
import '../personal_memory/personal_memory_screen.dart';
import '../remote_desktop/desk_jobs.dart';
import 'voice_conversation.dart';
import 'voice_input.dart';
import 'voice_question.dart';

/// One user-initiated series of Android recognition and speech turns. The
/// menu and chat share the same native owner, cancellation and approval rules.
class VoiceSession {
  String? _owner;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    unawaited(_release());
  }

  Future<void> _release() async {
    final owner = _owner;
    if (owner == null) return;
    _owner = null;
    try {
      await VoiceInput.channel.invokeMethod<void>('endCommands', {
        'command': owner,
      });
    } on PlatformException {
      // The engine may already be gone.
    } on MissingPluginException {
      // No audio session on this platform.
    }
  }

  Future<void> run({
    required ActionRunner runner,
    required (int, int) revision,
    required bool continuous,
    required bool Function() active,
    required bool Function() foreground,
    required Future<void> Function(bool listening, bool followUp) microphone,
    required void Function(Plan? plan, bool temporary) show,
    required VoiceReply Function(VoiceReply reply) present,
    void Function(String draft)? draft,
    void Function(String words)? heard,
    ChatQuestion? questions,
    void Function(String modelUsed)? asking,
    DeskJobController? desk,
    Plan? transient,
    String? wakeId,
  }) async {
    bool live() => !_cancelled && active();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!live()) return;
      final id = await VoiceInput.channel.invokeMethod<String>(
        'beginCommands',
        wakeId == null ? null : {'wakeId': wakeId},
      );
      _owner = id;
      if (id == null || !live()) return;
      final args = {'language': 'vi-VN', 'command': id};
      Future<bool> ready() async =>
          live() &&
          foreground() &&
          await VoiceInput.channel.invokeMethod<bool>('commandReady', args) ==
              true &&
          live() &&
          foreground();
      final conversation = VoiceConversation(
        runner: runner,
        revision: revision,
        ready: ready,
        continuous: continuous,
        desk: desk,
        transient: transient,
        ask: questions == null
            ? null
            : (words, answering) => askByVoice(
                questions,
                words,
                answering: answering,
                onRoute: asking,
              ),
        show: (plan, temporary) {
          if (live()) show(plan, temporary);
        },
      );
      var again = false;
      while (live() && await conversation.current()) {
        if (!live()) return;
        String? words;
        try {
          await microphone(true, again);
          if (!live()) return;
          words = await VoiceInput.channel.invokeMethod<String>('listen', {
            ...args,
            'followUp': again,
          });
        } finally {
          if (live()) await microphone(false, again);
        }
        if (!live() || words == null || words.trim().isEmpty) return;
        // VoiceActivity closes its own Android task before Flutter resumes.
        for (var i = 0; i < 30 && live() && !foreground(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        if (!live() || !foreground()) return;
        // Shown so a wrong transcript can be told apart from a missing
        // command. A private note never leaves its own screen.
        if (privateNoteCommand(words) == null) heard?.call(words.trim());
        final outcome = await conversation.hear(words.trim());
        if (!live()) return;
        final reply = present(outcome);
        if (reply.note != null || !await ready()) return;
        var text = reply.text;
        // Voice controls replay only the answer. Never re-enter hear() or
        // resubmit a draft. Bound retries in case of repeated speaker echo.
        for (var replay = 0; ; replay++) {
          final spoken = VoiceInput.channel.invokeMethod<Object?>('speak', {
            ...args,
            'text': text,
            'rate': prefs.getDouble('voice.rate') ?? 1.0,
          });
          if (replay == 0 && reply.draft != null) draft?.call(reply.draft!);
          final result = await spoken;
          if (!live()) return;
          if (result == true) break;
          if (replay >= 3 ||
              (result != 'repeat' && result != 'short') ||
              !await ready()) {
            return;
          }
          text = result == 'short' ? reply.concise : reply.text;
        }
        if (reply.finish || !continuous) return;
        again = true;
      }
    } finally {
      await _release();
    }
  }
}
