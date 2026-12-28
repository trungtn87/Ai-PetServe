import 'dart:convert';
import 'dart:math';

import 'catalog.dart' show Module;
import 'config.dart';
import 'command.dart';
import 'game.dart' show Area, AreaRun, CampaignMission;
import 'chapters.dart';
import 'evolution.dart';

import 'elements.dart';
import 'pilot.dart';
import 'rng.dart';
export 'elements.dart';
export 'pilot.dart' show DailyRuns, Hangar;
part 'growth.dart';
part 'advancement.dart';
part 'relief.dart';
part 'gifts.dart';
part 'chests.dart';
part 'hangar.dart';
part 'area_book.dart';
part 'extra.dart';
part 'sockets.dart';

enum Skill {
  strike('Không kích'),
  repair('Vá tường'),
  emp('Xung điện');

  const Skill(this.label);
  final String label;
}

enum Passive {
  wall('Tường thép dày'),
  generator('Máy phát'),
  battery('Bình ắc quy'),
  turret('Bệ tháp'),
  recovery('Tự sửa');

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

// Không có thử thách ở Chương 1–3, bài cố định và bản phát lại cũ.
int starsFor(int wall, int maximum, {bool? challengePassed}) {
  if (wall <= 0) return 0;
  if (challengePassed == null) {
    if (wall * 100 >= maximum * 90) return 3;
    return wall * 100 >= maximum * 50 ? 2 : 1;
  }
  if (wall * 100 < maximum * 60) return 1;
  return challengePassed ? 3 : 2;
}

class Payout {
  const Payout(
    this.parts,
    this.stars,
    this.firstWin,
    this.newStars, [
    this.discovery,
    this.missionBonus = 0,
  ]);
  final int missionBonus;
  final Discovery? discovery;
  final int parts, stars, newStars;
  final bool firstWin;
}

class Progress {
  /// Kiểu bản lưu. 9 thêm lõi trùm lắp trong tháp.
  static const schema = 10;
  final gems = <Gem>[];
  final mounted = <TowerType, List<Gem>>{};
  final recipes = <Fusion>{};
  final mastery = <TowerType, Mastery>{};
  final victories = <Map<String, int>>[];
  final resistance = <String, int>{};
  final evolution = Evolution();
  final samples = <Mutation, int>{};
  final tech = <Mutation, int>{};
  int rank(Mutation m) => tech[m] ?? 0;
  int needed(Mutation m) => m == Mutation.flank ? 60 : 100;
  bool decoded(Mutation m) => (samples[m] ?? 0) >= needed(m);
  final legacy = <TowerType>{};
  final apex = <TowerType, Apex>{};
  final refined = <TowerType, int>{};
  int wallRank = 0;
  bool reduced = false, showDamage = true, buzz = true;

  /// Số lần đã hạ từng trùm.
  final bosses = <BossKind, int>{};
  void felled(BossKind kind) => bosses[kind] = beaten(kind) + 1;

  /// Bản lưu cũ chưa đếm nên mỗi bài trùm đã thắng tính một lần hạ trùm đó.
  int beaten(BossKind kind) => max(bosses[kind] ?? 0, bossStages(kind));

  /// Trùm của bài [level], null khi bài không có trùm.
  BossKind? bossOf(int level) =>
      stageOf(level) == 5 ? generated[level]?.bossKind ?? BossKind.queen : null;

  /// Số bài chiến dịch đã thắng gặp trùm [kind].
  int bossStages(BossKind kind) =>
      stars.keys.where((n) => bossOf(n) == kind).length;

  /// Lõi trùm đã dùng.
  final spentCores = <BossKind, int>{};
  // Bản đồ đã giới thiệu trước trận, mỗi bản đồ một lần.
  final herds = <String>{};
  final seenMaps = <MapLayout>{};

  /// Lượt thua của bài đang kẹt, theo số bài.
  final relief = <int, Relief>{};

  final command = CommandProgress();

  /// Chế độ Lái máy.
  final _pilotPayouts = Expando<PilotPay>();
  final hangar = Hangar();

  /// Chế độ Sinh tồn.
  final siege = Siege();
  final areas = AreaBook();

  /// Lõi trùm đang lắp ở từng tháp.
  final fitted = <TowerType, TowerCore>{};

  /// Số đợt thêm nhiều nhất đã qua ở từng bài.
  final extras = <int, int>{};

  /// Kho linh kiện, việc hôm nay, máy đánh giúp và huy hiệu.
  final gifts = Gifts();
  int parts = 0;
  final towers = <TowerType, int>{};
  final ammo = <TowerType, int>{};
  final modules = <String, int>{};
  final lastModules = <TowerType, Module>{};
  final skills = <Skill, int>{};
  final passives = <Passive, int>{};
  final stars = <int, int>{};
  final missionRewards = <int>{};
  final chests = <int, int>{};

  Iterable<Module> researched(TowerType type) =>
      Module.values.where((m) => m.owner == type && (modules[m.name] ?? 0) > 0);

  Module? preferredModule(TowerType type) {
    final last = lastModules[type];
    if (last != null && (modules[last.name] ?? 0) > 0) return last;
    Module? best;
    for (final m in researched(type)) {
      if (best == null || modules[m.name]! > modules[best.name]!) best = m;
    }
    return best;
  }

  Map<TowerType, String> defaultsFor(Iterable<TowerType> types) => {
    for (final type in types)
      if (preferredModule(type) case final m?) type: m.name,
  };
  int chapter = 1;
  final generated = <int, Scenario>{};
  String? get mainTower {
    if (victories.length < 5) return null;
    final damage = totals;
    String? leader;
    for (final e in damage.entries) {
      if (e.value > (damage[leader] ?? 0)) leader = e.key;
    }
    return leader;
  }

  bool prepare(
    List<Chapter> chapters,
    Scenario economy, {
    bool legacyFusion = false,
  }) {
    var migrated = false;
    final leader = mainTower;
    final open = opened;
    for (final n in generated.keys.toList()) {
      final old = generated[n]!;
      final boss = stageOf(n) == 5;
      if (old.boss == boss &&
          old.hpPercent == campaignHp(n) &&
          (chapterOf(n) < 4 || old.challenge != null)) {
        continue;
      }
      final template = chapters[(chapterOf(n) - 2) % chapters.length];
      generated[n] = Scenario(
        old.waves,
        old.restSeconds,
        old.rewards,
        herdShare: old.herdShare,
        parts: old.parts,
        beamStep: old.beamStep,
        name: old.name,
        chapterName: old.chapterName,
        story: old.story,
        rules: old.rules,
        limit: old.limit,
        weather: old.weather,
        layout: old.layout,
        lanes: old.lanes,
        gardenRules: old.gardenRules,
        challenge:
            old.challenge ??
            Challenge.draw(
              n,
              template.main.first,
              open,
              old.limit,
              leader,
              recipes,
              old.bossKind,
              legacyFusion,
            ),
        variants: old.variants,
        surge: old.surge,
        step: old.step,
        hpPercent: campaignHp(n),
        boss: boss,
        bossKind: old.bossKind,
        bossHp: old.bossHp,
        leader: old.leader,
        production: boss && old.bossKind == BossKind.queen
            ? old.production ?? template.main.first
            : null,
      );
      migrated = true;
    }
    if (chapter == 1) return migrated;
    final template = chapters[(chapter - 2) % chapters.length];
    final before = generated.length;
    for (int n = first; n < first + 5; n++) {
      generated.putIfAbsent(
        n,
        () => template.generate(
          n,
          economy,
          opened: open,
          mainTower: leader,
          legacyFusion: legacyFusion,
          recipes: recipes,
        ),
      );
    }
    return migrated || before != generated.length;
  }

  // Bài 15 là mốc cuối trong bảy tháp. Bản lưu cũ cũng nhận đủ khe.
  int get towerLimit => TowerType.values.take(7).every(owns) ? 5 : 4;
  int get unlockedChapter => chapterOf(stars.length + 1);
  int get first => (chapter - 1) * 5 + 1;
  int get stage => min(5, stars.length + 2 - first);
  bool available(int level) =>
      level >= 1 && (level == 1 || stars.containsKey(level - 1));

  /// Linh kiện của một trận: [base] nhân theo chương, biến thể, thời tiết và
  /// bản đồ của bài. [played] là bài đúng như lúc đánh.
  int payFor(int level, int base, Scenario? played) {
    // Mỗi biến thể chương xa cộng thêm 15% linh kiện của bài.
    final variants = played?.variants.length ?? 0;
    final beforeWeather =
        base *
        (100 + max(0, chapterOf(level) - 11) * 2) ~/
        100 *
        (100 + 15 * variants) ~/
        100;
    final afterWeather =
        (generated[level]?.weather ?? Weather.clear) == Weather.clear
        ? beforeWeather
        : beforeWeather * 110 ~/ 100;
    // Bản đồ khác Tường thẳng cộng thêm 10%, nhân sau thời tiết.
    return (played?.map ?? MapLayout.straight) == MapLayout.straight
        ? afterWeather
        : afterWeather * 110 ~/ 100;
  }

  static const missionPercent = 10;
  // Máy đánh giúp và tự chơi cùng nhận một lần cho mỗi bài.
  int _missionBonus(int level, int reward, bool good) =>
      good && missionRewards.add(level) ? reward * missionPercent ~/ 100 : 0;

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
    final played = battle(level);
    final now = day ?? DateTime.now();
    if (stars.isEmpty) gifts.depot.since ??= now.millisecondsSinceEpoch;
    final previous = stars[level] ?? 0;
    final first = previous == 0 && earnedStars > 0;
    final layout = generated[level]?.layout ?? MapLayout.straight;
    if (layout != MapLayout.straight) seenMaps.add(layout);
    final gained = max(0, earnedStars - previous);
    if (first && stageOf(level) == 5) chapter = chapterOf(level + 1);
    _countLoss(level, earnedStars);
    if (gained > 0) stars[level] = earnedStars;
    // Chia một lần trên tổng cả trận, kể cả khi thua.
    final base =
        ((killsReward ~/ 2 + 20 * waves) * (stats?.rewardScale ?? 1)).round() +
        (earnedStars > 0 ? 50 : 0) +
        30 * gained;
    final reward = payFor(level, base, played);
    final bonus = _missionBonus(
      level,
      reward,
      earnedStars > 0 && stats?.missionGood == true,
    );
    parts += reward + bonus;
    if (stats != null) {
      for (final e in stats.samples.entries) {
        samples[e.key] = (samples[e.key] ?? 0) + e.value;
      }
    }
    final lateGame = chapterOf(level) >= 12;
    if (earnedStars > 0) {
      if (lateGame && stageOf(level) == 5) {
        final classic = generated[level]?.gardenRules == false;
        if (first) gems.add(Gem.drop(level, 0, classic: classic));
        if (previous < 3 && earnedStars == 3) {
          gems.add(Gem.drop(level, 1, classic: classic));
        }
      }
      if (stats != null) wonBattle(stats, earn: lateGame);
    }
    command.battle(earnedStars > 0);
    return Payout(
      reward + bonus,
      earnedStars,
      first,
      gained,
      stats == null ? null : evolution.observe(this, level, stats, first, now),
      bonus,
    );
  }

  int get _cleared => stars.length + hangar.floor - 1 + areas.cleared;

  String encode({bool includeLevels = true, bool legacyReplay = false}) =>
      jsonEncode({
        if (!legacyReplay) 'schema': schema,
        if (!legacyReplay &&
            (!command.implicit || command.xp != 100 * _cleared))
          'command': command.toJson(),
        ...advancedSave,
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
        'legacy': legacy.map((t) => t.name).toList(),
        if (!showDamage) 'showDamage': false,
        if (reduced) 'reduced': true,
        if (!buzz) 'buzz': false,
        if (bosses.isNotEmpty)
          'bosses': {for (final e in bosses.entries) e.key.name: e.value},
        if (spentCores.isNotEmpty)
          'cores': {for (final e in spentCores.entries) e.key.name: e.value},
        if (relief.isNotEmpty)
          'relief': {
            for (final e in relief.entries) e.key.toString(): e.value.toJson(),
          },
        if (!hangar.fresh) 'mech': hangar.toJson(),
        if (includeLevels && !areas.fresh) 'areas': areas.toJson(),
        if (!siege.fresh) 'siege': siege.toJson(playing: includeLevels),
        if (!gifts.fresh) 'gifts': gifts.toJson(),
        if (fitted.isNotEmpty)
          'fitted': {
            for (final e in fitted.entries)
              e.key.name: [e.value.kind.name, e.value.level],
          },
        if (extras.isNotEmpty)
          'extras': {for (final e in extras.entries) e.key.toString(): e.value},
        if (herds.isNotEmpty) 'herds': herds.toList(),
        if (seenMaps.isNotEmpty) 'maps': [for (final m in seenMaps) m.name],
        if (apex.isNotEmpty)
          'apex': {for (final e in apex.entries) e.key.name: e.value.name},
        if (refined.isNotEmpty)
          'refined': {for (final e in refined.entries) e.key.name: e.value},
        if (wallRank > 0) 'wallRank': wallRank,
        'evolution': evolution,
        'parts': parts,
        'towers': {for (final e in towers.entries) e.key.name: e.value},
        'ammo': {for (final e in ammo.entries) e.key.name: e.value},
        'skills': {for (final e in skills.entries) e.key.name: e.value},
        'passives': {for (final e in passives.entries) e.key.name: e.value},
        'modules': modules,
        if (lastModules.isNotEmpty)
          'lastModules': {
            for (final e in lastModules.entries) e.key.name: e.value.name,
          },
        if (missionRewards.isNotEmpty && !legacyReplay)
          'missionRewards': missionRewards.toList(),
        if (chests.isNotEmpty)
          'chests': {for (final e in chests.entries) e.key.toString(): e.value},
        'stars': {for (final e in stars.entries) e.key.toString(): e.value},
        'won': stars.keys.toList(),
      });

  factory Progress.decode(String? raw, {bool battleCopy = false}) {
    if (raw == null) return Progress();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (data.containsKey('schema') &&
        !const [2, 3, 4, 5, 6, 7, 8, 9, schema].contains(data['schema'])) {
      throw const FormatException('Sai phiên bản');
    }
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
    if (data['lastModules'] case final Map saved) {
      for (final m in Module.values) {
        if (saved[m.owner.name] == m.name && p.modules.containsKey(m.name)) {
          p.lastModules[m.owner] = m;
        }
      }
    }
    if (data.containsKey('samples')) {
      read('samples', p.samples, Mutation.values.byName, 0x7fffffffffffffff);
    }
    if (data.containsKey('tech')) {
      read('tech', p.tech, Mutation.values.byName, 3);
    }
    if (!p.tech.keys.every(p.decoded)) {
      throw const FormatException('Chưa nghiên cứu');
    }
    read('stars', p.stars, int.parse, 3);
    final won = (data['won'] as List).cast<int>();
    if (won.length != p.stars.length ||
        !won.toSet().containsAll(p.stars.keys) ||
        !p.stars.keys.every(p.available)) {
      throw const FormatException('Sai bài đã thắng');
    }
    if (data['missionRewards'] case final List saved) {
      p.missionRewards.addAll(
        saved.whereType<int>().where(p.stars.containsKey),
      );
    }
    p._readChests(data['chests']);
    // 4038 và cũ hơn mở tháp chỉ theo bài thắng. Chốt một lần,
    // kể cả khi lưu lại với danh sách trống.
    final old = towerUnlock.entries
        .take(7)
        .where((e) => p.stars.containsKey(e.value))
        .map((e) => e.key);
    if (data.containsKey('legacy')) {
      p.legacy.addAll(
        (data['legacy'] as List).cast<String>().map(TowerType.values.byName),
      );
      if (!old.toSet().containsAll(p.legacy)) {
        throw const FormatException('Sai tháp cũ');
      }
    } else {
      p.legacy.addAll(old);
    }
    p.showDamage = data['showDamage'] as bool? ?? true;
    p.reduced = data['reduced'] as bool? ?? false;
    p.buzz = data['buzz'] as bool? ?? true;
    if (data['bosses'] case final Map<String, dynamic> saved) {
      for (final e in saved.entries) {
        final kind = BossKind.values.asNameMap()[e.key];
        if (kind != null) p.bosses[kind] = max(0, e.value as int);
      }
    }
    if (data.containsKey('cores')) {
      read('cores', p.spentCores, BossKind.values.byName, 0x7fffffffffffffff);
    }
    p.herds.addAll(((data['herds'] as List?) ?? const []).cast<String>());
    p.seenMaps.addAll(
      ((data['maps'] as List?) ?? const []).cast<String>().map(
        MapLayout.values.byName,
      ),
    );
    for (final e in (data['apex'] as Map<String, dynamic>? ?? {}).entries) {
      final t = TowerType.values.byName(e.key),
          a = Apex.values.byName(e.value as String);
      if (t != a.owner || p.apexNeeds(t).isNotEmpty) {
        throw const FormatException('Sai hướng');
      }
      p.apex[t] = a;
    }
    if (data.containsKey('refined')) {
      read('refined', p.refined, TowerType.values.byName, 0x7fffffffffffffff);
    }
    p.wallRank = data['wallRank'] as int? ?? 0;
    if (p.wallRank < 0 ||
        p.wallRank > 0 && !p.canRefine(null) ||
        !p.refined.keys.every(p.canRefine)) {
      throw const FormatException('Sai tinh luyện');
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
    for (final e in (data['relief'] as Map<String, dynamic>? ?? {}).entries) {
      final n = int.parse(e.key);
      if (!p.generated.containsKey(n) ||
          p.stars.containsKey(n) && p.generated[n]?.missionFor(n) == null) {
        continue;
      }
      p.relief[n] = Relief.read(e.value as Map<String, dynamic>);
    }
    if (data['mech'] case final Map<String, dynamic> mech) {
      p.hangar.read(mech);
    }
    if (data['siege'] case final Map<String, dynamic> siege) {
      p.siege.read(siege);
    }
    if (data['gifts'] case final Map<String, dynamic> gifts) {
      p.gifts.read(gifts);
    }
    p.readExtras(data['extras']);
    p.readAdvanced(data);
    if (!battleCopy) p.areas.read(data['areas']);
    p.command.read(data['command'], p._cleared);
    p.readFitted(data['fitted'], battleCopy: battleCopy);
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
    this.body = 0,
  });
  final Category category;
  final String id, label, description;
  final int cap, after, body;
  final TowerType? owner;

  int rank(Progress p) => switch (category) {
    Category.tower => p.towers[TowerType.values.byName(id)] ?? 1,
    Category.ammo => p.ammo[TowerType.values.byName(id)] ?? 1,
    Category.tech => p.rank(Mutation.values.byName(id)),
    Category.module => p.modules[id] ?? 0,
    Category.active => p.skills[Skill.values.byName(id)] ?? 1,
    Category.passive => p.passives[Passive.values.byName(id)] ?? 0,
  };

  TowerType? get tower => switch (category) {
    Category.tower || Category.ammo => TowerType.values.byName(id),
    _ => owner,
  };

  List<String> needs(Progress p) => [
    if (tower case final t?) ...[
      ...p.towerNeeds(t),
      if (p.level(t) < body) 'Thân cấp $body',
    ],
    if (after > 0 &&
        !p.stars.containsKey(after) &&
        (tower == null || after != towerUnlock[tower]))
      'Thắng bài $after',
    if (category == Category.tech && !p.decoded(Mutation.values.byName(id)))
      'Hạ ${p.samples[Mutation.values.byName(id)] ?? 0}/${p.needed(Mutation.values.byName(id))} quái · ${Mutation.values.byName(id).label}',
  ];
  bool unlocked(Progress p) => needs(p).isEmpty;
  int? cost(Progress p) => unlocked(p) ? price(p) : null;
  int? price(Progress p) {
    final n = rank(p);
    if (n >= cap) return null;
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
    this.fusion,
    required Iterable<TowerType> towers,
    required Iterable<Skill> skills,
    Map<TowerType, String> modules = const {},
  }) : towers = Set.unmodifiable(towers),
       skills = Set.unmodifiable(skills),
       modules = Map.unmodifiable(modules) {
    if (size == 0 ||
        size > 5 ||
        this.skills.length > 2 ||
        !this.towers.containsAll(modules.keys)) {
      throw ArgumentError('Vượt giới hạn mang theo');
    }
  }
  final Fusion? fusion;
  int get size => towers.length + (fusion == null ? 0 : 1);
  bool legal(Progress p, TowerLimit? limit) =>
      size <= p.towerLimit &&
      (fusion == null
          ? (limit?.allows(towers) ?? true)
          : p.recipes.contains(fusion) &&
                p.hasParents(fusion!) &&
                fusion!.allowed(limit, towers));
  final Set<TowerType> towers;
  final Set<Skill> skills;
  final Map<TowerType, String> modules;
  static final trial = Loadout(
    towers: [TowerType.gun, TowerType.cannon, TowerType.ice],
    skills: [Skill.strike],
  );

  bool allowed(Progress p, List<Upgrade> items, [TowerLimit? limit]) {
    final open = items.where((i) => i.unlocked(p));
    return legal(p, limit) &&
        towers.every(
          (t) =>
              open.any((i) => i.category == Category.tower && i.id == t.name),
        ) &&
        skills.every(
          (s) =>
              open.any((i) => i.category == Category.active && i.id == s.name),
        ) &&
        modules.entries.every(
          (e) => items.any(
            (i) =>
                i.category == Category.module &&
                i.owner == e.key &&
                i.id == e.value &&
                i.rank(p) > 0,
          ),
        );
  }

  Map<String, dynamic> toJson() => {
    if (fusion != null) 'fusion': fusion!.name,
    'towers': towers.map((t) => t.name).toList(),
    'skills': skills.map((s) => s.name).toList(),
    'modules': {for (final e in modules.entries) e.key.name: e.value},
  };
  factory Loadout.fromJson(Map<String, dynamic> data) => Loadout(
    fusion: data['fusion'] == null
        ? null
        : Fusion.values.byName(data['fusion'] as String),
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
  int get slow => min(
    75,
    40 +
        ((level(TowerType.ice) - 1) * 20 / 9).round() +
        refinement(TowerType.ice),
  );
  int get iceHold =>
      (apex[TowerType.ice] == Apex.linger
          ? 2 * hz
          : (level(TowerType.ice) - 1) * 5) +
      max(0, refinement(TowerType.ice) - 15) * 3;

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
