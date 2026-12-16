import 'package:material_ui/material_ui.dart';
import 'package:petserve_station/petserve_station.dart';

/// Z mini luôn là trạm ở nhà. Nếu Owner đã bật trạm và chưa tắt, chạy lại ngay
/// (mở app, dịch vụ được hệ thống khởi động lại, hoặc máy trạm vừa khởi động).
Future<void> startStation(StationRuntime runtime) async {
  try {
    final state = await runtime.store.load();
    if (state.role != RemoteRole.station) {
      state.role = RemoteRole.station;
      await runtime.store.save(state);
    }
    if (await runtime.platform.wantsAutostart()) await runtime.start();
  } on Object {
    // Owner bật lại bằng công tắc "Bật trạm".
  }
}

class ZMiniApp extends StatelessWidget {
  const ZMiniApp({super.key, required this.runtime, required this.ready});

  final StationRuntime runtime;
  final Future<void> ready;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Z mini',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFF59E0B)),
      ),
      home: ZMiniHome(runtime: runtime, ready: ready),
    );
  }
}

class ZMiniHome extends StatelessWidget {
  const ZMiniHome({super.key, required this.runtime, required this.ready});

  final StationRuntime runtime;
  final Future<void> ready;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Z mini')),
      body: FutureBuilder<void>(
        future: ready,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              const Text(
                'Điện thoại này là trạm ở nhà của PetServe Z. Z mini chỉ làm theo lệnh có chữ ký '
                'từ điện thoại chính đã ghép, không có AI, chat hay nhạc.',
              ),
              const SizedBox(height: 12),
              StationPanel(
                store: runtime.store,
                runtime: runtime,
                appName: 'Z mini',
                keepAliveHint: 'Đang nhận lệnh. Vuốt tắt màn hình app thì trạm vẫn chạy, máy khởi động lại cũng tự chạy lại.',
              ),
            ],
          );
        },
      ),
    );
  }
}
