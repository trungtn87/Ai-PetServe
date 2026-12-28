import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../daily_dashboard/daily_data.dart';
import '../../daily_dashboard/daily_gate.dart';
import '../data/briefing_repository.dart';
import '../domain/alarm_state.dart';
import 'alarm_mission_screen.dart';
import 'alarm_ringing_screen.dart';
import 'alarm_theme.dart';
import 'morning_briefing_screen.dart';

/// Keeps a protected alarm route on top, including cold launches from Android.
class AlarmHost extends StatefulWidget {
  const AlarmHost({
    super.key,
    required this.navigatorKey,
    required this.controller,
    required this.briefing,
    required this.child,
  });
  final GlobalKey<NavigatorState> navigatorKey;
  final AlarmSessionController controller;
  final BriefingRepository briefing;
  final Widget child;
  @override
  State<AlarmHost> createState() => _AlarmHostState();
}

class _AlarmHostState extends State<AlarmHost> with WidgetsBindingObserver {
  Timer? _poll;
  StreamSubscription<Map<String, dynamic>>? _events;
  bool _checking = false, _routeOpen = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.controller.platform.supported) {
      _events = widget.controller.platform.events.listen(
        (_) => unawaited(_check()),
      );
      _startPolling();
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
      unawaited(
        widget.briefing.refresh().catchError(
          (Object _) => <Map<String, dynamic>>[],
        ),
      );
    }
  }

  bool _visible = true;
  void _startPolling() {
    _poll?.cancel();
    if (!_visible) return;
    _poll = Timer.periodic(
      _routeOpen
          ? const Duration(milliseconds: 500)
          : const Duration(seconds: 8),
      (_) => unawaited(_check()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.controller.platform.supported) return;
    _visible = state == AppLifecycleState.resumed;
    _startPolling();
    if (_visible) unawaited(_check());
  }

  Future<void> _check() async {
    if (_checking || !mounted) return;
    _checking = true;
    try {
      final snapshot = await widget.controller.platform.active();
      if (snapshot == null || !mounted) return;
      await widget.controller.sync(snapshot);
      if (!_routeOpen && mounted && widget.navigatorKey.currentState != null) {
        _routeOpen = true;
        _startPolling();
        unawaited(
          widget.navigatorKey.currentState!
              .push<void>(
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => _AlarmSessionRoute(
                    controller: widget.controller,
                    briefing: widget.briefing,
                  ),
                ),
              )
              .whenComplete(() {
                _routeOpen = false;
                if (mounted) _startPolling();
              }),
        );
      }
    } catch (_) {
      /* Native service continues while Flutter is unavailable. */
    } finally {
      _checking = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    unawaited(_events?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AlarmSessionRoute extends StatelessWidget {
  const _AlarmSessionRoute({required this.controller, required this.briefing});
  final AlarmSessionController controller;
  final BriefingRepository briefing;
  Widget _briefing(BuildContext context) {
    final source = DailySource(platform: controller.platform);
    void close() {
      if (controller.stage == AlarmStage.dismissedBriefing &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    }

    return DailyGate(
      key: ValueKey(controller.sessionId),
      source: source,
      onClose: close,
      child: MorningBriefingScreen(
        controller: controller,
        repository: briefing,
        daily: source,
        onDone: close,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: alarmTheme(),
    child: AnimatedBuilder(
      animation: controller,
      builder: (context, _) => PopScope(
        canPop: controller.stage == AlarmStage.dismissedBriefing,
        child: switch (controller.stage) {
          AlarmStage.ringing => AlarmRingingScreen(controller: controller),
          AlarmStage.dismissedBriefing => _briefing(context),
          _ => AlarmMissionScreen(
            key: ValueKey(
              '${controller.sessionId}_${controller.stage == AlarmStage.offlineFallback}_${controller.stage == AlarmStage.emergencyEscape}',
            ),
            controller: controller,
          ),
        },
      ),
    ),
  );
}
