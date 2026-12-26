part of 'game.dart';

/// Máy chiến đấu đứng trên tường trong đợt thêm. Vị trí tính theo phần trăm
/// ô, cột 4 là 400.
class WallMech {
  WallMech(this.rig, this.level, int chapter)
    : share = (pow(1.10, level - par(chapter)) * 100).round().clamp(50, 200);
  final Rig rig;
  final int level;

  /// Sức so với máy vừa cấp của chương, từ 50 tới 200 phần trăm.
  final int share;

  /// Cấp máy vừa sức với chương.
  static int par(int chapter) => 1 + chapter * 9 ~/ 20;

  /// Ở lại 20 giây, sạc 70 giây mới gọi lại được.
  static const stay = 20 * hz, recharge = 70 * hz;

  int x = 400, wait = 0, left = 0, calls = 0;

  /// Cột người chơi kéo tới. Null là máy tự đi.
  int? aim;
  int _goal = 400;
  int calledAt = -1000, firedAt = -1000;

  /// Sát thương đã gây, đơn vị 1/1000 máu như của tháp.
  int dealt = 0;
  final bombs = <WallBomb>[];

  bool get active => left > 0;
  bool get ready => left == 0 && wait == 0;
  double get column => x / 100;

  /// Sát thương một giây ở bài có máu quái [health] phần trăm. Mốc là năm
  /// Lính đột biến mỗi giây, tự tay lái thì mạnh thêm một phần tư.
  double power(int health) =>
      300 * health / 100 * share / 100 * (aim == null ? 1 : 1.25);
}

class WallBomb {
  WallBomb(this.target, this.from, this.at) : x = target.x, y = target.y;
  final Robot target;

  /// Nhịp bắn và nhịp rơi.
  final int from, at;
  double x, y;
  double get startX => _startX;
  double _startX = 0;
}

/// Đợt thêm sau khi đã thắng.
extension Overtime on Game {
  /// Còn được đánh tiếp không.
  bool get canExtend =>
      phase == Phase.won &&
      !legacyRules &&
      !scenario.boss &&
      Extra.open(level) &&
      extra < Extra.most;
  bool extend() => issue(Order.more);
  bool call() => issue(Order.call);
  bool steer(int column) => issue(Order.steer, column);

  /// Số đợt thêm đã qua.
  int get cleared => phase == Phase.won ? extra : max(0, extra - 1);
  double get extraHealth {
    if (extra == 0) return 1;
    if (scenario.addedWaves == 0) return Extra.health(level, extra);
    final growth = switch (chapterOf(level)) {
      < 12 => 2.0,
      <= 60 => 1.8,
      _ => 2.1,
    };
    return scenario.finalPower * pow(growth, extra);
  }

  /// Phần máy chiến đấu gánh trong toàn trận.
  int get mechShare {
    final own = (mech?.dealt ?? 0) / 1000;
    return own == 0 ? 0 : (own * 100 / (totalDamage + own)).round();
  }

  void _extend() {
    victory ??= (stars: stars, reasons: starReasons);
    mech ??= WallMech(
      progress.hangar.rig,
      progress.hangar.level,
      chapterOf(level),
    );
    extra++;
    phase = Phase.rest;
    rest = 4 * hz;
    movesLeft = 1 + progress.rank(Mutation.flank);
  }

  bool _summon() {
    final m = mech;
    if (m == null || !fighting || !m.ready) return false;
    m
      ..left = WallMech.stay
      ..calls += 1
      ..aim = null
      ..calledAt = tick;
    m
      ..x = _crowded(m) * 100
      .._goal = m.x;
    return true;
  }

  void _mechStep(WallMech m) {
    if (m.bombs.isNotEmpty) _dropBombs(m);
    if (m.left == 0) {
      if (m.wait > 0) m.wait--;
      return;
    }
    if (--m.left == 0) m.wait = WallMech.recharge;
    if (m.aim == null && tick % hz == 0) m._goal = _crowded(m) * 100;
    final goal = m.aim == null ? m._goal : m.aim! * 100;
    final pace = m.aim == null ? 4 : 14;
    m.x += (goal - m.x).clamp(-pace, pace);
    final power = m.power(scenario.robotHp);
    switch (m.rig) {
      case Rig.gun when tick % 3 == 0:
        for (final (i, r) in _under(m, 1.1).take(3).indexed) {
          _burn(m, r, power / 10 * (i == 0 ? 1 : .5));
        }
      case Rig.ray when tick % 3 == 0:
        var part = 1.35;
        for (final r in _under(m, 1)) {
          _burn(m, r, power / 10 * part);
          part *= .85;
        }
      case Rig.fire when tick % 3 == 0:
        for (final r in _under(m, 2.4)) {
          final far = (wallRow - 1 - r.y) / 7;
          if (far > 1 || (r.x - m.column).abs() > .9 + far * 1.5) continue;
          _burn(m, r, power / 10 * (1.7 - far * 1.1));
        }
      case Rig.mortar when tick % (hz ~/ 2) == 0:
        final aim = _densest(m);
        if (aim == null) return;
        m.firedAt = tick;
        m.bombs.add(
          WallBomb(aim, tick, tick + hz * 2 ~/ 3).._startX = m.column,
        );
      default:
    }
  }

  /// Quái trong tầm ngang [half] ô, con sát tường đứng trước.
  List<Robot> _under(WallMech m, double half) =>
      robots
          .where(
            (r) => r.hp > 0 && !r.submerged && (r.x - m.column).abs() <= half,
          )
          .toList()
        ..sort((a, b) => b.distance.compareTo(a.distance));

  void _burn(WallMech m, Robot r, double damage) {
    if (r.hp <= 0) return;
    m.firedAt = tick;
    final before = r.hp * 1000 - r.fraction;
    _apply(r, (damage * 1000).round(), null);
    m.dealt += before - max(0, r.hp * 1000 - r.fraction);
  }

  void _dropBombs(WallMech m) {
    const reach = 1.3;
    final power = m.power(scenario.robotHp);
    for (final b in m.bombs) {
      if (b.target.hp > 0) {
        b
          ..x = b.target.x
          ..y = b.target.y;
      }
      if (b.at != tick) continue;
      for (final r in [...robots]) {
        final dx = r.x - b.x, dy = r.y - b.y;
        if (r.submerged || dx * dx + dy * dy > reach * reach) continue;
        _burn(m, r, power * .34);
      }
    }
    m.bombs.removeWhere((b) => tick - b.at > 8);
  }

  Robot? _densest(WallMech m) {
    Robot? best;
    var score = 0.0;
    for (final r in robots) {
      if (r.hp <= 0 || r.submerged || (r.x - m.column).abs() > 2.2) continue;
      var v = r.y / wallRow;
      for (final q in robots) {
        if ((q.x - r.x).abs() < 1.2 && (q.y - r.y).abs() < 1.2) v++;
      }
      if (v > score) {
        score = v;
        best = r;
      }
    }
    return best;
  }

  /// Cột đáng đứng nhất: đông, trâu và sát tường.
  int _crowded(WallMech m) {
    double worth(int c) => robots
        .where((r) => r.hp > 0 && !r.submerged && (r.x - c).abs() <= 1.1)
        .fold(0.0, (sum, r) => sum + min(r.hp, 200) * (1 + r.row / 4));
    var best = (m.x / 100).round(), most = worth(best) * 1.1;
    for (var c = 1; c <= columns; c++) {
      final v = worth(c);
      if (v > most) {
        most = v;
        best = c;
      }
    }
    return best;
  }
}
