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
  int skillAt = -1000, strikeAt = -1000, strikeRow = 0;
  int? strikeSecond;

  static const splatTicks = 40;
  static const _most = 40;

  void cast(Skill value, int tick) {
    skill = value;
    skillAt = tick;
  }

  void observe(Game game) {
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
