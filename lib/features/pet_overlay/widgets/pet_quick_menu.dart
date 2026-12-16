import 'package:material_ui/material_ui.dart';

/// Menu nhanh hiện khi giữ Z: mở chat, nói, giao việc cho máy tính và nút nhạc.
class PetQuickMenu extends StatelessWidget {
  const PetQuickMenu({
    super.key,
    required this.onChat,
    required this.onVoice,
    required this.onDesk,
    required this.onMusic,
    required this.onClose,
    this.onPause,
    this.onPauseMenu,
    this.playing = false,
    this.musicBusy = false,
    this.note,
  });

  final VoidCallback onChat;
  final VoidCallback onVoice;
  final VoidCallback onDesk;

  /// Nhận 'previous', 'play', 'pause' hoặc 'next'.
  final void Function(String action) onMusic;
  final VoidCallback onClose;
  final ValueChanged<int>? onPause;
  final ValueChanged<bool>? onPauseMenu;
  final bool playing;
  final bool musicBusy;

  /// Câu trả lời ngắn của trình phát nhạc, ví dụ "Đang phát Bài A."
  final String? note;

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
            Row(
              children: <Widget>[
                _MenuButton(
                  key: const Key('pet-menu-chat'),
                  icon: Icons.chat_bubble_outline,
                  label: 'Chat',
                  onTap: onChat,
                ),
                _MenuButton(
                  key: const Key('pet-menu-voice'),
                  icon: Icons.mic_none,
                  label: 'Nói',
                  onTap: onVoice,
                ),
                _MenuButton(
                  key: const Key('pet-menu-desk'),
                  icon: Icons.computer,
                  label: 'Máy tính',
                  onTap: onDesk,
                ),
              ],
            ),
            const Divider(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                IconButton(
                  key: const Key('pet-menu-previous'),
                  tooltip: 'Bài trước',
                  icon: const Icon(Icons.skip_previous),
                  onPressed: music == null ? null : () => music('previous'),
                ),
                IconButton.filledTonal(
                  key: const Key('pet-menu-play'),
                  tooltip: playing ? 'Tạm dừng' : 'Phát nhạc',
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                  onPressed: music == null
                      ? null
                      : () => music(playing ? 'pause' : 'play'),
                ),
                IconButton(
                  key: const Key('pet-menu-next'),
                  tooltip: 'Bài sau',
                  icon: const Icon(Icons.skip_next),
                  onPressed: music == null ? null : () => music('next'),
                ),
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
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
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
              Text(label, style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}
