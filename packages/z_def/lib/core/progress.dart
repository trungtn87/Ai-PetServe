import 'dart:convert';
import 'dart:math';

import 'config.dart';

enum Skill {
  strike('Không kích'),
  repair('Sửa tường'),
  emp('Xung EMP');

  const Skill(this.label);
  final String label;
}

enum Passive {
  wall('Tường dày'),
  generator('Máy phát'),
  battery('Kho điện'),
  turret('Ụ súng'),
  recovery('Hồi nhanh');

  const Passive(this.label);
  final String label;
}

const prices = [30, 42, 59, 82, 115, 161, 226, 316, 443];
const research = [150, 200, 350];

int starsFor(int wall, int maximum) => switch (wall * 100) {
  <= 0 => 0,
  final n when n >= maximum * 90 => 3,
  final n when n >= maximum * 50 => 2,
  _ => 1,
};

class Payout {
  const Payout(this.parts, this.stars, this.firstWin, this.newStars);
  final int parts, stars, newStars;
  final bool firstWin;
}

class Progress {
  int parts = 0;
  final towers = <TowerType, int>{};
  final ammo = <TowerType, int>{};
  final modules = <String, int>{};
  final skills = <Skill, int>{};
  final passives = <Passive, int>{};
  final stars = <int, int>{};

  bool available(int level) =>
      level >= 1 && level <= 5 && (level == 1 || stars.containsKey(level - 1));

  Payout finish({
    required int level,
    required int earnedStars,
    required int killsReward,
    required int waves,
  }) {
    if (!available(level) ||
        earnedStars < 0 ||
        earnedStars > 3 ||
        killsReward < 0 ||
        waves < 0) {
      throw ArgumentError('Kết quả không hợp lệ');
    }
    final previous = stars[level] ?? 0;
    final first = previous == 0 && earnedStars > 0;
    final gained = max(0, earnedStars - previous);
    if (gained > 0) stars[level] = earnedStars;
    final reward =
        (killsReward + 20 * waves + (earnedStars > 0 ? 50 : 0)) *
            (first ? 2 : 1) +
        30 * gained;
    parts += reward;
    return Payout(reward, earnedStars, first, gained);
  }

  String encode() => jsonEncode({
    'parts': parts,
    'towers': {for (final e in towers.entries) e.key.name: e.value},
    'ammo': {for (final e in ammo.entries) e.key.name: e.value},
    'skills': {for (final e in skills.entries) e.key.name: e.value},
    'passives': {for (final e in passives.entries) e.key.name: e.value},
    'modules': modules,
    'stars': {for (final e in stars.entries) e.key.toString(): e.value},
    'won': stars.keys.toList(),
  });

  factory Progress.decode(String? raw) {
    if (raw == null) return Progress();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final p = Progress()..parts = data['parts'] as int;
    if (p.parts < 0) throw const FormatException('Linh kiện âm');
    void read<K>(
      String key,
      Map<K, int> target,
      K Function(String) parse,
      int cap,
    ) {
      for (final e in (data[key] as Map<String, dynamic>).entries) {
        final value = e.value as int;
        if (value < 1 || value > cap) throw FormatException('Sai cấp $key');
        target[parse(e.key)] = value;
      }
    }

    read('towers', p.towers, TowerType.values.byName, 10);
    read('ammo', p.ammo, TowerType.values.byName, 5);
    read('skills', p.skills, Skill.values.byName, 5);
    read('passives', p.passives, Passive.values.byName, 10);
    if ((p.passives[Passive.turret] ?? 0) > 2) {
      throw const FormatException('Sai cấp ụ súng');
    }
    read('modules', p.modules, (s) => s, 3);
    read('stars', p.stars, int.parse, 3);
    final won = (data['won'] as List).cast<int>();
    if (won.length != p.stars.length ||
        !won.toSet().containsAll(p.stars.keys) ||
        !p.stars.keys.every(p.available)) {
      throw const FormatException('Sai bài đã thắng');
    }
    return p;
  }

  Progress();
}

/// Chỉ nhận những món đã mở. Cấp 0 của module là chưa nghiên cứu.
enum Category { tower, ammo, module, active, passive }

class Upgrade {
  const Upgrade(
    this.category,
    this.id,
    this.label, {
    required this.cap,
    this.after = 0,
    this.description = '',
    this.owner,
  });
  final Category category;
  final String id, label, description;
  final int cap, after;
  final TowerType? owner;

  int rank(Progress p) => switch (category) {
    Category.tower => p.towers[TowerType.values.byName(id)] ?? 1,
    Category.ammo => p.ammo[TowerType.values.byName(id)] ?? 1,
    Category.module => p.modules[id] ?? 0,
    Category.active => p.skills[Skill.values.byName(id)] ?? 1,
    Category.passive => p.passives[Passive.values.byName(id)] ?? 0,
  };

  bool unlocked(Progress p) => after == 0 || p.stars.containsKey(after);

  int? cost(Progress p) {
    final n = rank(p);
    if (!unlocked(p) || n >= cap) return null;
    return switch (category) {
      Category.module => research[n],
      Category.passive => prices[n],
      _ => prices[n - 1],
    };
  }

  bool buy(Progress p) {
    final price = cost(p);
    if (price == null || p.parts < price) return false;
    final value = rank(p) + 1;
    switch (category) {
      case Category.tower:
        p.towers[TowerType.values.byName(id)] = value;
      case Category.ammo:
        p.ammo[TowerType.values.byName(id)] = value;
      case Category.module:
        p.modules[id] = value;
      case Category.active:
        p.skills[Skill.values.byName(id)] = value;
      case Category.passive:
        p.passives[Passive.values.byName(id)] = value;
    }
    p.parts -= price;
    return true;
  }
}

class Loadout {
  Loadout({
    required Iterable<TowerType> towers,
    required Iterable<Skill> skills,
    Map<TowerType, String> modules = const {},
  }) : towers = Set.unmodifiable(towers),
       skills = Set.unmodifiable(skills),
       modules = Map.unmodifiable(modules) {
    if (this.towers.isEmpty ||
        this.towers.length > 4 ||
        this.skills.length > 2 ||
        !this.towers.containsAll(modules.keys)) {
      throw ArgumentError('Vượt giới hạn mang theo');
    }
  }
  final Set<TowerType> towers;
  final Set<Skill> skills;
  final Map<TowerType, String> modules;
  static final trial = Loadout(
    towers: [TowerType.gun, TowerType.cannon, TowerType.ice],
    skills: [Skill.strike],
  );

  bool allowed(Progress p, List<Upgrade> items) {
    final open = items.where((i) => i.unlocked(p));
    return towers.every(
          (t) =>
              open.any((i) => i.category == Category.tower && i.id == t.name),
        ) &&
        skills.every(
          (s) =>
              open.any((i) => i.category == Category.active && i.id == s.name),
        ) &&
        modules.entries.every(
          (e) => open.any(
            (i) =>
                i.category == Category.module &&
                i.owner == e.key &&
                i.id == e.value &&
                i.rank(p) > 0,
          ),
        );
  }

  Map<String, dynamic> toJson() => {
    'towers': towers.map((t) => t.name).toList(),
    'skills': skills.map((s) => s.name).toList(),
    'modules': {for (final e in modules.entries) e.key.name: e.value},
  };
  factory Loadout.fromJson(Map<String, dynamic> data) => Loadout(
    towers: (data['towers'] as List).cast<String>().map(
      TowerType.values.byName,
    ),
    skills: (data['skills'] as List).cast<String>().map(Skill.values.byName),
    modules: (data['modules'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(TowerType.values.byName(k), v as String),
    ),
  );
}

/// Chỉ số theo cấp đưa vào lõi. Sát thương Không kích và hồi chiêu mặc
/// định là của bài thử. Không tự ngoại suy các cấp chưa có trong bảng.
typedef ActiveStats = ({int power, int cooldownTicks});

class CombatRules {
  const CombatRules({
    this.active = const {
      Skill.strike: [(power: 80, cooldownTicks: 40 * hz)],
    },
    this.wallBonus = const [],
    this.extraEnergy = const [],
    this.extraPerSecond = const [],
    this.cooldownReduction = const [],
    this.iceSlow = const [40],
    this.moduleColors = const {},
  });
  final Map<Skill, List<ActiveStats>> active;
  final List<int> wallBonus,
      extraEnergy,
      extraPerSecond,
      cooldownReduction,
      iceSlow;
  final Map<String, int> moduleColors;

  int passive(Progress p, Passive type) {
    final rank = p.passives[type] ?? 0;
    if (rank == 0) return 0;
    final values = switch (type) {
      Passive.wall => wallBonus,
      Passive.battery => extraEnergy,
      Passive.generator => extraPerSecond,
      Passive.recovery => cooldownReduction,
      Passive.turret => const [1, 2],
    };
    return values.elementAtOrNull(rank - 1) ?? 0;
  }
}
