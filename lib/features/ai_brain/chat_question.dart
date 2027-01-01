import '../actions/coordinator.dart';
import '../actions/guess.dart';
import '../actions/plan.dart';
import '../health/health_chat.dart';
import '../health/health_question.dart';
import '../memory/conversation_events.dart';
import '../memory/memory_repository.dart';
import '../memory/models/chat_message.dart';
import '../shared_memory/controller.dart';
import '../shared_memory/remember.dart';
import '../shared_memory/talk.dart';
import 'action_claim.dart';
import 'ai_brain_provider.dart';
import 'ai_routes.dart';
import 'models/ai_response.dart';

/// Ghi chú dưới câu trả lời: mã các điều Z nhớ đã gửi kèm và điều vừa tự nhớ,
/// không phải nội dung, để điều đã quên không còn sót lại trong lịch sử chat.
const _usedPrefix = 'memories:', _savedMark = ';saved:';

String? _memoryNote(ChatMessage message) {
  final note = message.sentNote;
  return message.private || note == null || !note.startsWith(_usedPrefix)
      ? null
      : note.substring(_usedPrefix.length);
}

List<String> usedMemories(ChatMessage message) => [
  for (final id
      in (_memoryNote(message) ?? '').split(_savedMark).first.split(','))
    if (id.isNotEmpty) id,
];

/// Mã điều Z đã tự nhớ từ lượt này.
String? savedMemory(ChatMessage message) {
  final parts = (_memoryNote(message) ?? '').split(_savedMark);
  return parts.length == 2 ? parts[1] : null;
}

/// Các lượt hỏi AI trong Chat, để chuyển sang PC. Bỏ câu Z tự làm tại máy, câu
/// sức khỏe và chuyện tiền bạc.
List<TalkExchange> talkExchangesOf(List<ChatMessage> messages) => [
  for (var i = 1; i < messages.length; i++)
    if (messages[i - 1] case final asked when asked.role == ChatRole.user)
      if (messages[i] case final answer
          when answer.role == ChatRole.model &&
              answer.modelUsed != null &&
              answer.modelUsed != localModel &&
              !ActionClaim.made(asked.content, answer.content))
        (
          question: asked.content,
          answer: answer.content,
          at: answer.createdAt,
          private:
              asked.private ||
              answer.private ||
              Planner.keepsLocal(asked.content),
        ),
];

/// [remembered] là true khi Z vừa tự nhớ một điều. [ask] là điều Z muốn hỏi
/// trước khi nhớ, chỉ giữ trong RAM. [guess] là việc AI hiểu từ câu này, null
/// khi AI trả lời bình thường. [plan] là thẻ "Mình hiểu là…" vừa đặt.
typedef ChatAnswer = ({
  AiResponse response,
  bool saved,
  bool remembered,
  JudgedMemory? ask,
  Guess? guess,
  Plan? plan,
});

/// Một câu cần AI, dùng chung cho Chat và giọng nói. Chỉ lưu vào lịch sử khi có
/// câu trả lời, nên lỗi mạng không để lại câu hỏi lẻ trong Chat.
class ChatQuestion {
  const ChatQuestion(this.repository, this.brain);

  final ChatMemoryRepository repository;
  final AiBrainProvider brain;

  bool get available => brain is! DisabledAiBrain;

  static const keptLocal =
      'Có chuyện tiền bạc hoặc ghi chú riêng nên Z không gửi cho AI. Hãy bỏ phần đó rồi gửi lại.';

  static const _understood = 'Mình hiểu là: ';
  static const unsure = 'Z chưa hiểu chắc câu này nên chưa làm gì.';

  /// [answering] là câu Z vừa hỏi lại, khi [text] là câu trả lời cho nó.
  Future<ChatAnswer> ask(
    String text, {
    HealthQuestion? health,
    String? answering,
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
    final slot = ActionSlot(repository);
    final commands =
        health == null && !Planner.forAi(text) && (await slot.read()).$1;
    final actions = ChatActionContext(
      commands: commands,
      current: current,
      confirm: (_) async => false,
      onRoute: onRoute,
    );

    ChatAnswer done(AiResponse response, {bool saved = false}) =>
        (
          response: response,
          saved: saved,
          remembered: false,
          ask: null,
          guess: null,
          plan: null,
        );

    AiResponse reply;
    String? note;
    Guess? guess;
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
        contextMemories: historyForAi(
          snapshot.contextMemories,
          commands: commands,
        ),
      );
      if (commands && !reply.isError) guess = Guess.read(reply.text);
      if (!reply.isError &&
          guess == null &&
          ActionClaim.made(text, reply.text)) {
        guess = const GuessNone();
        reply = const AiResponse(
          text: ActionClaim.notDone,
          modelUsed: localModel,
        );
      } else if (guess != null) {
        reply = AiResponse(
          text: switch (guess) {
            GuessDo(:final command) => '$_understood$command.',
            GuessAsk(:final question) => question,
            GuessNone() => unsure,
          },
          modelUsed: reply.modelUsed,
          isFallbackUsed: reply.isFallbackUsed,
          metadata: reply.metadata,
        );
      }
      if (reply.metadata['memories'] case final List<Object?> ids
          when ids.isNotEmpty) {
        note = '$_usedPrefix${ids.join(',')}';
      }
    }
    if (!await current() ||
        reply.isError && !(keepErrors?.call() ?? false)) {
      return done(reply);
    }

    Plan? plan;
    if (guess case GuessDo(:final command)) {
      plan = await ActionRunner(slot).propose(
        command,
        heard: answering == null ? text : '$answering · $text',
        learn: answering == null,
      );
      reply = AiResponse(
        text: plan == null
            ? '${reply.text} Đang có thẻ khác chờ. Hãy xử lý thẻ đó rồi gửi lại.'
            : '${reply.text} Bấm Làm trên thẻ để chạy.',
        modelUsed: reply.modelUsed,
        isFallbackUsed: reply.isFallbackUsed,
        metadata: reply.metadata,
      );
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
    if (question == null) return done(reply);

    String? remembered;
    JudgedMemory? ask;
    if (reply.metadata['remember'] case final MemoryProposal proposal
        when !reply.isError && !private) {
      final memory = SharedMemory.instance;
      final result = await memory.consider(proposal, text);
      remembered = result.saved?.id;
      ask = result.ask;
      if (remembered != null) {
        note = '${note ?? _usedPrefix}$_savedMark$remembered';
      }
    }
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
    if (answer == null && remembered != null) {
      // Không còn câu trả lời để kèm nút Hoàn tác, nên không giữ điều này.
      await SharedMemory.instance.forget(remembered);
      remembered = null;
    }
    return (
      response: reply,
      saved: answer != null,
      remembered: remembered != null,
      ask: answer == null ? null : ask,
      guess: guess,
      plan: plan,
    );
  }

  /// Bỏ các lượt cũ có chuyện tiền bạc cùng câu trả lời của chúng, và các lượt
  /// AI bản cũ nhận đã làm việc nó không làm, để AI không viết theo.
  /// Lượt Z đã hiểu thành lệnh thì viết lại đúng dạng, để AI không chép câu
  /// "Mình hiểu là" thay cho câu lệnh.
  static List<String> historyForAi(
    List<String> lines, {
    bool commands = false,
  }) {
    final kept = <String>[];
    var skip = false;
    var question = '';
    for (final line in lines) {
      if (line.startsWith('user:')) {
        question = line.substring('user:'.length);
        skip = Planner.keepsLocal(question);
      } else if (!skip &&
          line.startsWith('model:') &&
          ActionClaim.made(question, line.substring('model:'.length))) {
        skip = true;
        if (kept.isNotEmpty && kept.last.startsWith('user:')) {
          kept.removeLast();
        }
      }
      if (skip || line.isEmpty) continue;
      final understood = commands
          ? _understoodLine.firstMatch(line)?.group(1)
          : null;
      kept.add(understood == null ? line : 'model: [[VIỆC]] $understood');
    }
    return kept;
  }

  static final _understoodLine = RegExp('^model: $_understood(.+?)\\. ');

  /// Câu hỏi về số bước, giờ ngủ hay chuyến đạp của chính người dùng.
  Future<HealthQuestion?> healthIn(String text) async => mayAskHealth(text)
      ? healthQuestion(
          text,
          (await repository.readConversation(limit: 10)).messages,
          DateTime.now(),
        )
      : null;
}
