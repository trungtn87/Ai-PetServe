import 'dart:convert';

import 'config.dart';
import 'game_map.dart';

/// Tên tệp map theo thứ tự hiện trên màn chọn map.
const List<String> mapFiles = ['hai_canh.json', 'duong_cheo.json', 'dai_ngan.json'];

GameConfig parseConfig(String source) =>
    GameConfig.fromJson(jsonDecode(source) as Map<String, Object?>);

GameMap parseMap(String source) =>
    GameMap.fromJson(jsonDecode(source) as Map<String, Object?>);
