import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum VoiceMode {
  dictate('Soạn tin', 'Nghe rồi chờ bạn bấm Gửi.', Icons.mic_none),
  once(
    'Một lệnh',
    'Chạy lệnh đơn giản, đọc kết quả rồi dừng.',
    Icons.record_voice_over_outlined,
  ),
  conversation(
    'Hội thoại',
    'Nghe tiếp tối đa 8 giây sau mỗi câu trả lời. Nói “dừng nghe” để kết thúc.',
    Icons.graphic_eq,
  );

  const VoiceMode(this.label, this.detail, this.icon);
  final String label, detail;
  final IconData icon;
}

class VoiceSettings {
  const VoiceSettings([this.mode = VoiceMode.dictate]);
  final VoiceMode mode;
  static const _menuKey = 'voice.menuConversation';
  static const key = 'voice.controls';

  static Future<VoiceSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    // Older builds appended .tap to the mode. Ignore the obsolete gesture.
    final value = (prefs.getString(key) ?? '').split('.').first;
    final mode =
        VoiceMode.values.where((m) => m.name == value).firstOrNull ??
        VoiceMode.dictate;
    return VoiceSettings(mode);
  }

  // Menu commands never dictate, even if the chat microphone does.
  static Future<bool> menuConversation() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    // Preserve the old shortcut's choice only for users who enabled it.
    // After migration, changing the chat mic cannot enable a second turn here.
    return prefs.getBool(_menuKey) ??
        prefs.getString(key) == 'conversation.tap';
  }

  static Future<void> setMenuConversation(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_menuKey, value)) {
      throw StateError('preferences');
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_menuKey) == null &&
        prefs.getString(key) == 'conversation.tap') {
      await setMenuConversation(true);
    }
    if (!await prefs.setString(key, mode.name)) {
      throw StateError('preferences');
    }
  }

  Future<VoiceSettings?> choose(BuildContext context) {
    var selected = mode;
    return showDialog<VoiceSettings>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          title: const Text('Chế độ mic'),
          scrollable: true,
          contentPadding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in VoiceMode.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(item.icon),
                  title: Text(item.label),
                  subtitle: Text(item.detail),
                  selected: selected == item,
                  selectedColor: Theme.of(context).colorScheme.onSurface,
                  selectedTileColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  trailing: selected == item
                      ? const Icon(Icons.check_circle)
                      : null,
                  onTap: () => update(() => selected = item),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Giữ Z nổi → Ra lệnh để dùng mic ngoài chat. Chọn Nói để nhập chữ.',
                ),
              ),
              if (selected != VoiceMode.dictate)
                const Text(
                  'Z đọc kết quả thành tiếng. Google nhận giọng có thể dùng mạng. Khi đang soạn dở hoặc phiên dịch, mic chỉ nhập chữ.',
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, VoiceSettings(selected)),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }
}
