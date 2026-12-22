import 'dart:convert';
import 'dart:math';

import 'config.dart';
import 'chapters.dart';
import 'evolution.dart';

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

  int get cap => switch (this) {
    turret => 2,
    recovery => 4,
    _ => 5,
  };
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
  const Payout(
    this.parts,
    this.stars,
    this.firstWin,
    this.newStars, [
    this.discovery,
  ]);
  final Discovery? discovery;
  final int parts, stars, newStars;
  final bool firstWin;
}

class Progress {
  final evolution = Evolution();
  final samples = <Mutation, int>{};
  final tech = <Mutation, int>{};
  int rank(Mutation m) => tech[m] ?? 0;
  bool decoded(Mutation m) => (samples[m] ?? 0) >= 100;
  int parts = 0;
  final towers = <TowerType, int>{};
  final ammo = <TowerType, int>{};
  final modules = <String, int>{};
  final skills = <Skill, int>{};
  final passives = <Passive, int>{};
  final stars = <int, int>{};

  int chapter = 1;
  final generated = <int, Scenario>{};
  bool prepare(List<Chapter> chapters, Scenario economy) {
    var migrated = false;
    for (final n in generated.keys.toList()) {
      final old = generated[n]!;
      final boss = stageOf(n) == 5;
      if (old.boss == boss && old.hpPercent == campaignHp(n)) continue;
      final template = chapters[(chapterOf(n) - 2) % chapters.length];
      generated[n] = Scenario(
        old.waves,
        old.restSeconds,
        old.rewards,
        parts: old.parts,
        beamStep: old.beamStep,
        name: old.name,
        chapterName: old.chapterName,
        story: old.story,
        rules: old.rules,
        hpPercent: campaignHp(n),
        boss: boss,
        production: boss ? template.main.first : null,
      );
      migrated = true;
    }
    if (chapter == 1) return migrated;
    final template = chapters[(chapter - 2) % chapters.length];
    final before = generated.length;
    for (int n = first; n < first + 5; n++) {
      generated.putIfAbsent(n, () => template.generate(n, economy));
    }
    return migrated || before != generated.length;
  }

  // Bài 15 là mốc cuối trong bảy tháp. Bản lưu cũ cũng nhận đủ khe.
  int get towerLimit =>
      towerUnlock.values.every((n) => n == 0 || stars.containsKey(n)) ? 5 : 4;
  int get unlockedChapter => chapterOf(stars.length + 1);
  int get first => (chapter - 1) * 5 + 1;
  int get stage => min(5, stars.length + 2 - first);
  bool available(int level) =>
      level >= 1 && (level == 1 || stars.containsKey(level - 1));

  Payout finish({
    required int level,
    required int earnedStars,
    required int killsReward,
    required int waves,
    MatchStats? stats,
    DateTime? day,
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
    if (first && stageOf(level) == 5) chapter = chapterOf(level + 1);
    if (gained > 0) stars[level] = earnedStars;
    // Chia một lần trên tổng cả trận, kể cả khi thua.
    final reward =
        killsReward ~/ 2 +
        20 * waves +
        (earnedStars > 0 ? 50 : 0) +
        30 * gained;
    parts += reward;
    if (stats != null) {
      for (final e in stats.samples.entries) {
        samples[e.key] = (samples[e.key] ?? 0) + e.value;
      }
    }
    return Payout(
      reward,
      earnedStars,
      first,
      gained,
      stats == null
          ? null
          : evolution.observe(this, level, stats, first, day ?? DateTime.now()),
    );
  }

  String encode({bool includeLevels = true}) => jsonEncode({
    if (chapter != 1 || unlockedChapter > 1) 'chapter': chapter,
    if (includeLevels && generated.isNotEmpty)
      'generated': {
        for (final e in generated.entries)
          e.key.toString(): freezeScenario(e.value),
      },
    if (samples.isNotEmpty)
      'samples': {for (final e in samples.entries) e.key.name: e.value},
    if (tech.isNotEmpty)
      'tech': {for (final e in tech.entries) e.key.name: e.value},
    'evolution': evolution,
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
    if (p.passives.entries.any((e) => e.value > e.key.cap)) {
      throw const FormatException('Sai cấp bị động');
    }
    read('modules', p.modules, (s) => s, 3);
    if (data.containsKey('samples')) {
      read('samples', p.samples, Mutation.values.byName, 0x7fffffffffffffff);
    }
    if (data.containsKey('tech')) {
      read('tech', p.tech, Mutation.values.byName, 3);
    }
    if (!p.tech.keys.every(p.decoded)) {
      throw const FormatException('Chưa giải mã');
    }
    read('stars', p.stars, int.parse, 3);
    final won = (data['won'] as List).cast<int>();
    if (won.length != p.stars.length ||
        !won.toSet().containsAll(p.stars.keys) ||
        !p.stars.keys.every(p.available)) {
      throw const FormatException('Sai bài đã thắng');
    }
    p.chapter =
        data['chapter'] as int? ??
        (data.containsKey('generated') ? 1 : p.unlockedChapter);
    if (p.chapter < 1 || p.chapter > p.unlockedChapter) {
      throw const FormatException('Sai chương');
    }
    for (final e
        in (data['generated'] as Map<String, dynamic>? ?? {}).entries) {
      final n = int.parse(e.key);
      if (n <= 5 || chapterOf(n) > p.unlockedChapter) {
        throw const FormatException('Sai bài tạo sẵn');
      }
      p.generated[n] = thawScenario(e.value as Map<String, dynamic>);
    }
    if (data.containsKey("evolution")) {
      p.evolution.restore(data["evolution"] as Map<String, dynamic>, p);
    }
    return p;
  }

  Progress();
}

/// Chỉ nhận những món đã mở. Cấp 0 của module là chưa nghiên cứu.
enum Category { tower, ammo, module, active, passive, tech }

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
    Category.tech => p.rank(Mutation.values.byName(id)),
    Category.module => p.modules[id] ?? 0,
    Category.active => p.skills[Skill.values.byName(id)] ?? 1,
    Category.passive => p.passives[Passive.values.byName(id)] ?? 0,
  };

  bool unlocked(Progress p) => category == Category.tech
      ? p.decoded(Mutation.values.byName(id))
      : after == 0 || p.stars.containsKey(after);

  int? cost(Progress p) {
    final n = rank(p);
    if (!unlocked(p) || n >= cap) return null;
    return switch (category) {
      Category.module || Category.tech => research[n],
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
      case Category.tech:
        p.tech[Mutation.values.byName(id)] = value;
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
        this.towers.length > 5 ||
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
    return towers.length <= p.towerLimit &&
        towers.every(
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

/// Sức mạnh lần lượt tính theo máu, phần trăm tường tối đa hoặc nhịp dừng.
typedef ActiveStats = ({int power, int cooldownTicks});

extension CombatStats on Progress {
  int passive(Passive s) => passives[s] ?? 0;
  int level(TowerType type) => towers[type] ?? 1;
  int rounds(TowerType type) => ammo[type] ?? 1;
  int get slow => 40 + ((level(TowerType.ice) - 1) * 20 / 9).round();

  ActiveStats stats(Skill skill) {
    final n = (skills[skill] ?? 1) - 1;
    final (power, seconds) = switch (skill) {
      Skill.strike => (80 + 10 * n, 40),
      Skill.repair => (15 + 5 * n, 60),
      Skill.emp => (45 + 15 * n, 50),
    };
    return (
      power: power,
      cooldownTicks:
          (seconds * hz * (100 - passive(Passive.recovery) * 5) / 100).round(),
    );
  }
}
