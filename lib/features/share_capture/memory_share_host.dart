import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../personal_memory/note_store.dart';
import '../personal_memory/personal_memory_screen.dart';
import 'image_selection.dart';
import 'receipt.dart';

/// Attach once from the main engine, after creating the app navigator key.
/// The overlay and background isolates must never claim an Android share.
class MemoryShareHost {
  MemoryShareHost(this.navigatorKey, {this.store});

  final GlobalKey<NavigatorState> navigatorKey;
  final NoteStore? store;
  static const channel = MethodChannel('petserve/private-share');
  bool _disposed = false, _taking = false, _again = false;
  Route<void>? _route;
  String? _id;
  final _interrupted = <String>{};

  void attach() {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'available') {
        unawaited(_take());
      } else if (call.method == 'interrupt') {
        if (call.arguments == _id) {
          final route = _route;
          if (route != null && route.isActive) {
            route.navigator?.removeRoute(route);
          }
        } else if (_taking) {
          _interrupted.add(call.arguments as String);
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_take()));
  }

  void dispose() {
    _disposed = true;
    channel.setMethodCallHandler(null);
  }

  Future<void> _take() async {
    if (_disposed || navigatorKey.currentState == null) return;
    if (_taking) {
      _again = true;
      return;
    }
    _taking = true;
    try {
      final data = await channel.invokeMapMethod<String, dynamic>('take');
      if (data == null) return;
      final id = _id = data['id'] as String;
      final nav = navigatorKey.currentState;
      if (_disposed ||
          nav == null ||
          !nav.mounted ||
          _interrupted.contains(id)) {
        return;
      }
      final route = _route = MaterialPageRoute<void>(
        builder: (context) => _ShareView(
          id: id,
          text: data['text'] as String?,
          desk: data['desk'] == true,
          store: store,
        ),
      );
      await nav.push(route);
    } on MissingPluginException {
      // Other platforms and app builds without the Android share bridge.
    } on PlatformException {
      // A revoked grant or an interrupted ticket must not be retried as chat.
    } finally {
      final id = _id;
      _id = null;
      _route = null;
      _interrupted.clear();
      if (id != null) {
        try {
          await channel.invokeMethod<void>('close', {'id': id});
        } on PlatformException {
          // The native alarm/Desk handoff already released this ticket.
        } on MissingPluginException {
          // The Android activity has gone away.
        }
      }
      _taking = false;
      if (_again) {
        _again = false;
        unawaited(_take());
      }
    }
  }
}

class _ShareView extends StatefulWidget {
  const _ShareView({
    required this.id,
    required this.text,
    required this.desk,
    this.store,
  });
  final String id;
  final String? text;
  final bool desk;
  final NoteStore? store;
  @override
  State<_ShareView> createState() => _ShareViewState();
}

class _ShareViewState extends State<_ShareView> {
  Uint8List? _image;
  double _aspect = 1;
  Rect _rect = Rect.zero;
  bool _busy = false;
  String? _error, _recognized;
  bool _uncertain = false;
  NoteFields? _draft;
  final _editorKey = GlobalKey<NavigatorState>();

  void _close() {
    final route = ModalRoute.of(context);
    if (route?.isCurrent == true) {
      Navigator.pop(context);
    } else if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  void _releaseImage() {
    final image = _image;
    _image = null;
    if (image != null) unawaited(MemoryImage(image).evict());
  }

  @override
  void dispose() {
    _releaseImage();
    super.dispose();
  }

  Future<void> _run(String action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final rect = _rect;
    try {
      final result = await MemoryShareHost.channel.invokeMethod<dynamic>(
        action,
        {
          'id': widget.id,
          if (action == 'recognize')
            'rect': [rect.left, rect.top, rect.right, rect.bottom],
        },
      );
      if (!mounted) return;
      if (action == 'desk') {
        _close();
      } else if (action == 'preview') {
        final data = result as Map;
        _image = data['bytes'] as Uint8List;
        _aspect = (data['width'] as int) / (data['height'] as int);
      } else {
        final data = result as Map;
        final value = (data['text'] as String).trim();
        _uncertain = (data['confidence'] as int) < 75;
        if (value.isEmpty) {
          _error = 'Chưa đọc được chữ. Chọn vùng khác hoặc nhập tay.';
        } else {
          _recognized = value;
        }
      }
    } catch (_) {
      _error = action == 'desk' ? 'Chưa chuyển được nội dung.' : 'Không đọc được ảnh. Kiểm tra quyền đọc, định dạng và dung lượng tối đa 12 MB, hoặc nhập tay.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _edit(NoteFields draft) {
    _releaseImage();
    setState(() => _draft = draft);
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    if (draft != null) {
      // Remove the draft and its dialogs as a unit when an alarm interrupts.
      return NavigatorPopHandler<void>(
        onPopWithResult: (_) => _editorKey.currentState?.maybePop(),
        child: Navigator(
          key: _editorKey,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => PersonalMemoryScreen(
              initial: draft,
              store: widget.store,
              onClose: _close,
              source: widget.text == null ? NoteSource.image : NoteSource.share,
            ),
          ),
        ),
      );
    }
    final text = widget.text;
    final image = _image;
    final recognized = _recognized;
    final hints = recognized == null
        ? null
        : _uncertain
        ? const ReceiptHints()
        : ReceiptHints.read(recognized);
    return Scaffold(
      appBar: AppBar(title: const Text('Chia sẻ vào Z')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            if (recognized != null && hints != null) ...[
              Text(
                'Kiểm tra chữ đã đọc',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (_uncertain)
                const Text(
                  'Ảnh khó đọc. Hãy kiểm tra lại từng số hoặc chọn vùng khác.',
                ),
              if (!hints.empty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      [
                        'Gợi ý từ ảnh · Chưa ghi sổ',
                        if (hints.shop != null) hints.shop!,
                        if (hints.day != null)
                          'Ngày ${hints.day!.split("-").reversed.join("/")}',
                        if (hints.total != null)
                          'Tổng ${hints.total.toString().replaceAllMapped(RegExp(r"\B(?=(\d{3})+(?!\d))"), (_) => ".")} ₫',
                      ].join('\n'),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(recognized),
              ),
              FilledButton(
                onPressed: () => _edit(hints.draft(recognized)),
                child: const Text('Sửa trước khi lưu'),
              ),
              TextButton(
                onPressed: () => setState(() => _recognized = null),
                child: const Text('Chọn vùng khác'),
              ),
            ] else if (image != null) ...[
              const Text(
                'Kéo trên ảnh để khoanh vùng chữ. Chỉ phần bên trong được nhận dạng.',
              ),
              const SizedBox(height: 12),
              ImageSelection(
                bytes: image,
                aspect: _aspect,
                selection: _rect,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _rect = value),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(
                        () => _rect = const Rect.fromLTRB(0, 0, 1, 1),
                      ),
                child: const Text('Chọn cả ảnh'),
              ),
              FilledButton(
                onPressed: _busy || _rect.isEmpty
                    ? null
                    : () => _run('recognize'),
                child: const Text('Đọc vùng đã chọn'),
              ),
            ] else ...[
              const Text('Nội dung chỉ được lưu khi bạn xác nhận.'),
              const SizedBox(height: 16),
              if (text != null) ...[
                Text(text, maxLines: 8, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () {
                          final uri = Uri.tryParse(text.trim());
                          final link =
                              uri != null &&
                              ['http', 'https'].contains(uri.scheme) &&
                              uri.host.isNotEmpty &&
                              !text.trim().contains(RegExp(r'\s'));
                          _edit(
                            NoteFields(
                              title: '',
                              body: text,
                              kind: link ? NoteKind.link : NoteKind.note,
                            ),
                          );
                        },
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('Lưu ghi chú'),
                ),
              ] else
                FilledButton.icon(
                  onPressed: _busy ? null : () => _run('preview'),
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: const Text('Đọc chữ từ ảnh'),
                ),
              if (widget.desk)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run('desk'),
                  icon: const Icon(Icons.computer),
                  label: const Text('Gửi bản gốc đến Z Desk'),
                ),
            ],
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(16),
                child: LinearProgressIndicator(),
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (text == null && recognized == null)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _edit(const NoteFields(title: '', body: '')),
                child: const Text('Nhập tay'),
              ),
            TextButton(onPressed: _close, child: const Text('Hủy')),
          ],
        ),
      ),
    );
  }
}
