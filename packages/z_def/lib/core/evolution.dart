import 'dart:math';

import 'catalog.dart';
import 'config.dart';
import 'progress.dart';

enum Mutation {
  armor(
    'Da dày +3',
    'Dùng Đại bác hoặc gắn Đạn xuyên giáp cho Súng liên thanh.',
  ),
  shield(
    'Màng nhầy 60',
    'Phá màng bằng Đạn nảy, Laser phá màng hoặc Xung điện.',
  ),
  resist(
    'Kháng lạnh',
    'Quái giảm 50% hiệu lực làm chậm. Dùng Đại bác hoặc Giật choáng.',
  ),
  divide(
    'Tách đôi',
    'Khi bị hạ, quái tách làm đôi. Dùng Súng băng hoặc Đại bác gắn Đạn chùm.',
  ),
  scatter(
    'Tản bầy',
    'Dùng Súng liên thanh hoặc Tia laser gắn Tách tia để đánh nhiều cột.',
  ),
  flank('Đánh sườn', 'Quái dồn vào cánh yếu. Dời tháp sang đó để chặn bầy.');

  const Mutation(this.label, this.hint);
  final String label, hint;

  bool canCounter(Progress p) {
    bool open(int after) => after == 0 || p.stars.containsKey(after);
    bool tower(TowerType t) => p.owns(t);
    bool module(Module m) => tower(m.owner) && (p.modules[m.name] ?? 0) > 0;
    return switch (this) {
      armor =>
        module(Module.pierce) ||
            module(Module.penetrator) ||
            tower(TowerType.cannon) ||
            tower(TowerType.beam),
      shield =>
        module(Module.chain) ||
            module(Module.ion) ||
            open(skillUnlock[Skill.emp]!),
      resist =>
        tower(TowerType.cannon) ||
            tower(TowerType.mortar) ||
            module(Module.surge),
      divide =>
        tower(TowerType.coil) ||
            module(Module.smoke) ||
            module(Module.cluster) ||
            tower(TowerType.ice),
      scatter => tower(TowerType.gun) || module(Module.split),
      flank => true,
    };
  }
}

int _sum(Iterable<int> values) => values.fold(0, (a, b) => a + b);

/// Lưu số gốc để tính tỷ lệ theo tổng sát thương, không lấy trung bình các %.
class MatchStats {
  final bool missionGood;
  MatchStats({
    this.missionGood = false,
    this.slowTicks = 0,
    this.overloads = 0,
    this.rewardScale = 1,
  });
  // Chỉ dùng khi chốt trận, không ghi vào lịch sử.
  final double rewardScale;
  final int slowTicks, overloads;
  // Chỉ cộng một lần khi chốt trận, tách khỏi lịch sử hành vi.
  final samples = <Mutation, int>{};
  final fused = <String, int>{};
  final damage = <TowerType, int>{}; // phần nghìn máu
  final built = <TowerType, int>{};
  final placements = <int, int>{};
  final casts = <Skill, int>{};
  final killTicks = <RobotType, int>{}, kills = <RobotType, int>{};

  double share(TowerType t) => (damage[t] ?? 0) / max(1, _sum(damage.values));
  Skill? get favorite => casts.keys.isEmpty
      ? null
      : casts.keys.reduce((a, b) => casts[a]! >= casts[b]! ? a : b);
  RobotType? get fastest => kills.keys.isEmpty
      ? null
      : kills.keys.reduce(
          (a, b) =>
              killTicks[a]! / kills[a]! <= killTicks[b]! / kills[b]! ? a : b,
        );

  Map<String, dynamic> toJson() => {
    if (fused.isNotEmpty) 'fused': fused,
    'slow': slowTicks,
    'overloads': overloads,
    'damage': {for (final e in damage.entries) e.key.name: e.value},
    'built': {for (final e in built.entries) e.key.name: e.value},
    'placements': {
      for (final e in placements.entries) e.key.toString(): e.value,
    },
    'casts': {for (final e in casts.entries) e.key.name: e.value},
    'killTicks': {for (final e in killTicks.entries) e.key.name: e.value},
    'kills': {for (final e in kills.entries) e.key.name: e.value},
  };

  factory MatchStats.read(Map<String, dynamic> json) {
    int count(dynamic n) {
      if (n is! int || n < 0) throw const FormatException('Sai thống kê');
      return n;
    }

    final s = MatchStats(
      slowTicks: count(json['slow']),
      overloads: count(json['overloads']),
    );
    void read<K>(String key, Map<K, int> target, K Function(String) parse) {
      for (final e in (json[key] as Map<String, dynamic>).entries) {
        target[parse(e.key)] = count(e.value);
      }
    }

    if (json.containsKey('fused')) {
      read('fused', s.fused, (k) => Fusion.values.byName(k).name);
    }
    read('damage', s.damage, TowerType.values.byName);
    read('built', s.built, TowerType.values.byName);
    read('placements', s.placements, int.parse);
    read('casts', s.casts, Skill.values.byName);
    read('killTicks', s.killTicks, RobotType.values.byName);
    read('kills', s.kills, RobotType.values.byName);
    if (s.placements.keys.any((c) => c < 1 || c > columns) ||
        s.kills.entries.any(
          (e) => e.value == 0 || !s.killTicks.containsKey(e.key),
        )) {
      throw const FormatException('Sai cột hoặc quái');
    }
    return s;
  }
}

class Discovery {
  const Discovery(this.level, this.date, this.mutation, this.reason);
  final int level;
  final DateTime date;
  final Mutation mutation;
  final String reason;

  // Lịch sử cũ lưu cả câu. Chỉ đổi cách đọc, giữ nguyên chuỗi khi ghi lại.
  String get displayReason {
    if (reason.startsWith('Robot ')) return 'Quái ${reason.substring(6)}';
    // Câu ghi trước 2.7.0 còn mang tên của chủ đề khu vườn.
    if (reason.startsWith('Bọ ')) return 'Quái ${reason.substring(3)}';
    for (final entry in const {
      'Gai bắn': TowerType.gun,
      'Đá lăn': TowerType.cannon,
      'Sương giá': TowerType.ice,
      'Gió lốc': TowerType.antiAir,
      'Tia nắng': TowerType.beam,
      'Mây sấm': TowerType.coil,
      'Núi lửa': TowerType.mortar,
      'Nấm độc': TowerType.spore,
      'Dây leo': TowerType.vine,
      'Đầm lầy': TowerType.swamp,
      'Súng máy': TowerType.gun,
      'Pháo': TowerType.cannon,
      'Băng': TowerType.ice,
      'Phòng không': TowerType.antiAir,
      'Tia': TowerType.beam,
      'Cuộn sét': TowerType.coil,
      'Súng cối': TowerType.mortar,
    }.entries) {
      if (reason.endsWith('từ ${entry.key}.')) {
        return reason.replaceFirst(
          'từ ${entry.key}.',
          'từ ${entry.value.label}.',
        );
      }
    }
    return reason;
  }

  Map<String, dynamic> toJson() => {
    'level': level,
    'date': date.toIso8601String(),
    'mutation': mutation.name,
    'reason': reason,
  };
}

class Evolution {
  final recent = <MatchStats>[];
  final history = <Discovery>[];

  MatchStats get totals {
    final result = MatchStats(
      slowTicks: _sum(recent.map((s) => s.slowTicks)),
      overloads: _sum(recent.map((s) => s.overloads)),
    );
    void add<K>(Map<K, int> to, Map<K, int> from) {
      for (final e in from.entries) {
        to[e.key] = (to[e.key] ?? 0) + e.value;
      }
    }

    for (final s in recent) {
      add(result.placements, s.placements);
      add(result.damage, s.damage);
      add(result.built, s.built);
      add(result.casts, s.casts);
      add(result.killTicks, s.killTicks);
      add(result.kills, s.kills);
    }
    return result;
  }

  // Chương tuyến tính. Chỉ lấy hai lần phát hiện cuối TRƯỚC khi mở bài.
  // Từ Chương 22 giữ tối đa 3 biến đổi, từ Chương 42 tối đa 4.
  static int cap(int level) => chapterOf(level) >= 42
      ? 4
      : chapterOf(level) >= 22
      ? 3
      : 2;
  List<Mutation> at(int level) {
    final result = <Mutation>[];
    for (final e in history.reversed) {
      if (e.level >= level || result.contains(e.mutation)) continue;
      result.add(e.mutation);
      if (result.length == cap(level)) break;
    }
    return result;
  }

  bool _atLimit(int level, Mutation m) =>
      history.reversed
          .takeWhile((h) => chapterOf(h.level) == chapterOf(level))
          .where((h) => h.mutation == m)
          .length >=
      2;

  Discovery? observe(
    Progress p,
    int level,
    MatchStats stats,
    bool firstWin,
    DateTime day,
  ) {
    recent.add(stats);
    if (recent.length > 3) recent.removeAt(0);
    if (!firstWin) return null;
    final active = at(level);
    for (final e in _candidates().entries) {
      if (active.contains(e.key) ||
          !e.key.canCounter(p) ||
          _atLimit(level, e.key)) {
        continue;
      }
      final discovery = Discovery(
        level,
        DateTime(day.year, day.month, day.day),
        e.key,
        e.value,
      );
      history.add(discovery);
      return discovery;
    }
    return null;
  }

  Map<Mutation, String> _candidates() {
    final options = <Mutation, String>{};
    final window = '${recent.length} trận gần nhất';
    final stats = totals;
    final left = _sum(
      stats.placements.entries.where((e) => e.key < 4).map((e) => e.value),
    );
    final total = _sum(stats.placements.values);
    final side = max(left, total - left);
    if (total >= 2 && side * 4 >= total * 3) {
      options[Mutation.flank] =
          '$side/$total tháp trong $window đặt ở cánh ${left == side ? "trái" : "phải"}.';
    }
    final slow = stats.slowTicks;
    if (slow >= 30 * hz * recent.length) {
      options[Mutation.resist] =
          'Quái bị làm chậm tổng cộng ${slow ~/ hz} giây trong $window.';
    }
    final leader = TowerType.values.reduce(
      (a, b) => (stats.damage[a] ?? 0) >= (stats.damage[b] ?? 0) ? a : b,
    );
    if ((stats.damage[leader] ?? 0) == 0) return options;
    final reason =
        '${(100 * stats.share(leader)).round()}% sát thương tháp trong $window đến từ ${leader.label}.';
    if (leader == TowerType.gun) options[Mutation.armor] = reason;
    if (leader == TowerType.gun || leader == TowerType.beam) {
      options[Mutation.shield] = reason;
    }
    if (leader == TowerType.beam || leader == TowerType.antiAir) {
      options[Mutation.divide] = reason;
    }
    if (leader == TowerType.cannon ||
        leader == TowerType.mortar ||
        leader == TowerType.coil) {
      options[Mutation.scatter] = reason;
    }
    return options;
  }

  Map<String, dynamic> toJson() => {'recent': recent, 'history': history};

  void restore(Map<String, dynamic> json, Progress p) {
    for (final row in json['recent'] as List) {
      recent.add(MatchStats.read(row as Map<String, dynamic>));
    }
    if (recent.length > 3) throw const FormatException('Quá 3 trận');
    for (final row in (json['history'] as List).cast<Map<String, dynamic>>()) {
      final level = row['level'] as int;
      final m = Mutation.values.byName(row['mutation'] as String);
      if (level < 1 ||
          _atLimit(level, m) ||
          !p.stars.containsKey(level) ||
          history.isNotEmpty && history.last.level >= level ||
          at(level).contains(m) ||
          !m.canCounter(p)) {
        throw const FormatException('Sai nhật ký tiến hóa của quái');
      }
      history.add(
        Discovery(
          level,
          DateTime.parse(row['date'] as String),
          m,
          row['reason'] as String,
        ),
      );
    }
  }
}

/// Phân theo thứ tự trong tệp bài, trước khi xáo nhịp. Trinh sát và trận
/// dùng cùng danh sách. Tách con không làm đổi các lượt xuất hiện sau.
class MutationPlan {
  MutationPlan(Scenario scenario, List<Mutation> active) {
    if (active.length > 4 || active.toSet().length != active.length) {
      throw ArgumentError('Chỉ dùng tối đa bốn đột biến khác nhau');
    }
    for (final wave in scenario.waves) {
      final row = List<Mutation?>.filled(wave.length, null);
      waves.add(row);
      if (active.isEmpty) continue;
      final count = min((wave.length / 3).ceil(), wave.length * 35 ~/ 100);
      // Chia đều vị trí, ưu tiên phân Miễn chậm cho mục tiêu mặt đất.
      for (final m in active) {
        final quota =
            count ~/ active.length +
            (active.indexOf(m) < count % active.length ? 1 : 0);
        final candidates = [
          for (final (i, r) in wave.indexed)
            if (row[i] == null &&
                !(m == Mutation.resist && r.type.flies) &&
                !(m == Mutation.flank && r.type == RobotType.runner))
              i,
        ];
        final slots = min(quota, candidates.length);
        for (var k = 0; k < slots; k++) {
          final i = candidates[((k + .5) * candidates.length / slots).floor()];
          row[i] = m;
          (affected[m] ??= {}).add(wave[i].type);
        }
      }
    }
  }
  final waves = <List<Mutation?>>[];
  final affected = <Mutation, Set<RobotType>>{};
}
