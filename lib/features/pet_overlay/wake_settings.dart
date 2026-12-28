import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'wake_voice.dart';

class WakeSettings extends StatefulWidget {
  const WakeSettings({super.key});

  @override
  State<WakeSettings> createState() => _WakeSettingsState();
}

class _WakeSettingsState extends State<WakeSettings>
    with WidgetsBindingObserver {
  static const _channel = WakeVoice.channel;
  Map<String, dynamic>? _status;
  String? _busy, _message;
  Timer? _timer;
  bool _expanded = false;
  int _revision = 0;

  bool get _recording => _busy == 'learn' || _busy == 'test';
  bool get _running => _status?['running'] == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_expanded) return;
    if (state == AppLifecycleState.resumed) {
      _watch();
    } else {
      _timer?.cancel();
    }
  }

  void _watch() {
    _timer?.cancel();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_busy == null && _running) unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    final revision = ++_revision;
    try {
      final status = await _channel.invokeMapMethod<String, dynamic>('status');
      if (mounted && revision == _revision) {
        setState(() => _status = status);
      }
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() => _message = 'Chưa kiểm tra được mic. Hãy mở lại Z.');
      }
    }
  }

  Future<void> _cancel() async {
    try {
      await _channel.invokeMethod<void>('cancel');
    } on PlatformException {
      // Android also cancels training on pause and at the recording deadline.
    } on MissingPluginException {
      // Engine disposed.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_recording) unawaited(_cancel());
    super.dispose();
  }

  Future<void> _act(String method) async {
    if (_busy != null) return;
    if (method == 'arm' || method == 'delete') {
      final arm = method == 'arm';
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(arm ? 'Nghe khi dùng ứng dụng khác?' : 'Xóa mẫu gọi Z?'),
          content: Text(
            arm
                ? 'Mic sẽ nghe “Z ơi” trên máy khi màn hình mở khóa. Sau tín hiệu, Google có thể dùng mạng để nhận lệnh. Z đọc kết quả thành tiếng.\n\n'
                      'Giọng người khác hoặc tivi cũng có thể kích hoạt Z. Để tắt mic, bấm Dừng trên thông báo.'
                : 'Z sẽ quên cả ba mẫu. Muốn bật lại, bạn cần đọc lại từ đầu.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(arm ? 'Bật mic' : 'Xóa'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted || !_expanded) return;
    }
    setState(() {
      _busy = method;
      _message = null;
    });
    try {
      final result = await _channel.invokeMethod<Object?>(
        method,
        method == 'permission' ? {'notify': _status?['count'] == 3} : null,
      );
      if (method == 'test') {
        _message = result == true
            ? 'Đã nhận đúng. Lượt thử này không chạy lệnh.'
            : 'Chưa khớp. Hãy thử lại với cùng cách đọc.';
      } else if (method == 'delete') {
        _message = 'Đã xóa mẫu.';
      } else if (method == 'permission') {
        await _refresh();
        if (_status?['microphone'] != true ||
            (_status?['count'] == 3 && _status?['notifications'] != true)) {
          _message = 'Nếu Android không hỏi lại, hãy cấp quyền trong Cài đặt ứng dụng.';
        }
      }
    } on PlatformException catch (e) {
      _message = e.message ?? 'Chưa dùng được mic.';
    } catch (_) {
      _message = 'Chưa dùng được mic. Hãy thử lại.';
    } finally {
      if (mounted) await _refresh();
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = _status?['count'] as int? ?? 0;
    final trained = count == 3;
    final mic = _status?['microphone'] == true;
    final notifications = _status?['notifications'] == true;
    final message = _message ?? _status?['notice'] as String?;
    Widget button(String action, String text, IconData icon) =>
        FilledButton.icon(
          onPressed: _busy == null ? () => _act(action) : null,
          icon: Icon(icon),
          label: Text(text),
        );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(Icons.graphic_eq, color: theme.colorScheme.primary),
        title: const Text('Gọi “Z ơi”'),
        subtitle: const Text('Thử nghiệm · Ra lệnh rảnh tay'),
        shape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        onExpansionChanged: (open) {
          _expanded = open;
          if (open) {
            _watch();
          } else {
            _timer?.cancel();
            if (_recording) unawaited(_cancel());
          }
        },
        children: [
          const Divider(),
          if (_status != null) ...[
            Text(
              _running
                  ? 'Mic đang bật'
                  : trained
                  ? 'Đã học 3 mẫu · Mic đang tắt'
                  : 'Dạy Z nhận giọng bạn',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            if (!_running && !trained) ...[
              const Text(
                'Chọn nơi yên tĩnh. Mỗi lần bấm, đọc rõ “Zét ơi” một lần rồi ngưng. Giữ cách đọc giống nhau.',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: LinearProgressIndicator(
                          value: i < count ? 1 : 0,
                          borderRadius: BorderRadius.circular(4),
                          minHeight: 6,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Đã học $count/3 mẫu. Z chỉ lưu đặc trưng âm thanh trên máy sau khi đủ mẫu. Không lưu bản thu.',
                style: theme.textTheme.bodySmall,
              ),
            ] else ...[
              const Text(
                'Gọi “Z ơi”, chờ rung hoặc màn hình nghe rồi nói lệnh. Nếu mic chưa mở, chạm thông báo Gọi Z.',
              ),
              const SizedBox(height: 8),
              Text(
                _running
                    ? 'Tắt màn hình, cuộc gọi hoặc báo thức sẽ dừng mic. Bạn cần bật lại sau đó.'
                    : 'Thử nhận giọng chỉ so khớp trên máy. Hãy thử cả “chị ơi” để kiểm tra Z có nghe nhầm.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            if (_recording) ...[
              const Text(
                'Đang nghe… Hãy nói bây giờ.',
                semanticsLabel: 'Đang nghe. Hãy nói bây giờ.',
              ),
              OutlinedButton(onPressed: _cancel, child: const Text('Hủy nghe')),
            ] else if (_running)
              button('stop', 'Dừng', Icons.stop_rounded)
            else if (!mic)
              button('permission', 'Cấp quyền mic', Icons.mic_none)
            else if (!trained)
              button('learn', 'Thu mẫu ${count + 1}/3', Icons.mic_none)
            else ...[
              OutlinedButton.icon(
                onPressed: _busy == null ? () => _act('test') : null,
                icon: const Icon(Icons.hearing),
                label: const Text('Thử nhận giọng'),
              ),
              if (notifications)
                button('arm', 'Bật nghe “Z ơi”', Icons.mic_none)
              else
                button(
                  'permission',
                  'Bật thông báo để có nút Dừng',
                  Icons.notifications_outlined,
                ),
            ],
          ] else if (message == null)
            const LinearProgressIndicator(),
          if (message != null)
            Semantics(liveRegion: true, child: Text(message)),
          if (count > 0 && !_running && _busy == null)
            TextButton(
              onPressed: () => _act('delete'),
              child: const Text('Xóa mẫu giọng'),
            ),
        ],
      ),
    );
  }
}
