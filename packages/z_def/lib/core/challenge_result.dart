part of 'game.dart';

extension ChallengeResult on Game {
  Challenge? get challenge => legacyRules ? null : scenario.challenge;

  int get wallPercent => max(0, _health * 100 ~/ (maxWall * hz));

  // Cùng đơn vị 1/1000 máu như bảng đóng góp. Tháp ghép chỉ tính một lần.
  int get fearedPercent {
    final element = challenge?.element;
    int total = _skillDamage, matching = 0;
    for (final t in history) {
      final damage = t.damage * 1000 + t.damageFraction;
      total += damage;
      if (t.type.element == element || t.fusion?.other.element == element) {
        matching += damage;
      }
    }
    return total == 0 ? 0 : matching * 100 ~/ total;
  }

  int get queenTicks =>
      mother == null ? 0 : (_queenKilled ?? tick) - mother!.core.born;

  void _checkOrder(Order order) {
    if (_failure != null) return;
    final action = switch (challenge?.id) {
      ChallengeId.noSkills ||
      ChallengeId.noRoots when order == Order.repair => 'dùng Vá tường',
      ChallengeId.noSkills when order == Order.strike => 'dùng Không kích',
      ChallengeId.noSkills when order == Order.emp => 'dùng Xung điện',
      ChallengeId.noBurst when order == Order.overload => 'dùng Bùng sức',
      ChallengeId.steady when wave > 0 && order == Order.sell => 'bán tháp',
      ChallengeId.steady when wave > 0 && order == Order.move => 'dời tháp',
      _ => null,
    };
    if (action != null) _failure = 'Đã $action lúc ${_clock(tick)}';
  }

  static String _clock(int ticks) =>
      '${ticks ~/ hz ~/ 60}:${(ticks ~/ hz % 60).toString().padLeft(2, '0')}';

  bool get challengeMet => switch (challenge?.id) {
    null => false,
    ChallengeId.feared => fearedPercent >= Challenge.target,
    ChallengeId.queen60 =>
      _queenKilled != null && queenTicks <= Challenge.seconds * hz,
    _ => _failure == null,
  };

  bool get challengeOnTrack => switch (challenge?.id) {
    ChallengeId.queen60 => queenTicks <= Challenge.seconds * hz,
    ChallengeId.feared =>
      _failure == null &&
          (totalDamage == 0 && _skillDamage == 0 || challengeMet),
    _ => challengeMet,
  };

  String get challengeProgress {
    final c = challenge!;
    final progress = switch (c.id) {
      ChallengeId.feared => ' · $fearedPercent%',
      ChallengeId.queen60 => ' · ${queenTicks ~/ hz} s',
      _ => '',
    };
    return '${c.describe(mad)}$progress';
  }

  List<String> get starReasons {
    if (victory case final v?) return v.reasons;
    final c = challenge;
    String health(int goal) => 'Tường còn $wallPercent%, cần $goal%';
    final reason = switch (c?.id) {
      null => health(90),
      ChallengeId.feared =>
        _failure ??
            '${c!.element!.label} gây $fearedPercent% sát thương, cần ${Challenge.target}%',
      ChallengeId.queen60 =>
        _queenKilled == null
            ? 'Chưa hạ ${bossKind.title(mad)}'
            : 'Hạ ${bossKind.title(mad)} sau ${(queenTicks / hz).ceil()} giây, tối đa ${Challenge.seconds} giây',
      _ => _failure ?? c!.label,
    };
    if (mission case final m? when m.failed) {
      return [
        m.failure,
        'Cần thắng trận để tính máu tường',
        'Cần đạt 2 sao trước',
      ];
    }
    final outcome = phase == Phase.won ? 'Thắng trận' : 'Tường thép đã vỡ';
    if (scenario.eased.isNotEmpty) {
      return [
        outcome,
        health(c == null ? 50 : 60),
        'Bài đã bỏ luật khó, chơi lại đủ luật để lấy sao này',
      ];
    }
    return [
      outcome,
      health(c == null ? 50 : 60),
      c != null && stars < 2 ? 'Chưa đạt 2 sao · $reason' : reason,
    ];
  }
}
