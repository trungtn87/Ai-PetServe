import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/alarm_platform.dart';
import '../data/vocab_repository.dart';
import 'z_vocab_grader.dart';

enum AlarmStage {
  ringing,
  graceMute,
  evaluating,
  offlineFallback,
  emergencyEscape,
  dismissedBriefing,
}

class AlarmSessionController extends ChangeNotifier {
  AlarmSessionController({
    required this.platform,
    required this.vocabulary,
    required this.grader,
  });
  final AlarmPlatform platform;
  final VocabRepository vocabulary;
  final ZVocabGrader grader;
  static const emergencyPhrase =
      'TOI XAC NHAN TAT BAO THUC VA TU CHIU TRACH NHIEM';
  String? sessionId, alarmId;
  String label = '', feedback = '', sentence = '', corrected = '';
  bool englishMission = true;
  Vocab? word;
  AlarmStage stage = AlarmStage.ringing;
  bool answerPaused = false;
  String sentenceDraft = '',
      spellingDraft = '',
      firstDraft = '',
      secondDraft = '';

  Future<void> updateAnswerPause(bool paused) async {
    if (stage != AlarmStage.graceMute && stage != AlarmStage.offlineFallback) {
      return;
    }
    try {
      await platform.invoke<void>('setAnswerPaused', {
        'sessionId': sessionId,
        'paused': paused,
      });
    } catch (_) {
      feedback = 'Chưa cập nhật được đồng hồ. Bài đang nhập đã được giữ lại.';
      _notify();
    }
  }

  int remainingMillis = 60000;
  bool busy = false, _disposed = false, _finishing = false;
  final List<(String, int)> math = [];
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> sync(Map<String, dynamic> snapshot) async {
    if (_finishing) return;
    final next = snapshot['sessionId'] as String;
    if (next != sessionId) {
      sessionId = next;
      alarmId = snapshot['alarmId'] as String;
      label = snapshot['label'] as String? ?? '';
      sentenceDraft = spellingDraft = firstDraft = secondDraft = '';
      englishMission = snapshot['englishMission'] != false;
      word = null;
      feedback = '';
      sentence = '';
      corrected = '';
      // Stable across process death; never change the challenge on retry.
      math.clear();
      if (englishMission) {
        final seed = next.codeUnits.fold<int>(
          0,
          (a, b) => ((a * 31) + b) & 0x7fffffff,
        );
        final random = Random(seed);
        for (var i = 0; i < 2; i++) {
          final a = 11 + random.nextInt(19),
              b = 2 + random.nextInt(7),
              c = 1 + random.nextInt(10);
          math.add(('$a × $b − $c', a * b - c));
        }
        unawaited(_loadWord(next));
      }
    }
    stage = switch (snapshot['stage']) {
      'GRACE_MUTE' => AlarmStage.graceMute,
      'EVALUATING' => AlarmStage.evaluating,
      'OFFLINE_FALLBACK' => AlarmStage.offlineFallback,
      'EMERGENCY_ESCAPE' => AlarmStage.emergencyEscape,
      _ => AlarmStage.ringing,
    };
    answerPaused = snapshot['answerPaused'] == true;
    remainingMillis = (snapshot['remainingMillis'] as num? ?? 0).toInt();
    _notify();
  }

  Future<void> _loadWord(String session) async {
    try {
      final selected = await vocabulary.pickDailyVocab(session);
      if (session == sessionId) word = selected;
    } catch (_) {
      if (session != sessionId) return;
      feedback =
          'Không đọc được kho từ. Thử tải lại hoặc dùng cửa thoát khẩn cấp.';
    }
    _notify();
  }

  Future<void> refresh() async {
    final snapshot = await platform.active();
    if (snapshot != null) await sync(snapshot);
  }

  /// Close the ringing screen only after Android confirms the queue is empty.
  Future<bool> dismissDirectly() async {
    final session = sessionId;
    var close = false;
    await _guard(() async {
      if (session == null || englishMission || stage != AlarmStage.ringing) {
        return;
      }
      final next = await platform.invoke<Map>('dismissAlarmPermanently', {
        'id': alarmId,
        'sessionId': session,
        'direct': true,
      });
      if (sessionId != session || _disposed) return;
      if (next == null) {
        close = true;
      } else {
        await sync(Map<String, dynamic>.from(next));
      }
    });
    return close && sessionId == session;
  }

  Future<void> mission() => _guard(() async {
    if (!englishMission) return;
    await platform.invoke<Map>('pauseRingtoneForMission', {
      'durationSec': 60,
      'sessionId': sessionId,
    });
    await refresh();
    if (word == null) await _loadWord(sessionId!);
  });
  Future<void> emergency() => _guard(() async {
    if (!englishMission) return;
    await platform.invoke<void>('beginEmergencyEscape');
    await refresh();
  });
  Future<void> backToRinging() => _guard(() async {
    await platform.invoke<void>('resumeRingtoneImmediately');
    await refresh();
  });
  Future<void> _guard(Future<void> Function() operation) async {
    if (busy) return;
    busy = true;
    _notify();
    try {
      await operation();
    } catch (_) {
      feedback = 'Thao tác chưa hoàn tất. Vui lòng thử lại.';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> submit(String input) => _guard(() async {
    if (word == null || stage != AlarmStage.graceMute) return;
    final session = sessionId;
    sentence = input.trim();
    feedback = '';
    await platform.invoke<Map>('beginEvaluation', {'sessionId': session});
    await refresh();
    VocabGrade? result;
    try {
      result = await grader.grade(word!, sentence);
    } catch (_) {}
    if (session != sessionId || _disposed) return;
    final accepted =
        await platform.invoke<bool>('finishEvaluation', {
          'sessionId': session,
          'passed': result?.passed ?? false,
          'fallback': result == null,
        }) ??
        false;
    if (session != sessionId || _disposed) return;
    if (!accepted) {
      await refresh();
      return;
    }
    if (result?.passed == true) {
      corrected = result!.corrected;
      await _dismiss(learned: true);
    } else {
      feedback = result == null
          ? 'Không thể chấm trực tuyến. Gõ từ tiếng Anh và giải hai phép tính để hoàn thành.'
          : result.feedbackVi;
      await refresh();
    }
  });
  Future<void> submitOffline(String spelling, String first, String second) =>
      _guard(() async {
        await updateAnswerPause(false);
        await refresh();
        if (stage != AlarmStage.offlineFallback || word == null) return;
        if (spelling.trim().toLowerCase() != word!.word.toLowerCase() ||
            int.tryParse(first.trim()) != math[0].$2 ||
            int.tryParse(second.trim()) != math[1].$2) {
          feedback = 'Chưa đúng. Kiểm tra chính tả và cả hai phép tính.';
          return;
        }
        if (await platform.invoke<bool>('acceptOfflineAnswer', {
              'sessionId': sessionId,
            }) !=
            true) {
          await refresh();
          return;
        }
        sentence = spelling.trim();
        corrected = '';
        await _dismiss(learned: true);
      });
  Future<void> submitEmergency(String confirmation) => _guard(() async {
    if (confirmation != emergencyPhrase) {
      feedback = 'Chuỗi xác nhận chưa khớp chính xác.';
      return;
    }
    await _dismiss(learned: false, confirmation: confirmation);
  });
  Future<void> _dismiss({required bool learned, String? confirmation}) async {
    _finishing = true;
    try {
      // Commit once before stopping the service so process death cannot lose progress.
      if (learned) {
        await vocabulary.complete(
          sessionId!,
          word!,
          sentence: sentence,
          corrected: corrected,
        );
      }
      await platform.invoke<void>('dismissAlarmPermanently', {
        'id': alarmId,
        'sessionId': sessionId,
        'emergencyConfirmation': ?confirmation,
      });
      stage = AlarmStage.dismissedBriefing;
      feedback = learned
          ? ''
          : 'Đã tắt khẩn cấp. Phiên này không tính tiến độ học.';
    } finally {
      _finishing = false;
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
