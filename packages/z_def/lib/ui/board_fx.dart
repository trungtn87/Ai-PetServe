import '../core/config.dart';
import '../core/game.dart';
import '../core/progress.dart';

typedef Death = ({int tick, int id, double column, double y, double size});

/// Dấu vết chỉ để nhìn: quái vừa chết, kỹ năng vừa dùng. Đọc trạng thái trận
/// sau mỗi khung hình, không ghi gì ngược lại nên phát lại vẫn y nguyên.
class BoardFx {
  final deaths = <Death>[];
  var _alive = <int, (double, double, double)>{};
  Skill? skill;
  // Nhịp quái đào đất chui xuống hoặc ngoi lên, ấu thể hóa quái lớn, và Nữ
  // chúa gọi bầy.
  final _under = <int, bool>{}, _young = <int>{};
  final emerged = <int, int>{}, dived = <int, int>{}, hatched = <int, int>{};
  int calledAt = -1000;
  int? _calls;
  int skillAt = -1000, strikeAt = -1000, strikeRow = 0;
  int? strikeSecond;

  static const splatTicks = 40;
  static const _most = 40;

  void cast(Skill value, int tick) {
    skill = value;
    skillAt = tick;
  }

  static const digTicks = 12, hatchTicks = 14, callTicks = 20;

  void _moves(Game game) {
    final ids = <int>{};
    for (final r in game.robots) {
      ids.add(r.id);
      if (r.type == RobotType.digger || r is BossPart) {
        final was = _under[r.id];
        if (was != null && was != r.submerged) {
          (r.submerged ? dived : emerged)[r.id] = game.tick;
          (r.submerged ? emerged : dived).remove(r.id);
        }
        _under[r.id] = r.submerged;
      } else if (r.type == RobotType.larva) {
        _young.add(r.id);
      } else if (_young.remove(r.id)) {
        hatched[r.id] = game.tick;
      }
    }
    for (final m in [_under, emerged, dived, hatched]) {
      m.removeWhere((id, _) => !ids.contains(id));
    }
    _young.removeWhere((id) => !ids.contains(id));
    final m = game.mother;
    final calls = m == null ? null : m.produced + m.abilityIndex;
    if (_calls != null && calls != null && calls > _calls!) {
      calledAt = game.tick;
    }
    _calls = calls;
  }

  void observe(Game game) {
    _moves(game);
    if (game.strikeRow case final row? when game.tick - strikeAt > hz) {
      strikeAt = game.tick;
      strikeRow = row;
      strikeSecond = game.secondRow;
    }
    final now = <int, (double, double, double)>{
      for (final r in game.robots)
        if (r.hp > 0)
          r.id: (
            r.column.toDouble(),
            r.y,
            r is BossPart
                ? (r.core ? 2.4 : 1.2)
                : switch (r.type) {
                    RobotType.swarm => .5,
                    RobotType.heavy => 1.5,
                    RobotType.runner || RobotType.larva => .75,
                    _ => 1.0,
                  },
          ),
    };
    for (final e in _alive.entries) {
      if (now.containsKey(e.key)) continue;
      if (deaths.length >= _most) deaths.removeAt(0);
      deaths.add((
        tick: game.tick,
        id: e.key,
        column: e.value.$1,
        y: e.value.$2,
        size: e.value.$3,
      ));
    }
    _alive = now;
    deaths.removeWhere((d) => game.tick - d.tick > splatTicks);
  }
}
