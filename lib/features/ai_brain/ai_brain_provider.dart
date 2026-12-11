import 'models/ai_response.dart';

/// Contract for AI inference backends (local, remote LLM, or mock).
abstract interface class AiBrainProvider {
  Future<AiResponse> generateReply({
    required String prompt,
    List<String> contextMemories = const <String>[],
  });
}
