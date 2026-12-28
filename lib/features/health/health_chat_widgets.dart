import 'package:material_ui/material_ui.dart';

const healthPrivacy =
    'Số liệu nằm trên máy. Khi bạn hỏi trong Chat, Z gửi số tổng cho Gemini, hoặc Claude khi Gemini lỗi.';

class SentNote extends StatelessWidget {
  const SentNote(this.note, {super.key});
  final String note;
  @override
  Widget build(BuildContext context) {
    final split = note.indexOf('\n');
    if (split < 0) return const SizedBox.shrink();
    return TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.centerLeft,
      ),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Số liệu đã gửi'),
          content: Text(note.substring(split + 1)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng'),
            ),
          ],
        ),
      ),
      child: Text(
        note.substring(0, split),
        style: const TextStyle(fontSize: 12),
      ),
    );
  }
}
