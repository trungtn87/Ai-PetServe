import 'package:material_ui/material_ui.dart';

import '../pet_menu_items.dart';

/// Menu nhanh hiện khi giữ Z. Mục nào hiện và theo thứ tự nào do người dùng
/// chọn trong Cài đặt > Menu giữ Z. Các nút chính xếp 4 nút một hàng; mục Nhạc là
/// một hàng nút nhạc riêng, ở trên nếu xếp đầu, còn lại ở dưới.
class PetQuickMenu extends StatelessWidget {
  const PetQuickMenu({
    super.key,
    required this.onChat,
    required this.onVoice,
    required this.onCommand,
    required this.onDesk,
    required this.onMusic,
    required this.onClose,
    this.onOpenApp,
    this.onMoney,
    this.onRide,
    this.onZDef,
    this.onToday,
    this.items = PetMenuSetup.defaultShown,
    this.onPause,
    this.onPauseMenu,
    this.playing = false,
    this.musicBusy = false,
    this.note,
  });

  final VoidCallback onChat;
  final VoidCallback onVoice;
  final VoidCallback onCommand;
  final VoidCallback onDesk;

  /// Nhận 'previous', 'play', 'pause', 'next' hoặc 'random'.
  final void Function(String action) onMusic;
  final VoidCallback? onOpenApp;
  final VoidCallback? onMoney;
  final VoidCallback? onRide;
  final VoidCallback? onZDef;
  final VoidCallback? onToday;

  /// Các mục cần hiện, theo thứ tự (nút chính 4 nút một hàng, cộng hàng nhạc).
  final List<PetMenuItem> items;
  final VoidCallback onClose;
  final ValueChanged<int>? onPause;
  final ValueChanged<bool>? onPauseMenu;
  final bool playing;
  final bool musicBusy;

  /// Câu trả lời ngắn của trình phát nhạc, ví dụ "Đang phát Bài A."
  final String? note;

  Widget _button(PetMenuItem item) => switch (item) {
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
      tooltip: 'Nói để nhập chữ vào Chat',
      onTap: onVoice,
    ),
    PetMenuItem.command => _MenuButton(
      key: const Key('pet-menu-command'),
      icon: item.icon,
      label: item.label,
      tooltip: 'Ra lệnh bằng giọng nói',
      onTap: onCommand,
    ),
    PetMenuItem.desk => _MenuButton(
      key: const Key('pet-menu-desk'),
      icon: item.icon,
      label: item.label,
      onTap: onDesk,
    ),
    PetMenuItem.money => _MenuButton(
      key: const Key('pet-menu-money'),
      icon: item.icon,
      label: item.label,
      tooltip: 'Mở MoneyFlow',
      onTap: onMoney,
    ),
    PetMenuItem.openApp => _MenuButton(
      key: const Key('pet-menu-app'),
      icon: item.icon,
      label: item.label,
      tooltip: 'Mở app PetServe Z',
      onTap: onOpenApp,
    ),
    PetMenuItem.ride => _MenuButton(
      key: const Key('pet-menu-ride'),
      icon: item.icon,
      label: item.label,
      tooltip: 'Mở Sức khỏe để ghi chuyến đạp',
      onTap: onRide,
    ),
    PetMenuItem.zDef => _MenuButton(
      key: const Key('pet-menu-zdef'),
      icon: item.icon,
      label: item.label,
      tooltip: 'Mở game Z def',
      onTap: onZDef,
    ),
    PetMenuItem.music => const SizedBox.shrink(),
  };

  Widget _musicRow(BuildContext context, void Function(String)? music) {
    final scheme = Theme.of(context).colorScheme;
    VoidCallback? run(String action) =>
        music == null ? null : () => music(action);
    Widget control(String key, IconData icon, String tip, String action) =>
        IconButton(
          key: Key(key),
          tooltip: tip,
          icon: Icon(icon),
          onPressed: run(action),
        );
    return Container(
      key: const Key('pet-menu-music'),
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          control(
            'pet-menu-previous',
            Icons.skip_previous,
            'Bài trước',
            'previous',
          ),
          control(
            'pet-menu-play',
            playing ? Icons.pause : Icons.play_arrow,
            playing ? 'Tạm dừng' : 'Phát nhạc',
            playing ? 'pause' : 'play',
          ),
          control('pet-menu-next', Icons.skip_next, 'Bài sau', 'next'),
          control(
            'pet-menu-random',
            Icons.shuffle,
            'Phát ngẫu nhiên',
            'random',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final music = musicBusy ? null : onMusic;
    final buttons = [
      for (final item in items)
        if (item != PetMenuItem.music) _button(item),
      if (onToday != null)
        _MenuButton(
          key: const Key('pet-menu-today'),
          icon: Icons.today_outlined,
          label: 'Hôm nay',
          onTap: onToday,
        ),
    ];
    final hasMusic = items.contains(PetMenuItem.music);
    final musicFirst = hasMusic && items.first == PetMenuItem.music;
    final mainRows = <Widget>[
      for (var row = 0; row < buttons.length; row += 4)
        Row(
          children: <Widget>[
            ...buttons.skip(row).take(4),
            for (var i = buttons.skip(row).take(4).length; i < 4; i++)
              const Expanded(child: SizedBox.shrink()),
          ],
        ),
    ];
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
            if (musicFirst) _musicRow(context, music),
            ...mainRows,
            if (hasMusic && !musicFirst) _musicRow(context, music),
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

/// A voice response in the same space as the shortcuts. No text input.
class PetCommandResult extends StatelessWidget {
  const PetCommandResult({
    super.key,
    required this.text,
    required this.active,
    required this.onClose,
    this.onReview,
    this.heard = '',
  });

  final String text, heard;
  final bool active;
  final VoidCallback onClose;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const Key('pet-command-result'),
      color: theme.colorScheme.surface,
      elevation: 6,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.graphic_eq, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Ra lệnh', style: theme.textTheme.titleSmall),
                ),
                IconButton(
                  tooltip: active ? 'Dừng phiên nói' : 'Đóng',
                  onPressed: onClose,
                  icon: Icon(active ? Icons.stop_circle_outlined : Icons.close),
                ),
              ],
            ),
            if (heard.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 6, bottom: 4),
                child: Text(
                  'Z nghe: “$heard”',
                  key: const Key('voice-heard'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(text, maxLines: 5, overflow: TextOverflow.ellipsis),
            ),
            if (onReview != null)
              TextButton(
                onPressed: onReview,
                child: const Text('Xem thẻ trong Chat'),
              ),
          ],
        ),
      ),
    );
  }
}
