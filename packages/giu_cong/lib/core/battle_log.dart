import 'config.dart';

/// Một robot lọt vào lõi.
class LeakEvent {
  const LeakEvent({
    required this.wave,
    required this.lane,
    required this.type,
    required this.tick,
    required this.hpLost,
  });

  /// Đợt, đếm từ 1.
  final int wave;
  final Lane lane;
  final RobotType type;

  /// Nhịp trong đợt.
  final int tick;
  final int hpLost;

  String toLine() => 'dot=$wave canh=${lane.code} loai=${type.name} nhip=$tick mau=$hpLost';
}

/// Nguồn mất máu nhiều nhất: một cánh trong một đợt.
class LeakSource {
  const LeakSource({
    required this.wave,
    required this.lane,
    required this.mainType,
    required this.hpLost,
  });

  final int wave;
  final Lane lane;
  final RobotType mainType;
  final int hpLost;
}

/// Tìm cặp (đợt, cánh) mất máu nhiều nhất. Bằng nhau thì lấy đợt sau.
LeakSource? mainLeakSource(List<LeakEvent> leaks) {
  if (leaks.isEmpty) return null;
  final byGroup = <String, int>{};
  for (final e in leaks) {
    final key = '${e.wave}|${e.lane.index}';
    byGroup[key] = (byGroup[key] ?? 0) + e.hpLost;
  }
  String? bestKey;
  var bestHp = -1;
  final keys = byGroup.keys.toList()..sort();
  for (final key in keys) {
    final hp = byGroup[key]!;
    if (hp >= bestHp) {
      bestHp = hp;
      bestKey = key;
    }
  }
  final parts = bestKey!.split('|');
  final wave = int.parse(parts[0]);
  final lane = Lane.values[int.parse(parts[1])];
  final byType = <RobotType, int>{};
  for (final e in leaks) {
    if (e.wave == wave && e.lane == lane) {
      byType[e.type] = (byType[e.type] ?? 0) + e.hpLost;
    }
  }
  var mainType = RobotType.normal;
  var typeHp = -1;
  for (final type in RobotType.values) {
    final hp = byType[type] ?? 0;
    if (hp > typeHp) {
      typeHp = hp;
      mainType = type;
    }
  }
  return LeakSource(wave: wave, lane: lane, mainType: mainType, hpLost: bestHp);
}

/// Câu tóm tắt cho màn kết quả.
String leakSentence(List<LeakEvent> leaks, GameConfig config) {
  final source = mainLeakSource(leaks);
  if (source == null) return 'Không robot nào lọt vào lõi.';
  final total = leaks.fold<int>(0, (sum, e) => sum + e.hpLost);
  final name = config.robot(source.mainType).name;
  final rest = total - source.hpLost;
  final tail = rest > 0 ? ' Các đợt và cánh khác mất thêm $rest máu.' : '';
  return '${source.hpLost} máu mất ở cánh ${source.lane.code}, đợt ${source.wave}, '
      'chủ yếu robot $name.$tail';
}
