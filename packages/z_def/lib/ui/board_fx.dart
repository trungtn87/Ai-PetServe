import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/painting.dart' show Offset, Size;

import '../core/config.dart';
import '../core/game.dart';
import '../core/progress.dart';
import 'board_painter.dart' show BoardPainter, Turret;

typedef Death = ({
  int tick,
  int id,
  double column,
  double y,
  double size,
  TowerType? by,
  Robot who,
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

  /// Độ nghiêng của tháp theo ô đặt và của quái theo số hiệu, đi dần tới đích.
  final aim = <int, double>{}, tilt = <int, double>{};

  /// Hướng nòng của tháp theo ô đặt: 0 là thẳng lên, dương là sang phải.
  final yaw = <int, double>{};

  /// Ô có tháp đang quay mặt sang phải. Tranh gốc quay sang trái.
  final right = <int>{};
  final _seen = <int, Offset>{};
  int _leanTick = 0;

  /// Nghiêng nhiều nhất: tháp xô ngang một phần ba chiều cao, quái 10 độ.
  static const aimMost = .34, tiltMost = .17;

  void _lean(Game game) {
    final ticks = game.tick - _leanTick;
    if (ticks <= 0) return;
    _leanTick = game.tick;
    double ease(double? from, double to, double rate) =>
        (from ?? 0) + (to - (from ?? 0)) * (1 - math.pow(1 - rate, ticks));
    final goals = <int, double>{}, turns = <int, double>{};
    for (final s in game.shots) {
      final dx = s.x - slotColumn(s.from), dy = s.y - slotRow(s.from);
      final far = dx.abs() + dy.abs();
      goals[s.from] = far == 0 ? 0 : dx / far * aimMost;
      turns[s.from] = Turret.toward(dx, dy);
    }
    aim.removeWhere((slot, _) => game.at(slot) == null);
    yaw.removeWhere((slot, _) => game.at(slot) == null);
    right.removeWhere((slot) => game.at(slot) == null);
    for (final t in game.towers) {
      final goal = goals[t.slot], turn = turns[t.slot];
      // Nòng quay gấp để kịp phát đầu. Giữa hai phát vẫn giữ hướng, lâu không
      // bắn mới từ từ về giữa.
      if (turn != null || game.tick - t.firedAt > 5 * hz) {
        yaw[t.slot] = game.progress.reduced
            ? turn ?? 0
            : Turret.swing(
                yaw[t.slot] ?? 0,
                turn ?? 0,
                1 - math.pow(turn == null ? .94 : .5, ticks).toDouble(),
              );
      }
      // Hết quái vài giây thì mới đứng thẳng lại.
      if (goal == null && game.tick - t.firedAt < 2 * hz) continue;
      aim[t.slot] = ease(aim[t.slot], goal ?? 0, goal == null ? .06 : .3);
      // Mục tiêu lệch hẳn một bên mới quay, để tháp không lật qua lật lại.
      if (goal != null && goal > .04) right.add(t.slot);
      if (goal != null && goal < -.04) right.remove(t.slot);
    }
    final ids = <int>{};
    for (final r in game.robots) {
      ids.add(r.id);
      if (r is BossPart) continue;
      final now = BoardPainter.robotCenter(r, _unit, game.tick);
      final d = now - (_seen[r.id] ?? now), far = d.dx.abs() + d.dy.abs();
      _seen[r.id] = now;
      final goal = far < .0005 || far > 1 ? 0.0 : d.dx / far * tiltMost;
      tilt[r.id] = ease(tilt[r.id], r.leader ? goal * .5 : goal, .16);
    }
    tilt.removeWhere((id, _) => !ids.contains(id));
    _seen.removeWhere((id, _) => !ids.contains(id));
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
    _lean(game);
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
        who: r,
      ));
    }
    _alive = now;
    deaths.removeWhere((d) => game.tick - d.tick > splatTicks);
  }
}
