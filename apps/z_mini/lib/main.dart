import 'package:material_ui/material_ui.dart';
import 'package:petserve_station/petserve_station.dart';

import 'z_mini_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final runtime = StationRuntime.instance;
  // Bộ máy Flutter có thể do dịch vụ trạm mở lúc máy vừa khởi động, khi chưa có màn hình.
  runApp(ZMiniApp(runtime: runtime, ready: startStation(runtime)));
}
