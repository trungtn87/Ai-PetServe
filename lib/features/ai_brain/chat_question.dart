import '../actions/plan.dart';
import '../health/health_chat.dart';
import '../health/health_question.dart';
import '../memory/conversation_events.dart';
import '../memory/memory_repository.dart';
import '../memory/models/chat_message.dart';
import 'ai_brain_provider.dart';
import 'ai_routes.dart';
import 'models/ai_response.dart';

/// Ghi chú dưới câu trả lời: mã các điều Z nhớ đã gửi kèm, không phải nội dung,
/// để điều đã quên không còn sót lại trong lịch sử chat.
const _usedPrefix = 'memories:';

List<String> usedMemories(ChatMessage message) {
  final note = message.sentNote;
  if (message.private || note == null || !note.startsWith(_usedPrefix)) {
    return const [];
  }
  return note.substring(_usedPrefix.length).split(',');
}

typedef ChatAnswer = ({AiResponse response, bool saved});

/// Một câu cần AI, dùng chung cho Chat và giọng nói. Chỉ lưu vào lịch sử khi có
/// câu trả lời, nên lỗi mạng không để lại câu hỏi lẻ trong Chat.
class ChatQuestion {
  const ChatQuestion(this.repository, this.brain);

  final ChatMemoryRepository repository;
  final AiBrainProvider brain;

  bool get available => brain is! DisabledAiBrain;

  static const keptLocal =
      'Có chuyện tiền bạc hoặc ghi chú riêng nên Z không gửi cho AI. Hãy bỏ phần đó rồi gửi lại.';

  Future<ChatAnswer> ask(
    String text, {
    HealthQuestion? health,
    bool phoneOnly = false,
    Future<bool> Function()? live,
    bool Function()? keepErrors,
    void Function(String modelUsed)? onRoute,
  }) async {
    final askedAt = DateTime.now().toUtc().millisecondsSinceEpoch;
    final snapshot = await repository.forReply();
    Future<bool> current() async =>
        (live == null || await live()) &&
        (await repository.revision()).$1 == snapshot.session;
    final actions = ChatActionContext(
      current: current,
      confirm: (_) async => false,
      onRoute: onRoute,
    );

    final AiResponse reply;
    String? note;
    if (health != null) {
      final answer = await replyHealth(
        question: health,
        text: text,
        brain: brain,
        actions: actions,
      );
      reply = answer.response;
      note = answer.sentNote;
    } else {
      final phone = phoneOnly ? phoneBrain(brain) : null;
      reply = await (phone ?? brain).generateReply(
        prompt: text,
        actions: actions,
        contextMemories: _history(snapshot.contextMemories),
      );
      if (reply.metadata['memories'] case final List<Object?> ids
          when ids.isNotEmpty) {
        note = '$_usedPrefix${ids.join(',')}';
      }
    }
    if (!await current() ||
        reply.isError && !(keepErrors?.call() ?? false)) {
      return (response: reply, saved: false);
    }

    final private = health != null;
    final question = await repository.insertMessageIfSession(
      ChatMessage(
        role: ChatRole.user,
        content: text,
        private: private,
        createdAt: askedAt,
      ),
      snapshot.session,
    );
    if (question == null) return (response: reply, saved: false);
    final answer = await repository.insertMessageIfSession(
      ChatMessage.now(
        role: ChatRole.model,
        content: reply.text,
        private: private,
        sentNote: note,
        modelUsed: reply.isError ? localModel : reply.modelUsed ?? phoneModel,
        isFallback: reply.isFallbackUsed,
      ),
      snapshot.session,
    );
    ConversationEvents.changed();
    return (response: reply, saved: answer != null);
  }

  /// Bỏ các lượt cũ có chuyện tiền bạc cùng câu trả lời của chúng.
  static List<String> _history(List<String> lines) {
    final kept = <String>[];
    var skip = false;
    for (final line in lines) {
      if (line.startsWith('user:')) {
        skip = Planner.keepsLocal(line.substring('user:'.length));
      }
      if (!skip && line.isNotEmpty) kept.add(line);
    }
    return kept;
  }

  /// Câu hỏi về số bước, giờ ngủ hay chuyến đạp của chính người dùng.
  Future<HealthQuestion?> healthIn(String text) async => mayAskHealth(text)
      ? healthQuestion(
          text,
          (await repository.readConversation(limit: 10)).messages,
          DateTime.now(),
        )
      : null;
}
