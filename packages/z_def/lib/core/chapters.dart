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
  Chapter._(
    Map<String, dynamic> data,
    this.classic,
    this.maps,
    this.paths,
    this.herds,
  ) : name = data['name'] as String,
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

  // Giữ bộ tạo lịch 4042 cho phép đo hồi quy trên cùng chiến dịch.
  final bool classic;
  // Tắt để đo lại giai đoạn 10 trên cùng chiến dịch không có bản đồ.
  final bool maps;
  // Tắt để đo lại giai đoạn 11 với sáu bản đồ rộng cho mọi bài.
  final bool paths, herds;
  final String name, story;
  final List<RobotType> main;
  final List<Rule> rules;
  final Formation formation;

  static List<Chapter> parse(
    String source, {
    bool classic = false,
    bool maps = true,
    bool paths = true,
    bool herds = false,
  }) {
    final chapters = (jsonDecode(source) as List)
        .cast<Map<String, dynamic>>()
        .map(
          (d) => Chapter._(
            d,
            classic,
            maps && !classic,
            paths && maps && !classic,
            herds && !classic,
          ),
        )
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
    bool legacyFusion = false,
  }) {
    final chapter = chapterOf(level), stage = stageOf(level);
    final open =
        (opened ?? TowerType.values.where((t) => towerUnlock[t]! < level))
            .where((t) => !classic || t.index < 7)
            .toSet();
    // Tính luật của cả năm bài trước khi rút thời tiết. Không tiêu số
    // từ luồng sinh đợt, kể cả khi một kiểu thời tiết bị loại.
    final rules =
        <
          int,
          ({TowerLimit? limit, List<Variant> variants, Challenge? challenge})
        >{};
    final first = level - stage + 1;
    for (var n = first; n < first + 5; n++) {
      final limit = drawLimit(n, open);
      final (variants, ban) = drawVariants(n, open, limit);
      final primary = _primary(n);
      rules[n] = (
        limit: limit ?? ban,
        variants: variants,
        challenge: Challenge.draw(
          n,
          primary,
          open,
          limit ?? ban,
          mainTower,
          recipes,
          classic ? BossKind.queen : BossKind.of(chapter),
          legacyFusion,
        ),
      );
    }
    final rule = rules[level]!;
    final kind = stage == 5 && !classic ? BossKind.of(chapter) : BossKind.queen;
    final weather = classic
        ? Weather.clear
        : drawWeather(
            chapter,
            open,
            rules.values.map((r) => (r.limit, r.challenge)),
          );
    final special = rulesFor(chapter);
    final layout = maps
        ? drawLayout(chapter, [
            for (final r in rules.values)
              (
                four:
                    special.contains(Rule.fourSlots) ||
                    r.variants.contains(Variant.slots),
                challenge: r.challenge,
              ),
          ])
        : MapLayout.straight;
    final lanes = paths && chapter >= 6 && stage < 5
        ? LaneMap.draw(
            level,
            gates: Scenario.maxLaneGates(
              fourSlots:
                  special.contains(Rule.fourSlots) ||
                  rule.variants.contains(Variant.slots),
              limit: rule.limit,
              challenge: rule.challenge,
            ),
          )
        : null;
    final rng = SeededRng(level);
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
      if (!classic && chapter >= 14) _replace(waves.last, level, i);
      used = target;
    }
    return Scenario(
      waves,
      special.contains(Rule.noRest) ? 0 : 10,
      {
        ...economy.rewards,
        ?specialist: 3,
        if (!classic && chapter >= 14) ...pestRewards,
      },
      herdShare: herds && chapter >= 6 ? 35 : 0,
      weather: weather,
      // Bài trùm giữ bản đồ rộng vì Nữ chúa to hơn một đường.
      layout: lanes == null ? layout : MapLayout.straight,
      lanes: lanes,
      gardenRules: !classic,
      parts: {
        ...economy.parts,
        ?specialist: 2,
        if (!classic && chapter >= 14) ...pestParts,
      },
      beamStep: economy.beamStep,
      name: name,
      hpPercent: campaignHp(level),
      boss: stage == 5,
      bossKind: kind,
      bossHp: stage == 5 && !classic ? kind.campaignHp(chapter) : 100,
      // Đi cùng bản đồ nhiều đường. Bộ bài bản đồ rộng cũ giữ để đối chiếu.
      leader: stage < 5 && paths ? leaderHp(chapter) : 0,
      production: stage == 5 && kind == BossKind.queen ? main.first : null,
      chapterName: name,
      story: story,
      rules: special,
      limit: rule.limit,
      challenge: rule.challenge,
      variants: rule.variants,
      surge: Variant.surgeFor(chapter),
      step: chapter >= 22 ? (chapter - 12) ~/ 10 : 0,
    );
  }

  /// Máu quái đầu đàn so với Gã khổng lồ. Giảm bớt ở chương xa, nơi quái đã
  /// trâu và có thêm chiêu.
  static int leaderHp(int chapter) => switch (chapter) {
    < 4 => 0,
    < 22 => 8,
    < 32 => 7,
    _ => 6,
  };

  static const pestRewards = {
    RobotType.nest: 3,
    RobotType.larva: 1,
    RobotType.moth: 3,
    RobotType.worm: 2,
  };
  static const pestParts = {
    RobotType.nest: 2,
    RobotType.larva: 1,
    RobotType.moth: 2,
    RobotType.worm: 1,
  };

  // Mỗi loài thay đúng một loài cùng máu cơ bản. Năm đốt chia
  // chung ngân sách của một Gã khổng lồ, kể cả phần dư do làm tròn.
  Iterable<RobotType> _pests(int n) sync* {
    if (classic) return;
    final chapter = chapterOf(n), stage = stageOf(n);
    if (chapter >= 14 && (stage == 1 || stage == 5)) yield RobotType.nest;
    if (chapter >= 14 && (stage == 2 || stage == 1)) yield RobotType.larva;
    if (chapter >= 20 && (stage == 3 || stage == 5)) yield RobotType.moth;
    if (chapter >= 26 && (stage == 4 || stage == 5)) yield RobotType.worm;
  }

  RobotType _primary(int n) {
    for (final t in _pests(n)) {
      if (main.any((r) => r.hp == t.hp) && stageOf(n) != 5) return t;
    }
    return main.first;
  }

  void _replace(List<Spawn> wave, int n, int index) {
    final rng = SeededRng(n * 1009 + index);
    for (final type in _pests(n)) {
      final options = [
        for (final (i, r) in wave.indexed)
          if (r.type.hp == type.hp) i,
      ];
      rng.shuffle(options);
      final count = type == RobotType.larva || type == RobotType.moth
          ? max(1, options.length ~/ 6)
          : 1;
      for (final i in options.take(count)) {
        final r = wave[i];
        wave[i] = (
          tick: r.tick,
          column: type == RobotType.nest ? 1 + rng.nextInt(columns) : r.column,
          type: type,
        );
      }
    }
  }

  static Weather drawWeather(
    int chapter,
    Set<TowerType> open,
    Iterable<(TowerLimit?, Challenge?)> rules,
  ) {
    if (chapter < 12) return Weather.clear;
    final pool = [Weather.clear, ...Weather.values];
    final rng = SeededRng(chapter * 15485863 + 101);
    for (final (limit, goal) in rules) {
      if (goal?.id == ChallengeId.feared) {
        if (goal?.element == Element.lua) pool.remove(Weather.rain);
        if (goal?.element == Element.nuoc) pool.remove(Weather.sun);
      }
      if (!open.any((t) => t.depth >= 6 && (limit?.allows([t]) ?? true))) {
        pool.remove(Weather.fog);
      }
    }
    const weighted = [Weather.clear, ...Weather.values];
    while (true) {
      final draw = weighted[rng.nextInt(weighted.length)];
      if (pool.contains(draw)) return draw;
    }
  }

  /// Bản đồ của chương, rút theo seed riêng từ Chương 6. Không rút bản đồ
  /// có cổng thiếu ô tháp hay Ba cổng nhỏ khi bài chỉ cho mang 3 tháp.
  static MapLayout drawLayout(
    int chapter,
    Iterable<({bool four, Challenge? challenge})> rules,
  ) {
    if (chapter < 6) return MapLayout.straight;
    final pool = [...MapLayout.values];
    for (final r in rules) {
      final usable = r.four ? const [2, 3, 5, 6] : slots;
      pool.removeWhere((m) => !m.covered(usable));
      if (r.challenge?.id == ChallengeId.threeTowers) {
        pool.remove(MapLayout.threeGates);
      }
    }
    final rng = SeededRng(chapter * 104723 + 211);
    while (true) {
      final draw = MapLayout.values[rng.nextInt(MapLayout.values.length)];
      if (pool.contains(draw)) return draw;
    }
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
    final safe = _safeBans(opened, level);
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
    RobotType.nest: [TowerType.mortar, TowerType.spore, TowerType.beam],
    RobotType.larva: [TowerType.spore, TowerType.vine, TowerType.gun],
    RobotType.moth: [TowerType.antiAir, TowerType.coil],
    RobotType.worm: [TowerType.spore, TowerType.swamp, TowerType.cannon],
    RobotType.flying: [TowerType.antiAir, TowerType.coil],
    RobotType.heavy: [TowerType.cannon, TowerType.mortar, TowerType.beam],
    RobotType.swarm: [TowerType.cannon, TowerType.coil, TowerType.mortar],
    RobotType.runner: [TowerType.gun, TowerType.ice, TowerType.coil],
    RobotType.breaker: [TowerType.gun, TowerType.beam, TowerType.cannon],
    RobotType.soldier: [TowerType.gun, TowerType.cannon, TowerType.beam],
  };

  // Tháp được phép cấm: không phải cách trị duy nhất của robot chính.
  Set<TowerType> _safeBans(Set<TowerType> opened, int level) {
    final safe = TowerType.values.where(opened.contains).toSet();
    for (final robot in [...main, ..._pests(level)]) {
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
    final safe = _safeBans(opened, level);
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
      _ => TowerLimit.only(group, classic: classic),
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
      (t) => !t.specialist && !t.gardenPest && !main.contains(t),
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

// Mã lưu v10 cố định, không phụ thuộc thứ tự khai báo RobotType.
const _robotCodes = {
  RobotType.soldier: 0,
  RobotType.runner: 1,
  RobotType.heavy: 2,
  RobotType.swarm: 3,
  RobotType.flying: 4,
  RobotType.breaker: 5,
  RobotType.engineer: 6,
  RobotType.shielder: 7,
  RobotType.digger: 8,
  RobotType.nest: 9,
  RobotType.larva: 10,
  RobotType.moth: 11,
  RobotType.worm: 12,
};
final _robots = {for (final e in _robotCodes.entries) e.value: e.key};

// Fletcher-16 để phát hiện lỗi kể cả khi chuỗi vẫn là Base64 hợp lệ.
int _checkWave(List<int> bytes, int length) {
  int a = 0, b = 0;
  for (int i = 0; i < length; i++) {
    a = (a + bytes[i]) % 255;
    b = (b + a) % 255;
  }
  return (b << 8) | a;
}

// Một byte loại + cột, sau đó là độ lệch nhịp dạng varint.
// Bit cao báo nhịp lùi, giữ cả thứ tự gốc khi lịch chưa sắp xếp.
String _packWave(List<Spawn> wave) {
  final bytes = <int>[];
  int previous = 0;
  for (final r in wave) {
    if (r.column < 1 || r.column > columns || r.tick < 0) {
      throw const FormatException('Sai quái');
    }
    final delta = r.tick - previous;
    previous = r.tick;
    bytes.add((delta < 0 ? 128 : 0) | (_robotCodes[r.type]! << 3) | r.column);
    int tick = delta.abs();
    while (tick >= 128) {
      bytes.add(128 | (tick & 127));
      tick >>= 7;
    }
    bytes.add(tick);
  }
  final check = _checkWave(bytes, bytes.length);
  bytes.addAll([check >> 8, check & 255]);
  return base64Encode(bytes);
}

List<Spawn> _unpackWave(String source) {
  const bad = FormatException('Sai lịch ra quân');
  final bytes = base64Decode(source);
  final end = bytes.length - 2;
  if (end < 2 ||
      base64Encode(bytes) != source ||
      _checkWave(bytes, end) != (bytes[end] << 8 | bytes[end + 1])) {
    throw bad;
  }
  final row = <Spawn>[];
  int i = 0, previous = 0;
  while (i < end) {
    final code = bytes[i++];
    final column = code & 7;
    final type = _robots[(code & 127) >> 3];
    if (type == null || column == 0 || column > columns) throw bad;
    int tick = 0;
    for (int shift = 0; ; shift += 7) {
      if (i == end || shift >= 63) throw bad;
      final byte = bytes[i++];
      if (shift > 0 && byte == 0) throw bad;
      tick |= (byte & 127) << shift;
      if (byte < 128) break;
    }
    if (code >= 128 && tick == 0) throw bad;
    previous += code >= 128 ? -tick : tick;
    if (previous < 0) throw bad;
    row.add((tick: previous, column: column, type: type));
  }
  return row;
}

// Lưu lịch ra quân đã chốt, không sinh lại theo phiên bản của bộ tạo bài.
Map<String, dynamic> freezeScenario(Scenario s) => {
  if (s.herdShare > 0) 'herdShare': s.herdShare,
  'name': s.name,
  if (s.gardenRules) 'weather': s.weather.name,
  if (s.layout != MapLayout.straight) 'map': s.layout.name,
  if (s.lanes case final m?) 'lanes': m.toJson(),
  if (s.challenge != null) 'challenge': s.challenge!.toJson(),
  'chapter': s.chapterName,
  'story': s.story,
  'hp': s.hpPercent,
  if (s.boss) 'production': s.production?.name,
  if (s.bossKind != BossKind.queen) 'bossKind': s.bossKind.name,
  if (s.bossHp != 100) 'bossHp': s.bossHp,
  if (s.leader > 0) 'leader': s.leader,
  if (s.limit != null) 'limit': s.limit!.code,
  if (s.variants.isNotEmpty) 'variants': [for (final v in s.variants) v.name],
  if (s.surge > 0) 'surge': s.surge,
  if (s.step > 0) 'step': s.step,
  'rules': [for (final r in s.rules) r.name],
  'rest': s.restSeconds,
  'beam': s.beamStep,
  'rewards': {for (final e in s.rewards.entries) e.key.name: e.value},
  'parts': {for (final e in s.parts.entries) e.key.name: e.value},
  'waves': [for (final wave in s.original.waves) _packWave(wave)],
};

Scenario thawScenario(Map<String, dynamic> data) {
  Map<RobotType, int> amounts(String key) => (data[key] as Map<String, dynamic>)
      .map((k, v) => MapEntry(RobotType.values.byName(k), v as int));
  final waves = <List<Spawn>>[];
  for (final wave in data['waves'] as List) {
    if (wave is String) {
      waves.add(_unpackWave(wave));
      continue;
    }
    if (wave is! List) throw const FormatException('Sai đợt');
    final row = <Spawn>[];
    for (final spawn in wave) {
      if (spawn case [int tick, int column, String type]
          when tick >= 0 && column >= 1 && column <= columns) {
        row.add((
          tick: tick,
          column: column,
          type: RobotType.values.byName(type),
        ));
      } else {
        throw const FormatException('Sai quái');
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
    herdShare: data['herdShare'] as int? ?? 0,
    name: data['name'] as String,
    gardenRules: data.containsKey('weather'),
    weather: Weather.values.byName(data['weather'] as String? ?? 'clear'),
    layout: MapLayout.values.byName(data['map'] as String? ?? 'straight'),
    lanes: data['lanes'] == null
        ? null
        : LaneMap.read(data['lanes'] as Map<String, dynamic>),
    challenge: data['challenge'] == null
        ? null
        : Challenge.read(data['challenge'] as Map<String, dynamic>),
    chapterName: data['chapter'] as String,
    story: data['story'] as String,
    hpPercent: data['hp'] as int,
    boss: data.containsKey('production'),
    bossKind: BossKind.values.byName(data['bossKind'] as String? ?? 'queen'),
    bossHp: data['bossHp'] as int? ?? 100,
    leader: data['leader'] as int? ?? 0,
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
