// Ghi lại bản ghi ván mẫu dùng làm chuẩn trong test tất định.
// Chỉ chạy khi luật hoặc số liệu đổi có chủ đích, rồi ghi lý do trong PR:
//   dart run tool/write_sample_replay.dart
import 'dart:convert';
import 'dart:io';

import 'package:giu_cong/core/core.dart';

void main() {
  final config = parseConfig(File('assets/config.json').readAsStringSync());
  final map = parseMap(File('assets/maps/hai_canh.json').readAsStringSync());
  final replay = BalanceBot(config).bestRun(map).replay;
  final game = playReplay(config, map, replay);
  final out = const JsonEncoder.withIndent('  ').convert({
    'note': 'Bản ghi ván mẫu. Đổi luật hay số liệu thì chạy lại tool/write_sample_replay.dart.',
    'replay': replay.toJson(),
    'expected': describeGameState(game),
  });
  File('test/fixtures/sample_replay.json').writeAsStringSync('$out\n');
  stdout.writeln(describeGameState(game));
}
