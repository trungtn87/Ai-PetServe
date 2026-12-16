import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../domain/alarm_state.dart';
import 'alarm_theme.dart';

class AlarmMissionScreen extends StatefulWidget {
  const AlarmMissionScreen({super.key, required this.controller});
  final AlarmSessionController controller;
  @override
  State<AlarmMissionScreen> createState() => _AlarmMissionScreenState();
}

class _AlarmMissionScreenState extends State<AlarmMissionScreen> {
  final _sentence = TextEditingController(),
      _first = TextEditingController(),
      _second = TextEditingController();
  @override
  void initState() {
    super.initState();
    final c = widget.controller;
    if (c.stage == AlarmStage.offlineFallback) {
      _sentence.text = c.spellingDraft;
      _first.text = c.firstDraft;
      _second.text = c.secondDraft;
    } else if (c.stage != AlarmStage.emergencyEscape) {
      _sentence.text = c.sentenceDraft;
    }
  }

  void _answerChanged(String _) {
    final c = widget.controller;
    if (c.stage == AlarmStage.offlineFallback) {
      c.spellingDraft = _sentence.text;
      c.firstDraft = _first.text;
      c.secondDraft = _second.text;
    } else if (c.stage == AlarmStage.graceMute) {
      c.sentenceDraft = _sentence.text;
    } else {
      return;
    }
    final hasAnswer = [
      _sentence,
      _first,
      _second,
    ].any((field) => field.text.trim().isNotEmpty);
    unawaited(c.updateAnswerPause(hasAnswer));
  }

  @override
  void dispose() {
    _sentence.dispose();
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final offline = c.stage == AlarmStage.offlineFallback;
    final emergency = c.stage == AlarmStage.emergencyEscape;
    final evaluating = c.stage == AlarmStage.evaluating;
    final word = c.word;
    final seconds = (c.remainingMillis / 1000).ceil();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Quay lại chuông',
          onPressed: c.busy ? null : c.backToRinging,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(
          emergency
              ? 'Tắt khẩn cấp'
              : offline
              ? 'Nhiệm vụ ngoại tuyến'
              : 'Đánh thức cùng Z',
          style: const TextStyle(fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!emergency) ...[
                Text(
                  evaluating
                      ? 'Z đang chấm bài · tối đa 5 giây'
                      : c.answerPaused
                      ? 'Đang trả lời · Tạm dừng ở $seconds giây'
                      : 'Còn $seconds giây',
                  style: TextStyle(
                    color: seconds < 15 ? alarmWarning : alarmAccent,
                  ),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: evaluating
                      ? null
                      : (c.remainingMillis / 60000).clamp(0, 1),
                  color: seconds < 15 ? alarmWarning : alarmAccent,
                ),
                const SizedBox(height: 24),
              ],
              if (emergency) ...[
                const Text(
                  'Gõ chính xác chuỗi dưới đây để ngắt chuông. Phiên này sẽ không tính tiến độ học.',
                  style: TextStyle(height: 1.6),
                ),
                const SizedBox(height: 24),
                const Text(
                  AlarmSessionController.emergencyPhrase,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 24),
              ] else if (word == null) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 16),
                const Text('Đang tải từ vựng ngoại tuyến…'),
              ] else if (offline) ...[
                Text(
                  word.meaningVi,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Câu mẫu: ${word.example.replaceAll(RegExp(RegExp.escape(word.word), caseSensitive: false), "____")}',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Gõ từ tiếng Anh đúng với nghĩa này, rồi giải hai phép tính.',
                ),
                const SizedBox(height: 24),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: alarmSurface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        word.word,
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          color: alarmAccent,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${word.pos} · ${word.ipa}',
                        style: const TextStyle(color: Color(0xFF9CA3AF)),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        word.meaningVi,
                        style: const TextStyle(fontSize: 18, height: 1.5),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Câu mẫu: ${word.example}',
                        style: const TextStyle(height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
              AlarmFeedback(c.feedback),
              Shortcuts(
                shortcuts: const {
                  SingleActivator(LogicalKeyboardKey.keyV, control: true):
                      DoNothingAndStopPropagationIntent(),
                  SingleActivator(LogicalKeyboardKey.keyV, meta: true):
                      DoNothingAndStopPropagationIntent(),
                },
                child: TextField(
                  controller: _sentence,
                  onChanged: _answerChanged,
                  autofocus: true,
                  enabled: !c.busy && !evaluating,
                  enableInteractiveSelection: false,
                  autocorrect: false,
                  enableSuggestions: false,
                  contextMenuBuilder: (_, _) => const SizedBox.shrink(),
                  minLines: emergency || offline ? 1 : 3,
                  maxLines: emergency ? 3 : 5,
                  decoration: InputDecoration(
                    labelText: emergency
                        ? 'Chuỗi xác nhận'
                        : offline
                        ? 'Từ tiếng Anh'
                        : 'Câu tiếng Anh của bạn',
                    helperText: emergency || offline
                        ? null
                        : 'Tự đặt một câu có ít nhất 5 từ.',
                  ),
                ),
              ),
              if (offline && c.math.length == 2) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _first,
                  onChanged: _answerChanged,
                  enabled: !c.busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                  ),
                  decoration: InputDecoration(labelText: '${c.math[0].$1} = ?'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _second,
                  onChanged: _answerChanged,
                  enabled: !c.busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                  ),
                  decoration: InputDecoration(labelText: '${c.math[1].$1} = ?'),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: c.busy || evaluating || (!emergency && word == null)
                    ? null
                    : () {
                        if (emergency) {
                          c.submitEmergency(_sentence.text);
                        } else if (offline) {
                          c.submitOffline(
                            _sentence.text,
                            _first.text,
                            _second.text,
                          );
                        } else {
                          c.submit(_sentence.text);
                        }
                      },
                child: Text(
                  evaluating
                      ? 'Đang chấm…'
                      : emergency
                      ? 'Xác nhận tắt khẩn cấp'
                      : 'Gửi',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
