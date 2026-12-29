import 'dart:async';

import 'package:z_def/ui/hub_life.dart';

/// Căn cứ chuyển động mãi nên test chờ màn yên sẽ không bao giờ xong. Mặc định
/// cho đứng yên, test riêng của Căn cứ tự bật lại.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  HubLife.frozen = true;
  await testMain();
}
