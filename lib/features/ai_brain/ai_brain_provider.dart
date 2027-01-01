import 'models/ai_response.dart';

class ChatActionContext {
  const ChatActionContext({
    required this.current,
    required this.confirm,
    this.interpreter,
    this.music,
    this.playbackContext,
    this.onRoute,
    this.commands = false,
  });

  /// Cho AI viết lại câu Z chưa hiểu thành một câu lệnh mẫu. AI không chạy gì.
  final bool commands;

  /// Báo ngả đang hỏi, dạng tên mô hình như trong [AiResponse.modelUsed].
  final void Function(String modelUsed)? onRoute;
  final String? interpreter;
  final Future<String?> Function()? playbackContext;
  final Future<AiResponse> Function(String action, String value)? music;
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

/// Default in both engines. Stored credentials cannot enable a remote fallback.
class DisabledAiBrain implements AiBrainProvider {
  const DisabledAiBrain();

  @override
  Future<AiResponse> generateReply({
    required String prompt,
    ChatActionContext? actions,
    List<String> contextMemories = const [],
  }) async => const AiResponse(
    text: 'AI đang tạm tắt. Z chỉ xử lý lệnh trên máy.',
    modelUsed: 'petserve.local',
    errorCode: 'AI_DISABLED',
    isError: true,
  );
}
