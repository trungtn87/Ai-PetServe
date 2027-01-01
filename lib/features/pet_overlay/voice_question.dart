import '../actions/guess.dart';
import '../actions/plan.dart';
import '../ai_brain/chat_question.dart';
import 'voice_conversation.dart';

const _spokenChars = 240;

/// Đọc trọn câu ngắn. Câu dài thì đọc vài ý đầu, phần còn lại xem trong Chat.
String spokenAnswer(String text) {
  final plain = text
      .replaceAll(RegExp(r'[*_#`]+'), '')
      .replaceAll(RegExp(r'\s*\([A-Z][A-Z0-9_]+\)'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (plain.length <= _spokenChars) return plain;
  final head = StringBuffer();
  for (final part in plain.split(RegExp(r'(?<=[.!?])\s+'))) {
    if (head.length + part.length > _spokenChars) break;
    head.write('$part ');
  }
  if (head.isEmpty) {
    head.write(plain.substring(0, plain.lastIndexOf(' ', 160)));
    head.write('… ');
  }
  return '${head}Phần còn lại ở trong Chat.';
}

/// Câu cần AI nhận bằng giọng nói. Null khi AI tắt hoặc câu phải ở lại máy.
/// Quá [patience] thì ngừng chờ bằng giọng, câu trả lời vẫn hiện trong Chat.
Future<VoiceReply?> askByVoice(
  ChatQuestion chat,
  String words, {
  void Function(String modelUsed)? onRoute,
  String? answering,
  Duration patience = const Duration(seconds: 25),
}) async {
  if (!chat.available ||
      Planner.keepsLocal(words) ||
      answering == null &&
          words.trim().split(RegExp(r'\s+')).length < 2) {
    return null;
  }
  var late = false;
  try {
    final answer = await chat
        .ask(
          words,
          answering: answering,
          health: await chat.healthIn(words),
          keepErrors: () => late,
          onRoute: onRoute,
        )
        .then<ChatAnswer?>((value) => value)
        .timeout(
          patience,
          onTimeout: () {
            late = true;
            return null;
          },
        );
    if (answer == null) {
      return const VoiceReply(
        'AI đang soạn. Câu trả lời sẽ hiện trong Chat.',
        finish: true,
      );
    }
    if (answer.saved && answer.guess != null && answer.guess is! GuessNone) {
      return VoiceReply(
        spokenAnswer(answer.response.text),
        guess: answer.guess,
        plan: answer.plan,
      );
    }
    final text = answer.remembered
        ? '${spokenAnswer(answer.response.text)} Z đã nhớ thêm một điều.'
        : spokenAnswer(answer.response.text);
    return answer.saved
        ? VoiceReply(text)
        : VoiceReply(text, draft: words, explained: true, finish: true);
  } catch (_) {
    return VoiceReply(
      'Z chưa hỏi được AI. Hãy thử lại.',
      draft: words,
      explained: true,
      finish: true,
    );
  }
}
