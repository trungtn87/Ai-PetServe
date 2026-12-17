import 'package:material_ui/material_ui.dart';

import '../pet_menu_items.dart';

/// Menu nhanh hiện khi giữ Z. Nút nào hiện và theo thứ tự nào do người dùng
/// chọn trong Cài đặt > Menu giữ Z.
class PetQuickMenu extends StatelessWidget {
  const PetQuickMenu({
    super.key,
    required this.onChat,
    required this.onVoice,
    required this.onDesk,
    required this.onMusic,
    required this.onClose,
    this.onOpenApp,
    this.items = PetMenuSetup.defaultShown,
    this.onPause,
    this.onPauseMenu,
    this.playing = false,
    this.musicBusy = false,
    this.note,
  });

  final VoidCallback onChat;
  final VoidCallback onVoice;
  final VoidCallback onDesk;

  /// Nhận 'previous', 'play', 'pause', 'next' hoặc 'random'.
  final void Function(String action) onMusic;
  final VoidCallback? onOpenApp;

  /// Các nút cần hiện, theo thứ tự (tối đa 6, 3 nút mỗi hàng).
  final List<PetMenuItem> items;
  final VoidCallback onClose;
  final ValueChanged<int>? onPause;
  final ValueChanged<bool>? onPauseMenu;
  final bool playing;
  final bool musicBusy;

  /// Câu trả lời ngắn của trình phát nhạc, ví dụ "Đang phát Bài A."
  final String? note;

  Widget _button(PetMenuItem item, void Function(String)? music) {
    VoidCallback? run(String action) =>
        music == null ? null : () => music(action);
    return switch (item) {
      PetMenuItem.chat => _MenuButton(
        key: const Key('pet-menu-chat'),
        icon: item.icon,
        label: item.label,
        onTap: onChat,
      ),
      PetMenuItem.voice => _MenuButton(
        key: const Key('pet-menu-voice'),
        icon: item.icon,
        label: item.label,
        onTap: onVoice,
      ),
      PetMenuItem.desk => _MenuButton(
        key: const Key('pet-menu-desk'),
        icon: item.icon,
        label: item.label,
        onTap: onDesk,
      ),
      PetMenuItem.previous => _MenuButton(
        key: const Key('pet-menu-previous'),
        icon: item.icon,
        label: item.label,
        tooltip: 'Bài trước',
        onTap: run('previous'),
      ),
      PetMenuItem.play => _MenuButton(
        key: const Key('pet-menu-play'),
        icon: playing ? Icons.pause : Icons.play_arrow,
        label: playing ? 'Dừng' : 'Phát',
        tooltip: playing ? 'Tạm dừng' : 'Phát nhạc',
        onTap: run(playing ? 'pause' : 'play'),
      ),
      PetMenuItem.next => _MenuButton(
        key: const Key('pet-menu-next'),
        icon: item.icon,
        label: item.label,
        tooltip: 'Bài sau',
        onTap: run('next'),
      ),
      PetMenuItem.random => _MenuButton(
        key: const Key('pet-menu-random'),
        icon: item.icon,
        label: item.label,
        tooltip: 'Phát ngẫu nhiên',
        onTap: run('random'),
      ),
      PetMenuItem.openApp => _MenuButton(
        key: const Key('pet-menu-app'),
        icon: item.icon,
        label: item.label,
        tooltip: 'Mở app PetServe Z',
        onTap: onOpenApp,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final music = musicBusy ? null : onMusic;
    return Material(
      key: const Key('pet-quick-menu'),
      color: scheme.surface.withValues(alpha: 0.97),
      elevation: 6,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Z',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (onPause != null)
                  PopupMenuButton<int>(
                    key: const Key('pet-menu-hide'),
                    tooltip: 'Tạm ẩn Z',
                    icon: const Icon(Icons.visibility_off_outlined, size: 20),
                    onOpened: () => onPauseMenu?.call(true),
                    onCanceled: () => onPauseMenu?.call(false),
                    onSelected: onPause,
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 15,
                        height: 38,
                        child: Text('Ẩn 15 phút'),
                      ),
                      PopupMenuItem(
                        value: 30,
                        height: 38,
                        child: Text('Ẩn 30 phút'),
                      ),
                      PopupMenuItem(
                        value: 60,
                        height: 38,
                        child: Text('Ẩn 1 giờ'),
                      ),
                      PopupMenuItem(
                        value: 0,
                        height: 38,
                        child: Text('Ẩn đến khi gọi lại'),
                      ),
                    ],
                  ),
                IconButton(
                  key: const Key('pet-menu-close'),
                  tooltip: 'Đóng',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: onClose,
                ),
              ],
            ),
            for (var row = 0; row < items.length; row += 3)
              Row(
                children: <Widget>[
                  for (final item in items.skip(row).take(3))
                    _button(item, music),
                  for (var i = items.skip(row).take(3).length; i < 3; i++)
                    const Expanded(child: SizedBox.shrink()),
                ],
              ),
            if (note != null && note!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  note!,
                  key: const Key('pet-menu-note'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final button = InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CircleAvatar(
              radius: 20,
              backgroundColor: scheme.primaryContainer,
              child: Icon(icon, color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ),
    );
    return Expanded(
      child: tooltip == null
          ? button
          : Tooltip(message: tooltip!, child: button),
    );
  }
}
