import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:z_def/z_def.dart';

import 'daily_dashboard/daily_dashboard_screen.dart';
import 'daily_dashboard/daily_data.dart';
import 'personal_insights/personal_insights_screen.dart';
import 'personal_memory/personal_memory_screen.dart';
import 'health/health_screen.dart';
import 'alarm/presentation/countdown_screen.dart';
import 'z_def/drive_backup.dart';
import 'z_def/prefs_storage.dart';

/// Dùng chung cho Trang chủ và các lối tắt từ Android.
class AppRoutes extends NavigatorObserver {
  static const zDef = 'z_def';
  final _stack = <Route<dynamic>>[];
  TransitionRoute<dynamic>? _closingGame;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    // Sau Quay lại, ZDefHome vẫn còn sống đến hết hiệu ứng đóng màn.
    if (route.settings.name == zDef && route is TransitionRoute<dynamic>) {
      _closingGame = route;
      route.completed.then((_) => _closingGame = null);
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute == null || newRoute == null) return;
    final index = _stack.indexOf(oldRoute);
    if (index >= 0) _stack[index] = newRoute;
  }

  int _index(String name) => _stack.indexWhere((r) => r.settings.name == name);

  // Các màn con và hộp thoại không có tên. Màn tiếp theo được mở từ
  // Android luôn có tên, kể cả khi nó còn mở thêm màn con riêng.
  int _nextScreen(int index) {
    final next = _stack.indexWhere((r) => r.settings.name != null, index + 1);
    return next < 0 ? _stack.length : next;
  }

  static Future<void> openDaily(BuildContext context) async {
    final allowed = await DailySource().available();
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (!allowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hãy mở khóa và kết thúc báo thức để xem Hôm nay.'),
        ),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DailyDashboardScreen(
          memoryBuilder: (_) => const PersonalMemoryScreen(),
          insightsBuilder: (_) => const PersonalInsightsScreen(),
        ),
      ),
    );
  }

  Future<void> openZDef() async {
    final nav = navigator!;
    final closing = _closingGame;
    if (closing != null) {
      final previous = _stack.last;
      await closing.completed;
      // Một màn khác (ví dụ báo thức) có thể đã lên trước trong lúc chờ.
      if (!nav.mounted || !previous.isCurrent) return;
    }
    final game = _index(zDef);
    if (game < 0) {
      unawaited(
        nav.push<void>(
          MaterialPageRoute(
            settings: const RouteSettings(name: zDef),
            builder: (_) => ZDefHome(
              storage: const PrefsZDefStorage(),
              backup: ZDefDrive.shared,
            ),
          ),
        ),
      );
      return;
    }
    final topOfGame = _stack[_nextScreen(game) - 1];
    if (!topOfGame.isCurrent) nav.popUntil((r) => r == topOfGame);
  }

  void openCountdown() {
    final index = _index('countdown');
    if (index < 0) {
      unawaited(navigator!.push<void>(CountdownScreen.route()));
    } else {
      final target = _stack[index];
      navigator!.popUntil((r) => r == target);
    }
  }

  VoidCallback? healthSignIn;

  void openHealth() {
    final nav = navigator!;
    final health = _index(HealthScreen.routeName);
    if (health >= 0) {
      if (_index(zDef) < health) {
        final target = _stack[health];
        nav.popUntil((r) => r == target);
        return;
      }
      // Sức khỏe nằm dưới game. Chỉ gỡ cụm màn Sức khỏe cũ,
      // rồi mở lại trên trận đang chơi.
      for (final route
          in _stack.sublist(health, _nextScreen(health)).reversed) {
        nav.removeRoute(route);
      }
    }
    unawaited(nav.push<void>(HealthScreen.route(healthSignIn)));
  }
}
