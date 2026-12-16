import 'dart:async';

import 'package:flutter/material.dart';

import 'remote_desktop_store.dart';
import 'screen_control.dart';
import 'watch_widgets.dart';
import 'zdesk_client.dart';

/// R2, trên điện thoại chính: xem ảnh màn hình app ở trạm, chạm lên ảnh để trạm chạm đúng chỗ đó.
/// Ảnh chỉ nằm trong bộ nhớ của màn hình này, không lưu và không gửi đi đâu khác.
class ScreenControlScreen extends StatefulWidget {
  const ScreenControlScreen({super.key, required this.store, required this.station, this.label, this.client});

  final RemoteDesktopStore store;
  final PairedPeer station;
  final String? label;
  final ZDeskClient? client;

  @override
  State<ScreenControlScreen> createState() => _ScreenControlScreenState();
}

class _ScreenControlScreenState extends State<ScreenControlScreen> {
  late final ZDeskClient _client = widget.client ?? ZDeskClient(store: widget.store, timeout: const Duration(seconds: 20));
  ScreenFrame? _frame;
  Offset? _lastTap;
  String? _busy;
  String? _error;
  String? _errorCode;

  @override
  void initState() {
    super.initState();
    unawaited(_run('screen.view', 'Đang lấy màn hình…'));
  }

  @override
  void dispose() {
    if (widget.client == null) _client.close();
    super.dispose();
  }

  Future<void> _run(String action, String busy, {Map<String, Object?> extra = const <String, Object?>{}, Offset? tap}) async {
    if (_busy != null) return;
    setState(() {
      _busy = busy;
      _lastTap = tap;
    });
    final (frame, result) = await _client.screen(widget.station, action, extra: extra);
    if (!mounted) return;
    setState(() {
      _busy = null;
      if (frame != null) {
        _frame = frame;
        _error = null;
        _errorCode = null;
        _lastTap = null;
      } else {
        _error = result.message;
        _errorCode = result.code;
      }
    });
  }

  void _tapImage(Offset local, Size size) {
    final x = (local.dx / size.width).clamp(0.0, 1.0);
    final y = (local.dy / size.height).clamp(0.0, 1.0);
    unawaited(_run('screen.tap', 'Đang chạm…', extra: <String, Object?>{'x': x, 'y': y}, tap: Offset(x, y)));
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    final label = widget.label ?? 'app ở trạm';
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Điều khiển $label'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _busy == null ? () => unawaited(_run('screen.view', 'Đang lấy màn hình…')) : null,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: _busy == null
            ? null
            : const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3)),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (_error != null)
              Material(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(
                    children: <Widget>[
                      Expanded(child: Text(_error!)),
                      if (_errorCode == 'OTHER_APP')
                        TextButton(
                          onPressed: _busy == null ? () => unawaited(_run('screen.open', 'Đang mở app…')) : null,
                          child: const Text('Mở app'),
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: frame == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(_busy ?? 'Chưa có ảnh màn hình. Bấm Làm mới.', textAlign: TextAlign.center),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(8),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: frame.width / frame.height,
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final size = Size(box.maxWidth, box.maxHeight);
                              final tap = _lastTap;
                              return GestureDetector(
                                key: const Key('screen-image'),
                                onTapUp: _busy == null ? (d) => _tapImage(d.localPosition, size) : null,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    DecoratedBox(
                                      decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor)),
                                      child: Image.memory(frame.jpeg, fit: BoxFit.fill, gaplessPlayback: true),
                                    ),
                                    if (tap != null)
                                      Positioned(
                                        left: tap.dx * size.width - 14,
                                        top: tap.dy * size.height - 14,
                                        child: IgnorePointer(
                                          child: Container(
                                            width: 28,
                                            height: 28,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Colors.blue.withValues(alpha: 0.35),
                                              border: Border.all(color: Colors.blue, width: 2),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
            ),
            if (frame != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Ảnh lúc ${formatWhen(frame.at, frame.at)}. Chạm lên ảnh để trạm chạm đúng chỗ đó.', style: text.bodySmall),
              ),
            if (frame != null && frame.buttons.isNotEmpty)
              SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  children: <Widget>[
                    for (final button in frame.buttons)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ActionChip(
                          label: Text(button.text, overflow: TextOverflow.ellipsis),
                          onPressed: _busy == null
                              ? () => unawaited(_run(
                                    'screen.press',
                                    'Đang bấm "${button.text}"…',
                                    extra: <String, Object?>{'text': button.text},
                                    tap: Offset(button.x, button.y),
                                  ))
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy == null ? () => unawaited(_run('screen.open', 'Đang mở app…')) : null,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Mở app'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy == null ? () => unawaited(_run('screen.view', 'Đang lấy màn hình…')) : null,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Làm mới'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
