import 'config.dart';
import 'game.dart';
import 'game_map.dart';
import 'replay.dart';

/// Một tháp trong đội hình: loại tháp + vai trò ô + đợt xây.
class FormationItem {
  const FormationItem(this.type, this.role, this.wave);

  final TowerType type;
  final SlotRole role;
  final int wave;

  @override
  String toString() => '${_towerNames[type]} ${role.code} đ$wave';
}

const _towerNames = {TowerType.pulse: 'Xung', TowerType.slow: 'Chậm', TowerType.cannon: 'Pháo'};

/// Đội hình ghi theo vai trò ô xây, không theo tọa độ, để mang sang map khác.
class Formation {
  const Formation(this.items);

  final List<FormationItem> items;

  factory Formation.fromBuilds(GameMap map, List<BuildCommand> builds) => Formation([
        for (final b in builds) FormationItem(b.type, map.slot(b.slotId).role, b.wave),
      ]);

  /// Mỗi tháp vào ô cùng vai trò còn trống; không có thì vào ô gần nghĩa nhất.
  Replay toReplay(GameMap map, int seed) {
    final used = <String>{};
    final builds = <BuildCommand>[];
    final ordered = [...items]..sort((x, y) => x.wave.compareTo(y.wave));
    for (final item in ordered) {
      BuildSlot? pick;
      for (final role in [item.role, ...item.role.fallbacks]) {
        for (final slot in map.slots) {
          if (slot.role == role && !used.contains(slot.id)) {
            pick = slot;
            break;
          }
        }
        if (pick != null) break;
      }
      if (pick == null) continue;
      used.add(pick.id);
      builds.add(BuildCommand(item.wave, pick.id, item.type));
    }
    return Replay(mapId: map.id, seed: seed, builds: builds);
  }

  @override
  String toString() => items.join(', ');
}
