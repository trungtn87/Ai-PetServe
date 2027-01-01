import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:material_ui/material_ui.dart';

import '../daily_dashboard/daily_data.dart';
import '../alarm/data/alarm_platform.dart';
import '../alarm/presentation/alarm_list_screen.dart';
import 'personal_memory_screen.dart';

/// Chỉ engine chính nhận bản nháp. Intent mở app không mang nội dung.
class PrivateNoteHost {
  PrivateNoteHost(this.key);
  final GlobalKey<NavigatorState> key;
  static const _name = 'petserve.private.note';
  final _inbox = ReceivePort();
  bool _disposed = false;

  void attach() {
    IsolateNameServer.removePortNameMapping(_name);
    IsolateNameServer.registerPortWithName(_inbox.sendPort, _name);
    _inbox.listen((message) async {
      if (message case (
        String? text,
        String? time,
        SendPort reply,
        int deadline,
      )) {
        bool valid() =>
            !_disposed && DateTime.now().millisecondsSinceEpoch < deadline;
        while (valid() &&
            (key.currentState == null ||
                WidgetsBinding.instance.lifecycleState !=
                    AppLifecycleState.resumed)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        final nav = key.currentState;
        reply.send(
          valid() &&
              nav != null &&
              (text == null
                  ? await openAlarm(nav, valid, time: time)
                  : await open(nav, text, valid)),
        );
      }
    });
  }

  void dispose() {
    _disposed = true;
    if (IsolateNameServer.lookupPortByName(_name) == _inbox.sendPort) {
      IsolateNameServer.removePortNameMapping(_name);
    }
    _inbox.close();
  }

  static Future<bool> open(
    NavigatorState nav,
    String text,
    bool Function() valid,
  ) async {
    final note = privateNoteCommand(text);
    if (note == null ||
        !await DailySource().available() ||
        !valid() ||
        !nav.mounted ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return false;
    }
    unawaited(
      nav.push<void>(
        MaterialPageRoute(
          builder: (_) =>
              PersonalMemoryScreen(draft: note.draft, query: note.query),
        ),
      ),
    );
    return true;
  }

  // Share the existing foreground/unlock guard. An alarm request carries
  // no chat text across engines, only the hour, and can only open the editor.
  static Future<bool> openAlarm(
    NavigatorState nav,
    bool Function() valid, {
    String? time,
  }) async {
    if (!await DailySource().available() ||
        !valid() ||
        !nav.mounted ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return false;
    }
    unawaited(
      nav.push<void>(
        MaterialPageRoute(
          builder: (_) => AlarmListScreen(
            platform: AlarmPlatform.instance,
            create: true,
            time: time,
          ),
        ),
      ),
    );
    return true;
  }

  static Future<bool> handoff(String text, Future<bool> Function() openApp) =>
      _handoff(text, openApp);

  static Future<bool> handoffAlarm(
    Future<bool> Function() openApp, {
    String? time,
  }) => _handoff(null, openApp, time: time);

  static Future<bool> _handoff(
    String? text,
    Future<bool> Function() openApp, {
    String? time,
  }) async {
    if (!await DailySource().available() || !await openApp()) return false;
    final reply = ReceivePort();
    try {
      final deadline = DateTime.now().add(const Duration(seconds: 4));
      final answer = reply.first;
      SendPort? asked;
      // App vừa được mở lại thì cổng cũ không còn ai nghe. Hễ cổng đổi thì gửi
      // lại cho cổng mới, người nhận cũ đã mất nên không mở hai lần.
      while (DateTime.now().isBefore(deadline)) {
        final port = IsolateNameServer.lookupPortByName(_name);
        if (port != null && port != asked) {
          asked = port;
          port.send((
            text,
            time,
            reply.sendPort,
            deadline.millisecondsSinceEpoch,
          ));
        }
        final opened = await Future.any<Object?>([
          answer,
          Future<Object?>.delayed(const Duration(milliseconds: 50)),
        ]);
        if (opened != null) return opened == true;
      }
      return false;
    } finally {
      reply.close();
    }
  }
}
