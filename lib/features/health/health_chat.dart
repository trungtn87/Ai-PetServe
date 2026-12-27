import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ai_brain/ai_brain_provider.dart';
import '../ai_brain/gemini_ai_brain_provider.dart';
import '../ai_brain/health_prompt.dart';
import '../ai_brain/models/ai_response.dart';
import 'health_question.dart';
import 'health_summary.dart';
import 'sleep.dart';
import 'steps.dart';

const healthChatKey = 'health_chat_enabled';
const healthChannel = MethodChannel('petserve/health_chat');

Future<bool> healthChatEnabled() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getBool(healthChatKey) ?? false;
  } on MissingPluginException {
    return false;
  }
}

Future<HealthData> readHealth(Set<HealthPart> parts) async {
  final states = <HealthPart, String>{};
  final steps = <DateTime, int>{};
  final sleeps = <Sleep>[];
  final rides = <SavedRide>[];
  int? goal;
  for (final part in parts) {
    try {
      final data = (await healthChannel
          .invokeMapMethod<Object?, Object?>(part.name)
          .timeout(const Duration(seconds: 10)))!;
      states[part] = data['state'] as String;
      Iterable<Map<Object?, Object?>> rows(String name) =>
          (data[name] as List? ?? const []).cast<Map<Object?, Object?>>();
      switch (part) {
        case HealthPart.steps:
          goal = await const StepsStore().goal();
          for (final row in rows('days')) {
            steps[DateTime.parse(row['day'] as String)] = row['steps'] as int;
          }
        case HealthPart.sleep:
          sleeps.addAll(rows('sleeps').map(Sleep.fromMap));
        case HealthPart.rides:
          for (final row in rows('rides')) {
            rides.add((
              start: DateTime.fromMillisecondsSinceEpoch(
                (row['startedAt'] as int) + (row['offset'] as int),
                isUtc: true,
              ),
              duration: Duration(milliseconds: row['duration'] as int),
              km: (row['km'] as num).toDouble(),
            ));
          }
      }
    } catch (_) {
      states[part] = 'error';
    }
  }
  return HealthData(
    states: states,
    steps: steps,
    goal: goal,
    sleeps: sleeps,
    rides: rides,
  );
}

typedef HealthReply = ({AiResponse response, String? sentNote});

Future<HealthReply> answerHealth({
  required HealthQuestion question,
  required String text,
  required AiBrainProvider brain,
  required Future<bool> Function() current,
}) async {
  // App và Z nổi có thể đổi phiên hoặc tắt chia sẻ trong khi lưu câu hỏi.
  Future<bool> allowed() async => await current() && await healthChatEnabled();
  if (!await allowed()) {
    return (
      response: const AiResponse(
        text: 'Đã dừng hỏi sức khỏe. Chưa gửi số liệu.',
        modelUsed: 'petserve.local',
        isError: true,
      ),
      sentNote: null,
    );
  }
  final summary = summarizeHealth(
    await readHealth(question.parts),
    DateTime.now(),
  );
  if (summary.text.isEmpty) {
    return (
      response: AiResponse(text: summary.notice, modelUsed: 'petserve.local'),
      sentNote: null,
    );
  }
  final prompt = HealthPrompt(summary.text, question.history);
  AiResponse reply;
  try {
    if (brain is! GeminiAiBrainProvider) throw StateError('Gemini');
    reply = await brain.generateReply(
      prompt: text,
      health: prompt,
      actions: ChatActionContext(current: allowed, confirm: (_) async => false),
    );
  } catch (_) {
    reply = const AiResponse(
      text: 'Z chưa trả lời được câu hỏi sức khỏe. Bạn thử lại nhé.',
      isError: true,
    );
  }
  final recipients = prompt.recipients.join(' và ');
  return (
    response: AiResponse(
      text: [
        reply.text,
        if (summary.notice.isNotEmpty) summary.notice,
      ].join('\n'),
      modelUsed: reply.modelUsed,
      isFallbackUsed: reply.isFallbackUsed,
      isError: reply.isError,
      errorCode: reply.errorCode,
    ),
    sentNote: recipients.isEmpty
        ? null
        : 'Đã gửi $recipients: ${summary.label} ›\n${summary.text}',
  );
}
