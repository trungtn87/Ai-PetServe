import 'package:flutter/services.dart';

import '../core/config.dart';
import '../core/game_map.dart';
import '../core/loader.dart';
import '../core/map_validator.dart';

/// Số liệu và các map đã qua bộ kiểm tra.
class GiuCongData {
  const GiuCongData({required this.config, required this.maps, required this.rejected});

  final GameConfig config;
  final List<GameMap> maps;

  /// Map hỏng không được chơi: tên map và lỗi đầu tiên.
  final Map<String, String> rejected;
}

const _assetRoot = 'packages/giu_cong/assets';

Future<GiuCongData> loadGiuCongData([AssetBundle? bundle]) async {
  final source = bundle ?? rootBundle;
  final config = parseConfig(await source.loadString('$_assetRoot/config.json'));
  final maps = <GameMap>[];
  final rejected = <String, String>{};
  for (final file in mapFiles) {
    final map = parseMap(await source.loadString('$_assetRoot/maps/$file'));
    final errors = validateMap(map, config);
    if (errors.isEmpty) {
      maps.add(map);
    } else {
      rejected[map.name] = errors.first;
    }
  }
  maps.sort((a, b) => a.order.compareTo(b.order));
  return GiuCongData(config: config, maps: maps, rejected: rejected);
}
