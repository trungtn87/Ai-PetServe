import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/painting.dart' show Offset, Size;

import '../core/config.dart';
import '../core/game.dart';
import '../core/progress.dart';
import 'board_painter.dart' show BoardPainter;

typedef Death = ({
  int tick,
  int id,
  double column,
  double y,
  double size,
  TowerType? by,
});

/// Dấu vết chỉ để nhìn: quái vừa chết, kỹ năng vừa dùng. Đọc trạng thái trận
/// sau mỗi khung hình, không ghi gì ngược lại nên phát lại vẫn y nguyên.
class BoardFx {
  final deaths = <Death>[];
  var _alive = <int, (Robot, double)>{};

  /// Nhịp chạy thêm sau khi trận ngã ngũ, để vụ nổ cuối diễn nốt thật chậm.
  double after = 0;

  /// Số quái hạ liền nhau, con sau cách con trước không quá một giây.
  int combo = 0, comboAt = -1000;
  static const comboFrom = 8, comboGap = hz;
  Skill? skill;
  // Nhịp quái đào đất chui xuống hoặc ngoi lên, ấu thể hóa quái lớn, và Nữ
  // chúa gọi bầy.
  final _under = <int, bool>{}, _young = <int>{};
  final emerged = <int, int>{}, dived = <int, int>{}, hatched = <int, int>{};
  int calledAt = -1000;
  int? _calls;
  int skillAt = -1000, strikeAt = -1000, strikeRow = 0;
  int? strikeSecond;

  /// Luật chạy 30 nhịp mỗi giây, màn hình vẽ dày hơn. Số này đi từ 0 tới 1
  /// giữa hai nhịp để quái và đạn trượt đều. Đứng yên thì bằng 1.
  final pace = ValueNotifier(1.0);

  /// Chỗ đứng ở nhịp trước, tính theo ô. Ghi ngay trước mỗi nhịp luật.
  final was = Map<Object, Offset>.identity();
  void remember(Game game) {
    was.clear();
    for (final r in game.robots) {
      was[r] = BoardPainter.robotCenter(r, _unit, game.tick);
    }
    for (final d in game.dogs) {
      was[d] = Offset(d.x - .5, d.y);
    }
    if (game.mission case final m? when m.maxHealth > 0) {
      was[m] = Offset(m.x - .5, m.y);
    }
  }

  // Bàn mà mỗi ô rộng cao đúng 1.
  static const _unit = Size(columns * 1.0, wallRow * 1.0);

  /// Nhịp trùm gục. Vụ nổ dây chuyền dài [fallTicks] nhịp.
  int? fellAt;
  Mother? _felled;
  static const fallTicks = 54;

  static const splatTicks = 40;
  static const _most = 40;

  /// Năng lượng vừa về tới đồng hồ: 1 lúc chạm, về 0 sau vài nhịp.
  double landing(Game game) {
    if (game.progress.reduced) return 0;
    var best = 0.0;
    for (final d in deaths) {
      final age = game.tick - d.tick - 22;
      if (age >= 0 && age < 6) best = best > 1 - age / 6 ? best : 1 - age / 6;
    }
    return best;
  }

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

  double? chuteX;
  int _chuteTick = 0;

  void observe(Game game) {
    if (game.machine case final m? when m.kind == ZoneMachine.chute) {
      final target = m.column.toDouble();
      final delta = (game.tick - _chuteTick) / 6;
      chuteX = game.progress.reduced || m.running || chuteX == null
          ? target
          : chuteX! + (target - chuteX!).clamp(-delta, delta);
      _chuteTick = game.tick;
    }
    _moves(game);
    if (game.mother case final m? when m.core.hp <= 0 && _felled != m) {
      _felled = m;
      fellAt = game.tick;
    }
    if (game.strikeRow case final row? when game.tick - strikeAt > hz) {
      strikeAt = game.tick;
      strikeRow = row;
      strikeSecond = game.secondRow;
    }
    final now = <int, (Robot, double)>{
      for (final r in game.robots)
        if (r.hp > 0)
          r.id: (
            r,
            r is BossPart
                ? (r.core ? 2.4 : 1.2)
                : switch (r.type) {
                    RobotType.swarm => .5,
                    RobotType.heavy => r.leader ? 2.6 : 1.5,
                    RobotType.runner || RobotType.larva => .75,
                    _ => 1.0,
                  },
          ),
    };
    for (final e in _alive.entries) {
      if (now.containsKey(e.key)) continue;
      final (r, size) = e.value;
      if (r.role == MissionRole.carrier && r.travel == 0) continue;
      combo = game.tick - comboAt <= comboGap ? combo + 1 : 1;
      comboAt = game.tick;
      // Trùm có cảnh nổ riêng.
      if (r is BossPart && r.core) continue;
      if (deaths.length >= _most) deaths.removeAt(0);
      deaths.add((
        tick: game.tick,
        id: e.key,
        column: r.x,
        y: r.y,
        size: size,
        by: r.slayer,
      ));
    }
    _alive = now;
    deaths.removeWhere((d) => game.tick - d.tick > splatTicks);
  }
}
