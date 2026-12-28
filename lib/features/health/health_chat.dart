import 'package:flutter/services.dart';

import '../ai_brain/models/ai_response.dart';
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

/// No history, provider or credentials are needed to display these aggregates.
Future<AiResponse> answerHealth(HealthQuestion question) async {
  final summary = summarizeHealth(
    await readHealth(question.parts),
    DateTime.now(),
  );
  return AiResponse(
    text: [
      if (summary.text.isNotEmpty) summary.text,
      if (summary.notice.isNotEmpty) summary.notice,
    ].join('\n'),
    modelUsed: 'petserve.local',
  );
}
