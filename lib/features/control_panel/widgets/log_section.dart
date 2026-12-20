import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../app_log.dart';

/// Nhật ký trong Cài đặt › Nâng cao: Xem, Xuất, Xóa.
class LogSection extends StatefulWidget {
  const LogSection({
    super.key,
    required this.log,
    this.share,
    this.onPing,
    this.statusLine,
  });

  final AppLog log;
  final Future<bool> Function(String text)? share;
  final Future<void> Function()? onPing;
  final String? statusLine;

  @override
  State<LogSection> createState() => _LogSectionState();
}

class _LogSectionState extends State<LogSection> {
  List<String>? _lines;
  bool _open = false;

  Future<void> _load() async {
    final lines = await widget.log.lines();
    if (mounted) setState(() => _lines = lines);
  }

  Future<void> _toggleView() async {
    if (_open) {
      setState(() => _open = false);
      return;
    }
    setState(() => _open = true);
    await _load();
  }

  Future<void> _export() async {
    final lines = await widget.log.lines();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (lines.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Nhật ký đang trống.')),
      );
      return;
    }
    final share = widget.share;
    final shared = await (share == null
        ? widget.log.shareLogFile(lines)
        : share(lines.join('\n')));
    if (mounted && !shared) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Không mở được bảng chia sẻ.')),
      );
    }
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa nhật ký?'),
        content: const Text('Mọi dòng nhật ký trên máy sẽ bị xóa.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Thôi'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.log.clear();
    if (_open) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final lines = _lines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(PetServeSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Nhật ký',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: PetServeSpace.xs),
                Text(
                  'Lưu trên máy ${widget.log.keepDays} ngày gần nhất, đã che khóa và mật khẩu. '
                  'Chỉ gửi đi khi bạn bấm Xuất.',
                  style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                ),
                const SizedBox(height: PetServeSpace.md),
                Wrap(
                  spacing: PetServeSpace.sm,
                  runSpacing: PetServeSpace.sm,
                  children: <Widget>[
                    FilledButton.tonalIcon(
                      key: const Key('log-view'),
                      onPressed: () => unawaited(_toggleView()),
                      icon: Icon(
                        _open
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                      ),
                      label: Text(_open ? 'Ẩn' : 'Xem'),
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('log-export'),
                      onPressed: () => unawaited(_export()),
                      icon: const Icon(Icons.ios_share_rounded, size: 18),
                      label: const Text('Xuất'),
                    ),
                    TextButton.icon(
                      key: const Key('log-clear'),
                      onPressed: () => unawaited(_clear()),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa'),
                    ),
                  ],
                ),
                if (_open) ...<Widget>[
                  const SizedBox(height: PetServeSpace.md),
                  Container(
                    key: const Key('log-lines'),
                    height: lines != null && lines.isNotEmpty ? 360 : null,
                    padding: const EdgeInsets.all(PetServeSpace.md),
                    decoration: BoxDecoration(
                      color: tokens.surfaceMuted,
                      borderRadius: BorderRadius.circular(PetServeRadius.sm),
                      border: Border.all(color: tokens.border),
                    ),
                    child: lines == null
                        ? const Center(child: CircularProgressIndicator())
                        : lines.isEmpty
                        ? Text(
                            'Chưa có dòng nào.',
                            style: TextStyle(color: tokens.textSecondary),
                          )
                        : ListView.builder(
                            shrinkWrap: false,
                            primary: false,
                            itemCount: lines.length,
                            // Dòng mới nhất ở trên.
                            itemBuilder: (_, i) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Text(
                                lines[lines.length - 1 - i],
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (widget.onPing != null) ...<Widget>[
          const SizedBox(height: PetServeSpace.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(PetServeSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Kiểm tra kết nối với Z nổi',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  if (widget.statusLine != null) ...<Widget>[
                    const SizedBox(height: PetServeSpace.xs),
                    Text(
                      widget.statusLine!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: PetServeSpace.md),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      await widget.onPing!();
                      if (_open) await _load();
                    },
                    icon: const Icon(Icons.network_ping_rounded, size: 18),
                    label: const Text('Ping Overlay'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
