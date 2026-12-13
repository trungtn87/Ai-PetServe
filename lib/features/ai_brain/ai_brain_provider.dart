import 'models/ai_response.dart';

class ChatActionContext {
  const ChatActionContext({
    required this.current,
    required this.confirm,
    this.interpreter,
  });
  final String? interpreter;
  final Future<bool> Function() current;
  final Future<bool> Function(String description) confirm;
}

/// Contract for AI inference backends (local, remote LLM, or mock).
abstract interface class AiBrainProvider {
  Future<AiResponse> generateReply({
    required String prompt,
    ChatActionContext? actions,
    List<String> contextMemories = const <String>[],
  });
}
