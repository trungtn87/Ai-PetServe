import '../memory/models/chat_message.dart';
import 'ai_config.dart';

const healthRules = '''Người dùng hỏi về số liệu sức khỏe của chính họ. Chỉ dùng các số trong phần SỐ LIỆU, không tự tính thêm hay đoán số thiếu.
- Trả lời thẳng câu hỏi trong 2–4 câu, nêu đúng số.
- Giờ ngủ là điện thoại ước đoán: phải nói là ước đoán và nói số đêm thiếu.
- Phần ghi "chưa đủ để so" thì nói chưa đủ số, không nêu xu hướng.
- "Không ghi chuyến nào" nghĩa là chưa ghi, không có nghĩa là không đạp.
- Không chẩn đoán, không nhắc tên bệnh hay thuốc, không chấm điểm, không khẳng định nguyên nhân.
- Chỉ gợi ý việc thường ngày khi người dùng hỏi nên làm gì.
- Người dùng kể triệu chứng thì khuyên gặp bác sĩ. Đau ngực, khó thở, ngất hay dấu hiệu gấp thì bảo gọi 115 ngay, nói câu này đầu tiên.
- Không nói đã lưu, đã đặt hay đã nhắc điều gì.''';

/// One instance per request, including both Gemini attempts and C1 fallback.
class HealthPrompt {
  HealthPrompt(this.summary, this.history);
  final String summary;
  final List<ChatMessage> history;
  final recipients = <String>{};

  Map<String, dynamic> body(AiConfig config, String question) {
    final rules = config.rules.trim();
    final core = rules.startsWith('[core.md]')
        ? rules.split('\n[phone.md]').first.trim()
        : '';
    final system = [
      config.systemPrompt.trim(),
      core,
      healthRules,
    ].where((s) => s.isNotEmpty).join('\n\n');
    Map<String, dynamic> turn(String role, String text) => {
      'role': role,
      'parts': [
        {'text': text},
      ],
    };
    return {
      'systemInstruction': {
        'parts': [
          {'text': system},
        ],
      },
      'contents': [
        for (final message in history)
          if (message.private) turn(message.role.name, message.content),
        turn('user', '$summary\n\n$question'),
      ],
    };
  }
}
