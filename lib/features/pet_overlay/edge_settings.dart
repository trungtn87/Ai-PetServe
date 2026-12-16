import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

abstract final class PetEdge {
  static const channel = MethodChannel('petserve/edge');

  static Future<bool> send(String action, [Object? argument]) async {
    try {
      return await channel.invokeMethod<bool>(action, argument) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> reveal() async {
    await send('resume');
  }
}

class EdgeSettings extends StatefulWidget {
  const EdgeSettings({super.key});

  @override
  State<EdgeSettings> createState() => _EdgeSettingsState();
}

class _EdgeSettingsState extends State<EdgeSettings> {
  Map<String, dynamic>? options;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await PetEdge.channel.invokeMapMethod<String, dynamic>(
        'read',
      );
      if (mounted) setState(() => options = data);
    } on MissingPluginException {
      // This setting belongs to the Android overlay.
    } on PlatformException {
      if (mounted) setState(() => options = {'supported': false});
    }
  }

  Future<void> _change(String key, int value) async {
    final saved = await PetEdge.send('set', {'key': key, 'value': value});
    if (!mounted) return;
    if (saved) {
      setState(() => options![key] = value);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa lưu được tùy chọn hiển thị Z.')),
      );
    }
  }

  Widget toggle(
    String key,
    String title, {
    bool supported = true,
    String? hint,
  }) => SwitchListTile(
    title: Text(title),
    subtitle: hint == null ? null : Text(hint),
    value: supported && options![key] != 0,
    onChanged: supported ? (v) => _change(key, v ? 1 : 0) : null,
  );

  Widget pick(
    String key,
    String title,
    int initial,
    Map<int, String> choices,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: DropdownButtonFormField<int>(
      isExpanded: true,
      decoration: InputDecoration(labelText: title),
      initialValue: options![key] as int? ?? initial,
      items: [
        for (final choice in choices.entries)
          DropdownMenuItem(value: choice.key, child: Text(choice.value)),
      ],
      onChanged: (n) {
        if (n != null) _change(key, n);
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (options == null) return const SizedBox.shrink();
    final supported = options!['supported'] == true;
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.visibility_outlined),
        title: const Text('Hiển thị Z'),
        children: [
          toggle(
            'auto',
            'Tự động nép cạnh',
            hint: 'Chạm một lần để hiện Z, chạm đúp để mở chat.',
          ),
          if (options!['auto'] != 0) ...[
            pick('delay', 'Thời gian chờ', 5, {
              for (final n in [3, 5, 10, 15, 30]) n: '$n giây',
            }),
            pick('side', 'Vị trí ẩn', 0, {
              0: 'Cạnh gần nhất',
              -1: 'Bên trái',
              1: 'Bên phải',
            }),
            pick('percent', 'Phần Z còn hiện', 20, {
              for (final n in [15, 20, 30, 40]) n: '$n%',
            }),
            pick('fade', 'Độ mờ khi ẩn', 60, {
              for (final n in [0, 30, 60, 75]) n: '$n%',
            }),
          ],
          toggle('remember', 'Ghi nhớ vị trí kéo'),
          toggle(
            'fullscreen',
            'Ẩn khi toàn màn hình',
            supported: supported,
            hint: supported
                ? 'Khi Android báo cả hai thanh hệ thống đã ẩn.'
                : 'Cần Android 11 trở lên.',
          ),
        ],
      ),
    );
  }
}
