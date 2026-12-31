import 'package:flutter/services.dart';

import '../ai_brain/ai_brain_provider.dart';
import '../ai_brain/ai_routes.dart';
import '../ai_brain/health_prompt.dart';
import '../ai_brain/models/ai_response.dart';
import 'drive/health_drive.dart';
import 'health_question.dart';
import 'health_summary.dart';
import 'sleep.dart';
import 'steps.dart';

const healthChannel = MethodChannel('petserve/health_chat');

Future<HealthData> readHealth(Set<HealthPart> parts) async {
  final states = <HealthPart, String>{};
  final steps = <DateTime, int>{};
  final sleeps = <Sleep>[];
  final rides = <SavedRide>[];
  int? goal;
  for (final part in parts) {
    try {
      if (part == HealthPart.steps) {
        final data = await HealthDrive.shared.readSteps(
          phone: healthChannel
              .invokeMapMethod<Object?, Object?>('steps')
              .timeout(const Duration(seconds: 5))
              .then((map) => StepsResult.fromMap(map!)),
        );
        states[part] = data.state;
        steps.addAll(data.days);
        goal = await const StepsStore().goal();
        continue;
      }
      final data = (await healthChannel
          .invokeMapMethod<Object?, Object?>(part.name)
          .timeout(const Duration(seconds: 10)))!;
      states[part] = data['state'] as String;
      Iterable<Map<Object?, Object?>> rows(String name) =>
          (data[name] as List? ?? const []).cast<Map<Object?, Object?>>();
      switch (part) {
        case HealthPart.steps:
          break;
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

/// No history, provider or credentials are needed to display these aggregates.
Future<AiResponse> answerHealth(HealthQuestion question) async =>
    _local(await _summary(question));

Future<HealthSummary> _summary(HealthQuestion question) async =>
    summarizeHealth(await readHealth(question.parts), DateTime.now());

AiResponse _local(HealthSummary summary, [String? note]) => AiResponse(
  text: [
    if (summary.text.isNotEmpty) summary.text,
    if (summary.notice.isNotEmpty) summary.notice,
    ?note,
  ].join('\n'),
  modelUsed: localModel,
);

typedef HealthReply = ({AiResponse response, String? sentNote});

/// Gửi số tổng cho Gemini, Gemini lỗi thì Claude. Không qua PC, không kèm Điều
/// Z nhớ. Không có số hoặc AI không trả lời được thì hiện số ngay tại máy.
Future<HealthReply> replyHealth({
  required HealthQuestion question,
  required String text,
  required AiBrainProvider brain,
  required ChatActionContext actions,
}) async {
  final summary = await _summary(question);
  final phone = phoneBrain(brain);
  if (summary.text.isEmpty || phone == null || !await actions.current()) {
    return (response: _local(summary), sentNote: null);
  }
  actions.onRoute?.call(phoneModel);
  final prompt = HealthPrompt(summary.text, question.history);
  AiResponse? reply;
  try {
    reply = await phone.generateReply(
      prompt: text,
      health: prompt,
      actions: actions,
    );
  } catch (_) {
    // Số liệu tại máy vẫn trả lời được.
  }
  final recipients = prompt.recipients.join(' và ');
  final sentNote = recipients.isEmpty
      ? null
      : 'Đã gửi $recipients: ${summary.label} ›\n${summary.text}';
  if (reply == null || reply.isError) {
    return (
      response: _local(summary, 'Z chưa hỏi được AI nên chỉ hiện số liệu.'),
      sentNote: sentNote,
    );
  }
  return (
    response: AiResponse(
      text: [
        reply.text,
        if (summary.notice.isNotEmpty) summary.notice,
      ].join('\n'),
      modelUsed: reply.modelUsed,
      isFallbackUsed: reply.isFallbackUsed,
    ),
    sentNote: sentNote,
  );
}
