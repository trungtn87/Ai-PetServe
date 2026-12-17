import 'package:material_ui/material_ui.dart';

import 'pet_menu_items.dart';

/// Cài đặt > Menu giữ Z: bật hoặc tắt từng mục và kéo để đổi thứ tự.
class PetMenuSettings extends StatefulWidget {
  const PetMenuSettings({super.key, this.store = const PetMenuStore()});

  final PetMenuStore store;

  @override
  State<PetMenuSettings> createState() => _PetMenuSettingsState();
}

class _PetMenuSettingsState extends State<PetMenuSettings> {
  PetMenuSetup? setup;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    PetMenuSetup loaded;
    try {
      loaded = await widget.store.load();
    } catch (_) {
      loaded = PetMenuSetup.standard;
    }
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
          'Đang bật ${current.shown.length}/${PetMenuItem.values.length} mục',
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
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: TextButton.icon(
                key: const Key('pet-menu-reset'),
                onPressed: current.isStandard
                    ? null
                    : () => _apply(PetMenuSetup.standard),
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
