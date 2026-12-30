import 'package:material_ui/material_ui.dart';

import 'pet_menu_items.dart';
import 'voice_input.dart';
import 'voice_mode.dart';

/// Cài đặt > Menu giữ Z: bật hoặc tắt từng mục và kéo để đổi thứ tự.
class PetMenuSettings extends StatefulWidget {
  const PetMenuSettings({super.key, this.store = const PetMenuStore()});

  final PetMenuStore store;

  @override
  State<PetMenuSettings> createState() => _PetMenuSettingsState();
}

class _PetMenuSettingsState extends State<PetMenuSettings> {
  PetMenuSetup? setup;
  DailyPreferences daily = const DailyPreferences();
  bool savingDaily = false;
  bool conversation = false, savingVoice = false;
  // Why Z opens Google's listening screen instead of its own on this phone.
  String? voiceRoute;

  Future<void> _retryVoice() async {
    await VoiceInput.release('forgetRoute');
    if (!mounted) return;
    setState(() => voiceRoute = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Lần nói tới sẽ thử lại bộ nghe của Z.')),
    );
  }

  Future<void> _saveVoice(bool enabled) async {
    setState(() => savingVoice = true);
    try {
      await VoiceSettings.setMenuConversation(enabled);
      if (mounted) setState(() => conversation = enabled);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa lưu được chế độ ra lệnh.')),
        );
      }
    } finally {
      if (mounted) setState(() => savingVoice = false);
    }
  }

  Future<void> _saveDaily({bool? show, bool? count, bool? evening}) async {
    setState(() => savingDaily = true);
    try {
      final saved = await daily.save(
        show: show,
        count: count,
        evening: evening,
      );
      if (mounted) setState(() => daily = saved);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chưa lưu được tùy chọn Hôm nay.')),
        );
      }
    } finally {
      if (mounted) setState(() => savingDaily = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadRoute();
  }

  Future<void> _loadRoute() async {
    try {
      final route = await VoiceInput.channel.invokeMethod<String>('route');
      if (mounted) setState(() => voiceRoute = route);
    } catch (_) {
      // Only Android has the two listening windows.
    }
  }

  Future<void> _load() async {
    PetMenuSetup loaded;
    try {
      loaded = await widget.store.load();
    } catch (_) {
      loaded = PetMenuSetup.standard;
    }
    try {
      daily = await DailyPreferences.load();
    } catch (_) {}
    try {
      conversation = await VoiceSettings.menuConversation();
    } catch (_) {}
    if (mounted) setState(() => setup = loaded);
  }

  Future<void> _apply(PetMenuSetup next) async {
    setState(() => setup = next);
    try {
      await widget.store.save(next);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa lưu được menu giữ Z.')),
      );
    }
  }

  void _toggle(PetMenuItem item, bool on) {
    final next = setup!.toggle(item, on);
    if (next == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Menu cần giữ ít nhất một mục.')),
        );
      return;
    }
    _apply(next);
  }

  @override
  Widget build(BuildContext context) {
    final current = setup;
    if (current == null) return const SizedBox.shrink();
    return Card(
      child: ExpansionTile(
        key: const Key('pet-menu-settings'),
        leading: const Icon(Icons.touch_app_outlined),
        title: const Text('Menu giữ Z'),
        subtitle: Text(
          'Đang bật ${current.shown.length}/${PetMenuItem.values.length} mục'
          '${daily.show ? ' + Hôm nay' : ''}',
        ),
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Chọn mục hiện khi giữ Z, kéo biểu tượng bên phải để đổi thứ tự. '
              'Mục Nhạc là một hàng nút nhạc, tự hiện khi đang mở nhạc. '
              'Chạm đúp Z vẫn mở chat như cũ.',
            ),
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) {
              if (to != from) _apply(current.move(from, to));
            },
            children: <Widget>[
              for (final (index, item) in current.order.indexed)
                ListTile(
                  key: ValueKey('pet-menu-option-${item.id}'),
                  leading: Checkbox(
                    value: current.shown.contains(item),
                    onChanged: (on) => _toggle(item, on ?? false),
                  ),
                  title: Text(item.settingsLabel),
                  subtitle: switch (item) {
                    PetMenuItem.voice => const Text('Nhập chữ vào Chat'),
                    PetMenuItem.command => const Text(
                      'Nghe và trả lời ngay trên Z nổi',
                    ),
                    _ => null,
                  },
                  onTap: () => _toggle(item, !current.shown.contains(item)),
                  trailing: ReorderableDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                ),
            ],
          ),
          const Divider(),
          if (voiceRoute != null)
            ListTile(
              key: const Key('pet-menu-voice-route'),
              title: const Text('Nói bằng màn nghe của Google'),
              subtitle: Text(
                'Bộ nghe của Z không chạy trên máy này nên Z mở thẳng màn nghe của Google. $voiceRoute. Chạm để thử lại bộ nghe của Z.',
              ),
              trailing: const Icon(Icons.refresh),
              onTap: _retryVoice,
            ),
          if (current.shown.contains(PetMenuItem.command))
            SwitchListTile(
              key: const Key('pet-menu-follow-up'),
              title: const Text('Hội thoại khi ra lệnh'),
              subtitle: const Text(
                'Bật để Z nghe tiếp 8 giây sau khi trả lời. Tắt để nói một lệnh mỗi lần. Z đọc thành tiếng. Google nhận giọng có thể dùng mạng.',
              ),
              value: conversation,
              onChanged: savingVoice ? null : _saveVoice,
            ),
          SwitchListTile(
            title: const Text('Hôm nay'),
            subtitle: const Text('Thêm lối tắt ở cuối menu giữ Z.'),
            value: daily.show,
            onChanged: savingDaily ? null : (v) => _saveDaily(show: v),
          ),
          if (daily.show)
            SwitchListTile(
              title: const Text('Hiện số hạn MoneyFlow trên Z'),
              subtitle: const Text('Chỉ đếm các khoản đến hạn hôm nay.'),
              value: daily.count,
              onChanged: savingDaily ? null : (v) => _saveDaily(count: v),
            ),
          SwitchListTile(
            title: const Text('Đưa tổng kết lên đầu từ 20 giờ'),
            subtitle: const Text('Chỉ khi mở bảng Hôm nay trong ứng dụng.'),
            value: daily.evening,
            onChanged: savingDaily ? null : (v) => _saveDaily(evening: v),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: TextButton.icon(
                key: const Key('pet-menu-reset'),
                onPressed:
                    savingVoice ||
                        savingDaily ||
                        (current.isStandard &&
                            !conversation &&
                            !daily.show &&
                            !daily.count &&
                            daily.evening)
                    ? null
                    : () {
                        _apply(PetMenuSetup.standard);
                        _saveVoice(false);
                        _saveDaily(show: false, count: false, evening: true);
                      },
                icon: const Icon(Icons.restart_alt),
                label: const Text('Về mặc định'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
