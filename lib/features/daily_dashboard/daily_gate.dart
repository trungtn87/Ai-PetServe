import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'daily_data.dart';

/// A channel handler belongs to one engine. Several routes in the same engine
/// may be alive at once, so only the last consumer stops native observation.
final StreamController<String> _events = StreamController<String>.broadcast(
  onListen: () => dailyChannel.setMethodCallHandler((call) async {
    _events.add(call.method);
  }),
  onCancel: () async {
    dailyChannel.setMethodCallHandler(null);
    try {
      await dailyChannel.invokeMethod<void>('unwatch');
    } catch (_) {}
  },
);

class DailyGate extends StatefulWidget {
  const DailyGate({
    super.key,
    required this.source,
    required this.child,
    this.overlay = false,
    this.onClose,
  });
  final DailySource source;
  final Widget child;
  final bool overlay;
  final VoidCallback? onClose;

  @override
  State<DailyGate> createState() => _DailyGateState();
}

class _DailyGateState extends State<DailyGate> with WidgetsBindingObserver {
  int _generation = 0;
  bool _visible = false;
  bool _foreground = true;
  late final StreamSubscription<String> _screen;
  late final StreamSubscription<Map<String, dynamic>> _alarm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _screen = _events.stream.listen((event) {
      if (event == 'hide') {
        _hide();
      } else {
        _check();
      }
    });
    _alarm = widget.source.platform.events.listen((_) => _check());
    _check();
  }

  void _hide() {
    _generation++;
    if (_visible) setState(() => _visible = false);
  }

  Future<void> _check() async {
    _hide();
    final token = _generation;
    if (!_foreground) return;
    final allowed = await widget.source.available(watch: true);
    if (mounted && token == _generation && allowed) {
      setState(() => _visible = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The overlay has no Activity. It follows the native screen receiver.
    if (widget.overlay) return;
    _foreground = state == AppLifecycleState.resumed;
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _screen.cancel();
    _alarm.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_visible) {
      return KeyedSubtree(key: ValueKey(_generation), child: widget.child);
    }
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline),
                const Text(
                  'Mở khóa để xem Hôm nay.',
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: _check,
                  child: const Text('Kiểm tra lại'),
                ),
                TextButton(
                  onPressed:
                      widget.onClose ?? () => Navigator.maybePop(context),
                  child: const Text('Đóng'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
