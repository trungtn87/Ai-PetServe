import '../remote_desktop/desk_chat.dart';
import '../shared_memory/remember.dart';
import 'ai_brain_provider.dart';
import 'gemini_ai_brain_provider.dart';
import 'models/ai_response.dart';

/// Tên trong cột `model_used` cho câu Z tự trả lời.
const localModel = 'petserve.local';

/// Tên trong cột `model_used` cho câu do AI trên PC trả lời.
const deskModel = 'petserve.pc';

/// Báo cho màn hình biết đang hỏi AI trên điện thoại.
const phoneModel = 'petserve.phone';

/// PC đã nhận câu hỏi nhưng chưa trả lời được. Không tự hỏi AI khác.
const deskNoReply = 'DESK_NO_REPLY';

/// Chữ ghi dưới mỗi câu trả lời.
String routeLabel(String? modelUsed) => switch (modelUsed) {
  null || localModel => 'Tại máy',
  deskModel => 'AI trên PC',
  _ => 'AI trên điện thoại',
};

/// AI trên điện thoại, kể cả khi đang đi qua [AiRouter]. Null khi AI tắt.
GeminiAiBrainProvider? phoneBrain(AiBrainProvider brain) => switch (brain) {
  final AiRouter router => router.phone,
  final GeminiAiBrainProvider phone => phone,
  _ => null,
};

/// Chọn ngả cho câu cần AI: PC đang mở AI thì hỏi PC, không thì hỏi AI trên
/// điện thoại. Việc Z tự làm được đã tách ra trước khi tới đây.
class AiRouter implements AiBrainProvider {
  AiRouter({required this.phone, this.desk});

  final GeminiAiBrainProvider phone;
  final DeskChat? desk;

  @override
  Future<AiResponse> generateReply({
    required String prompt,
    ChatActionContext? actions,
    List<String> contextMemories = const [],
  }) async {
    final desk = this.desk;
    final peer = await desk?.ready();
    if (desk != null && peer != null) {
      if (actions != null && !await actions.current()) return _stopped;
      actions?.onRoute?.call(deskModel);
      final answer = await desk.ask(
        peer,
        prompt.trim(),
        history: contextMemories,
        memoryRules: mayRemember(prompt)
            ? (await phone.configLoader()).memoryRules
            : null,
        commands: actions?.commands ?? false,
        current: actions?.current,
      );
      switch (answer) {
        case DeskAnswered(:final text, :final memories, :final remember):
          return AiResponse(
            text: text,
            modelUsed: deskModel,
            metadata: {
              if (memories.isNotEmpty) 'memories': memories,
              'remember': ?remember,
            },
          );
        case DeskSilent(:final reason):
          return AiResponse(
            text: reason,
            modelUsed: deskModel,
            isError: true,
            errorCode: deskNoReply,
          );
        case DeskRefused():
          break;
      }
      if (actions != null && !await actions.current()) return _stopped;
    }
    actions?.onRoute?.call(phoneModel);
    return phone.generateReply(
      prompt: prompt,
      actions: actions,
      contextMemories: contextMemories,
    );
  }

  static const _stopped = AiResponse(
    text: 'Đã dừng hỏi AI.',
    isError: true,
    errorCode: 'STALE_OR_CANCELLED',
  );

  void dispose() {
    desk?.close();
    phone.dispose();
  }
}
