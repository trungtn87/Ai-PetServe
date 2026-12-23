import 'dart:convert';
import 'dart:math';

import 'config.dart';
import 'elements.dart';
import 'rng.dart';

int campaignHp(int level) =>
    level <= 55 ? 160 + 8 * (level - 6) : 552 + 3 * (level - 55);

enum Formation {
  wide,
  escort,
  wings,
  siege,
  feint,
  alternate,
  dense,
  airSiege,
  layers,
  rotate,
}

class Chapter {
  Chapter._(Map<String, dynamic> data)
    : name = data['name'] as String,
      story = data['story'] as String,
      main = (data['main'] as List)
          .cast<String>()
          .map(RobotType.values.byName)
          .toList(),
      formation = Formation.values.byName(data['formation'] as String),
      rules = (data['rules'] as List)
          .cast<String>()
          .map(Rule.values.byName)
          .toList();

  final String name, story;
  final List<RobotType> main;
  final List<Rule> rules;
  final Formation formation;

  static List<Chapter> parse(String source) {
    final chapters = (jsonDecode(source) as List)
        .cast<Map<String, dynamic>>()
        .map(Chapter._)
        .toList();
    if (chapters.length != 10 ||
        chapters.any(
          (c) =>
              c.main.isEmpty ||
              c.rules.length > 2 ||
              c.rules.toSet().length != c.rules.length,
        )) {
      throw const FormatException('Sai kịch bản chương');
    }
    return chapters;
  }

  List<Rule> rulesFor(int chapter) {
    final pool = Rule.values.where((r) => !rules.contains(r)).toList();
    SeededRng(chapter).shuffle(pool);
    if (rules.isEmpty) return pool.take(2).toList();
    if (chapter < 12) return rules;
    return [rules.first, pool.first];
  }

  // Mỗi ngân sách là số robot thật, kể cả từng con Đàn.
  static const _budget = [960, 300, 450, 80, 360, 330, 180, 80, 140, 80];

  Scenario generate(
    int level,
    Scenario economy, {
    Set<TowerType>? opened,
    String? mainTower,
    Set<Fusion> recipes = const {},
  }) {
    final chapter = chapterOf(level), stage = stageOf(level);
    final open =
        opened ??
        TowerType.values.where((t) => towerUnlock[t]! < level).toSet();
    final limit = drawLimit(level, open);
    final (variants, ban) = drawVariants(level, open, limit);
    final rng = SeededRng(level);
    final special = rulesFor(chapter);
    final count = stage <= 3 ? 4 : 5;
    final total =
        (_budget[(chapter - 2) % 10] + (stage - 1) * 10) *
        count ~/
        4 ~/
        10 *
        10;
    // Dồn phần tăng vào các đợt sau, không đổi đợt mở màn.
    final extra = (total * (count - 1) ~/ count ~/ 50) * 10;
    final specialist = chapter < 6
        ? null
        : switch (formation) {
            Formation.feint ||
            Formation.airSiege ||
            Formation.wings => RobotType.digger,
            Formation.alternate ||
            Formation.layers ||
            Formation.wide => RobotType.shielder,
            _ => RobotType.engineer,
          };
    final tactics = Formation.values
        .where((f) => f != Formation.rotate)
        .toList();
    rng.shuffle(tactics);
    final waves = <List<Spawn>>[];
    var used = 0;
    for (var i = 0; i < count; i++) {
      final target =
          ((total * (i + 1) / count + extra * i / (count - 1)) / 10).round() *
          10;
      final tactic = formation == Formation.rotate ? tactics[i] : formation;
      waves.add(_wave(rng, tactic, target - used, (level + i).isEven));
      if (specialist != null) _specialize(waves.last, specialist);
      if (stage == 5) _escort(waves.last, i);
      used = target;
    }
    return Scenario(
      waves,
      special.contains(Rule.noRest) ? 0 : 10,
      {...economy.rewards, ?specialist: 3},
      parts: {...economy.parts, ?specialist: 2},
      beamStep: economy.beamStep,
      name: name,
      hpPercent: campaignHp(level),
      boss: stage == 5,
      production: stage == 5 ? main.first : null,
      chapterName: name,
      story: story,
      rules: special,
      limit: limit ?? ban,
      challenge: Challenge.draw(
        level,
        main.first,
        open,
        limit ?? ban,
        mainTower,
        recipes,
      ),
      variants: variants,
      surge: Variant.surgeFor(chapter),
      step: chapter >= 22 ? (chapter - 12) ~/ 10 : 0,
    );
  }

  // Luồng rút riêng, không dịch lịch robot, hai luật chương hay luật giới hạn.
  (List<Variant>, TowerLimit?) drawVariants(
    int level,
    Set<TowerType> opened,
    TowerLimit? limit,
  ) {
    final chapter = chapterOf(level), stage = stageOf(level);
    // Bài đã có luật giới hạn tháp chỉ thêm một biến thể.
    final count = limit != null
        ? min(1, Variant.countFor(chapter))
        : Variant.countFor(chapter);
    if (count <= 0) return (const [], null);
    final rng = SeededRng(level * 104729 + 17);
    final pool = [...Variant.values];
    rng.shuffle(pool);
    final safe = _safeBans(opened);
    final banned = safe.isEmpty
        ? null
        : safe.elementAt(rng.nextInt(safe.length));
    final result = <Variant>[];
    for (final v in pool) {
      if (result.length == count) break;
      final skip = switch (v) {
        // Không chồng hai giới hạn tháp. Bài trùm không cấm tháp.
        Variant.ban =>
          banned == null || limit != null || stage == 5 || opened.length < 3,
        Variant.slots => rules.contains(Rule.fourSlots) || limit != null,
        _ => false,
      };
      if (!skip) result.add(v);
    }
    return (
      List<Variant>.unmodifiable(result),
      result.contains(Variant.ban) ? TowerLimit.ban(banned!) : null,
    );
  }

  static const _counters = {
    RobotType.flying: [TowerType.antiAir, TowerType.coil],
    RobotType.heavy: [TowerType.cannon, TowerType.mortar, TowerType.beam],
    RobotType.swarm: [TowerType.cannon, TowerType.coil, TowerType.mortar],
    RobotType.runner: [TowerType.gun, TowerType.ice, TowerType.coil],
    RobotType.breaker: [TowerType.gun, TowerType.beam, TowerType.cannon],
    RobotType.soldier: [TowerType.gun, TowerType.cannon, TowerType.beam],
  };

  // Tháp được phép cấm: không phải cách trị duy nhất của robot chính.
  Set<TowerType> _safeBans(Set<TowerType> opened) {
    final safe = TowerType.values.where(opened.contains).toSet();
    for (final robot in main) {
      final strong = _counters[robot]!.where(opened.contains).toList();
      if (strong.length == 1) safe.remove(strong.single);
    }
    // Luôn giữ Phòng không ở chương có Bay làm chủ lực.
    if (main.contains(RobotType.flying)) safe.remove(TowerType.antiAir);
    return safe;
  }

  // Luồng rút độc lập, không dịch lịch robot hay hai luật chương.
  TowerLimit? drawLimit(int level, Set<TowerType> opened) {
    final c = chapterOf(level), stage = stageOf(level);
    final rng = SeededRng(level * 7919);
    if (c < 4 ||
        (stage != 3 && !(c >= 12 && stage == 2 && rng.nextInt(2) == 0))) {
      return null;
    }
    final safe = _safeBans(opened);
    final groups = TowerGroup.values
        .where((g) => g.members.any(opened.contains))
        .toList();
    if (opened.isEmpty) return null;
    // Rút nhóm và tháp trước khi rút luật, độc lập với lịch quân.
    final group = groups[rng.nextInt(groups.length)];
    final ban = safe.isEmpty ? null : safe.elementAt(rng.nextInt(safe.length));
    return switch (rng.nextInt(7)) {
      0 => const TowerLimit.three(),
      2 when ban != null && opened.length > 1 => TowerLimit.ban(ban),
      _ => TowerLimit.only(group),
    };
  }

  // Thay 1/10 quân, ưu tiên quân phụ. Giữ mũi dẫn và hậu vệ.
  void _specialize(List<Spawn> wave, RobotType specialist) {
    final quota = wave.length ~/ 10;
    final choices = [
      for (int i = 1; i < wave.length - 1; i++)
        if (formation == Formation.rotate || !main.contains(wave[i].type)) i,
    ];
    for (int k = 0; k < quota; k++) {
      final i = choices[((k + .5) * choices.length / quota).floor()];
      final original = wave[i];
      // Kỹ sư theo sau một robot vừa vào cùng đường.
      if (specialist == RobotType.engineer) {
        final leader = wave[i - 1];
        wave[i] = (
          tick: leader.tick + hz ~/ 2,
          column: leader.column,
          type: specialist,
        );
      } else {
        wave[i] = (
          tick: original.tick,
          column: original.column,
          type: specialist,
        );
      }
    }
    wave.sort((a, b) => a.tick.compareTo(b.tick));
  }

  // Bài trùm có quân hậu vệ để cả trận kéo dài khoảng 5–6 phút ở ×1.
  // Tách từ ngân sách hiện có, không cộng thêm robot vào tỷ lệ chính.
  void _escort(List<Spawn> wave, int index) {
    final (type, second) = switch (formation) {
      Formation.wide => (RobotType.heavy, 45),
      Formation.wings when index < 4 => (RobotType.heavy, 43),
      Formation.siege when index > 0 => (RobotType.heavy, 48),
      Formation.alternate || Formation.layers => (RobotType.flying, 48),
      Formation.dense || Formation.airSiege => (RobotType.flying, 46),
      Formation.rotate when index < 4 => (RobotType.flying, 45),
      _ => (null, 0),
    };
    if (type == null) return;
    final i = wave.lastIndexWhere((r) => r.type == type);
    if (i <= 0) return;
    final guard = wave.removeAt(i);
    wave.add((tick: second * hz, column: guard.column, type: guard.type));
  }

  List<Spawn> _wave(SeededRng rng, Formation tactic, int size, bool left) {
    const heavy = RobotType.heavy,
        air = RobotType.flying,
        runner = RobotType.runner,
        breaker = RobotType.breaker,
        swarm = RobotType.swarm,
        soldier = RobotType.soldier;
    // Giáp nặng chiếm nhiều máu hơn. Phân bổ theo trọng số trước khi xáo.
    const weights = {
      heavy: 1,
      breaker: 3,
      soldier: 6,
      runner: 6,
      air: 6,
      swarm: 10,
    };
    List<RobotType> fill(Iterable<RobotType> types, int n) {
      final bag = [for (final t in types) ...List.filled(weights[t]!, t)];
      final result = [for (var i = 0; i < n; i++) bag[i * bag.length ~/ n]];
      rng.shuffle(result);
      return result;
    }

    final others = RobotType.values.where(
      (t) => !t.specialist && !main.contains(t),
    );
    final robots = others.isEmpty
        ? fill(main, size)
        : [...fill(main, size * 7 ~/ 10), ...fill(others, size * 3 ~/ 10)];
    if ((tactic == Formation.airSiege ||
            tactic == Formation.siege ||
            tactic == Formation.escort) &&
        !robots.contains(heavy)) {
      robots[robots.length - 1] = heavy;
    }
    rng.shuffle(robots);
    final result = <Spawn>[];
    final seen = <RobotType, int>{};
    var decoys = 0;
    final tanks = robots.where((r) => r == heavy).length;
    int side(bool near) {
      final offset = rng.nextInt(3);
      return left == near ? 1 + offset : 7 - offset;
    }

    int lane(int i) => side(i % 5 < 3);
    for (final (i, t) in robots.indexed) {
      final k = seen.update(t, (v) => v + 1, ifAbsent: () => 0);
      var column = lane(i);
      var second = i * 39 / size;
      switch (tactic) {
        case Formation.wide:
          column = left ? i % 7 + 1 : 7 - i % 7;
        case Formation.escort:
        case Formation.siege:
        case Formation.airSiege:
          if (t == heavy) {
            second = k * 18 / tanks;
          } else {
            second = 6 + second * .85;
          }
          if (t == air && tactic == Formation.airSiege) column = side(k.isEven);
        case Formation.wings:
          column = t == air ? side(k.isEven) : 3 + rng.nextInt(3);
        case Formation.feint:
          final late = t == runner || t == breaker;
          column = side(!late);
          final j = late ? k : decoys++;
          second = (late ? 8 : 0) + (j % 4) * 10 + j / size * 2;
        case Formation.alternate:
          second = (i % 5) * 8 + (t == air ? 4 : 0) + i / size * 3;
        case Formation.dense:
          second = (i % 4) * 12 + i / size * 2;
        case Formation.layers:
          second =
              (t == heavy
                      ? 0
                      : t == air
                      ? 2
                      : 1) *
                  13 +
              i / size * 12;
        case Formation.rotate:
          throw StateError('Chưa chọn đội hình');
      }
      if (t == heavy && second > 21) second *= .5;
      result.add((tick: (second * hz).round(), column: column, type: t));
    }
    result.sort((a, b) => a.tick.compareTo(b.tick));
    // Giữ một tốp nhanh cuối đợt để nhịp chiến đấu không phụ thuộc vào nghỉ.
    final tail = result.lastIndexWhere(
      (r) => r.type == runner || r.type == air || r.type == swarm,
    );
    if (tail >= 0) {
      final last = result.removeAt(tail);
      result.add((tick: 40 * hz, column: last.column, type: last.type));
    }
    return result;
  }
}

// Lưu lịch ra quân đã chốt, không sinh lại theo phiên bản của bộ tạo bài.
Map<String, dynamic> freezeScenario(Scenario s) => {
  'name': s.name,
  if (s.challenge != null) 'challenge': s.challenge!.toJson(),
  'chapter': s.chapterName,
  'story': s.story,
  'hp': s.hpPercent,
  if (s.boss) 'production': s.production?.name,
  if (s.limit != null) 'limit': s.limit!.code,
  if (s.variants.isNotEmpty) 'variants': [for (final v in s.variants) v.name],
  if (s.surge > 0) 'surge': s.surge,
  if (s.step > 0) 'step': s.step,
  'rules': [for (final r in s.rules) r.name],
  'rest': s.restSeconds,
  'beam': s.beamStep,
  'rewards': {for (final e in s.rewards.entries) e.key.name: e.value},
  'parts': {for (final e in s.parts.entries) e.key.name: e.value},
  'waves': [
    for (final wave in s.waves)
      [
        for (final r in wave) [r.tick, r.column, r.type.name],
      ],
  ],
};

Scenario thawScenario(Map<String, dynamic> data) {
  Map<RobotType, int> amounts(String key) => (data[key] as Map<String, dynamic>)
      .map((k, v) => MapEntry(RobotType.values.byName(k), v as int));
  final waves = <List<Spawn>>[];
  for (final wave in data['waves'] as List) {
    final row = <Spawn>[];
    for (final spawn in wave as List) {
      if (spawn case [int tick, int column, String type]
          when tick >= 0 && column >= 1 && column <= columns) {
        row.add((
          tick: tick,
          column: column,
          type: RobotType.values.byName(type),
        ));
      } else {
        throw const FormatException('Sai bọ');
      }
    }
    if (row.isEmpty) throw const FormatException('Đợt trống');
    waves.add(row);
  }
  if (waves.length < 4 || waves.length > 5) {
    throw const FormatException('Sai số đợt');
  }
  return Scenario(
    waves,
    data['rest'] as int,
    amounts('rewards'),
    parts: amounts('parts'),
    beamStep: data['beam'] as int,
    name: data['name'] as String,
    challenge: data['challenge'] == null
        ? null
        : Challenge.read(data['challenge'] as Map<String, dynamic>),
    chapterName: data['chapter'] as String,
    story: data['story'] as String,
    hpPercent: data['hp'] as int,
    boss: data.containsKey('production'),
    production: data['production'] == null
        ? null
        : RobotType.values.byName(data['production'] as String),
    limit: data['limit'] == null
        ? null
        : TowerLimit.parse(data['limit'] as String),
    rules: (data['rules'] as List)
        .cast<String>()
        .map(Rule.values.byName)
        .toList(),
    variants: List.unmodifiable(
      ((data['variants'] as List?) ?? const []).cast<String>().map(
        Variant.values.byName,
      ),
    ),
    surge: data['surge'] as int? ?? 0,
    step: data['step'] as int? ?? 0,
  );
}
