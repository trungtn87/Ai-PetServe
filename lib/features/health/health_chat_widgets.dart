import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'health_chat.dart';

const healthPrivacy =
    'Số liệu nằm trên máy. Khi bạn bật “Hỏi về sức khỏe trong Chat” và hỏi trong Chat, Z chỉ gửi số tổng cho Gemini hoặc cho Claude nếu Gemini lỗi và bạn đã bật dự phòng Claude.';

const healthWarning = '''Khi bạn hỏi về sức khỏe trong Chat, Z gửi số tổng về bước chân, giờ ngủ hoặc chuyến đạp cho Gemini bản miễn phí.
Google có thể cho người đọc nội dung này và dùng để cải thiện sản phẩm. Google khuyên không gửi thông tin cá nhân lên bản miễn phí. Số đã gửi không lấy lại được.
Khi Gemini lỗi hoặc hết lượt, Z gửi các số đó cho Claude nếu bạn đang bật "Dùng Claude khi Gemini lỗi".
Không gửi bản đồ hay vị trí. Đoạn chat sức khỏe chỉ lưu trên điện thoại này.''';

class HealthChatSwitch extends StatefulWidget {
  const HealthChatSwitch({super.key});
  @override
  State<HealthChatSwitch> createState() => _HealthChatSwitchState();
}

class _HealthChatSwitchState extends State<HealthChatSwitch> {
  bool? _enabled;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final enabled = await healthChatEnabled();
      if (mounted) setState(() => _enabled = enabled);
    } catch (_) {
      if (mounted) setState(() => _enabled = false);
    }
  }

  Future<void> _toggle(bool value) async {
    if (value) {
      final consent = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          title: const Text('Gửi số sức khỏe cho Gemini?'),
          content: const Text(healthWarning),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Để sau'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Bật'),
            ),
          ],
        ),
      );
      if (consent != true || !mounted) return;
    }
    setState(() => _enabled = null);
    try {
      if (await (await SharedPreferences.getInstance()).setBool(
        healthChatKey,
        value,
      )) {
        if (mounted) setState(() => _enabled = value);
        return;
      }
    } catch (_) {}
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa lưu được cài đặt Chat.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: SwitchListTile(
      key: const Key('health-chat'),
      value: _enabled ?? false,
      onChanged: _enabled == null ? null : _toggle,
      title: const Text('Hỏi về sức khỏe trong Chat'),
      subtitle: const Text(healthPrivacy),
    ),
  );
}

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
