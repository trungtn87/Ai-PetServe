import 'battle_log.dart';
import 'config.dart';
import 'formation.dart';
import 'game.dart';
import 'game_map.dart';
import 'replay.dart';
import 'rng.dart';

/// Ngưỡng đo đã chốt.
class BalanceThresholds {
  const BalanceThresholds({
    this.minWinHp = 8,
    this.transferExtraLoss = 4,
    this.noReadLossMaps = 2,
    this.randomBuilds = 200,
    this.randomWinRate = 0.10,
  });

  /// Thắng đẹp: lõi còn từ chừng này máu.
  final int minWinHp;

  /// Chơi kém: thua, hoặc mất thêm từ chừng này máu so với đội hình tốt nhất.
  final int transferExtraLoss;

  /// Bot không nhìn báo trước phải thua ở ít nhất chừng này map.
  final int noReadLossMaps;
  final int randomBuilds;
  final double randomWinRate;
}

class BestRun {
  const BestRun(this.map, this.replay, this.result);

  final GameMap map;
  final Replay replay;
  final GameResult result;

  Formation get formation => Formation.fromBuilds(map, result.builds);
}

class TransferRow {
  const TransferRow({
    required this.from,
    required this.to,
    required this.result,
    required this.bestHp,
    required this.expectation,
  });

  final GameMap from;
  final GameMap to;
  final GameResult result;
  final int bestHp;
  final WeakExpectation? expectation;

  int get extraLoss => bestHp - result.coreHp;

  bool get playsWorse => !result.won || extraLoss >= const BalanceThresholds().transferExtraLoss;

  bool get reasonMatches {
    final e = expectation;
    final source = result.mainSource;
    if (e == null || source == null) return false;
    if (source.lane != e.lane) return false;
    if (e.wave != null && source.wave != e.wave) return false;
    return true;
  }
}

class RandomRow {
  const RandomRow(this.map, this.runs, this.wins);

  final GameMap map;
  final int runs;
  final int wins;

  double get winRate => runs == 0 ? 0 : wins / runs;
}

class BalanceReport {
  BalanceReport({
    required this.thresholds,
    required this.best,
    required this.transfers,
    required this.noRead,
    required this.random,
  });

  final BalanceThresholds thresholds;
  final List<BestRun> best;
  final List<TransferRow> transfers;
  final Map<String, GameResult> noRead;
  final List<RandomRow> random;

  bool get step2 => best.every((b) => b.result.won && b.result.coreHp >= thresholds.minWinHp);
  bool get step3 => transfers.every((t) => t.playsWorse);
  bool get step4 => transfers.every((t) => !t.playsWorse || t.reasonMatches);
  bool get step5NoRead =>
      noRead.values.where((r) => !r.won).length >= thresholds.noReadLossMaps;
  bool get step5Random => random.every((r) => r.winRate <= thresholds.randomWinRate);
  bool get passed => step2 && step3 && step4 && step5NoRead && step5Random;
}

/// Bot đo cân bằng: tìm đội hình tốt nhất khi đọc báo trước, mang đội hình
/// sang map khác, và so với bot không nhìn báo trước cùng các cách xây ngẫu nhiên.
class BalanceBot {
  BalanceBot(
    this.config, {
    this.thresholds = const BalanceThresholds(),
    this.seed = 1,
    this.beamWidth = 6,
    this.candidatesPerState = 36,
  });

  final GameConfig config;
  final BalanceThresholds thresholds;
  final int seed;
  final int beamWidth;
  final int candidatesPerState;

  /// Bước 1: trước mỗi đợt, đọc phương án đã công bố rồi tìm cách xây tốt nhất
  /// với số điện đang có (tìm theo chùm, có giới hạn số ván thử).
  BestRun bestRun(GameMap map) {
    var beam = <_State>[_State(const [], null)];
    for (var wave = 1; wave <= config.waveCount; wave++) {
      final next = <_State>[];
      final seen = <String>{};
      for (final state in beam) {
        final game = playReplay(
          config,
          map,
          Replay(mapId: map.id, seed: seed, builds: state.builds),
          untilWave: wave - 1,
        );
        if (game.isOver) continue;
        for (final add in _candidates(map, game)) {
          final builds = [...state.builds, for (final c in add) BuildCommand(wave, c.slotId, c.type)];
          final key = _key(builds);
          if (!seen.add(key)) continue;
          final replay = Replay(mapId: map.id, seed: seed, builds: builds);
          final after = playReplay(config, map, replay, untilWave: wave);
          next.add(_State(builds, after));
        }
      }
      next.sort((x, y) {
        final byScore = _score(y.game!).compareTo(_score(x.game!));
        return byScore != 0 ? byScore : _key(x.builds).compareTo(_key(y.builds));
      });
      beam = next.take(beamWidth).toList();
    }
    final top = beam.first;
    final replay = Replay(mapId: map.id, seed: seed, builds: top.builds);
    return BestRun(map, replay, runReplay(config, map, replay));
  }

  double _score(Game game) {
    if (game.phase == GamePhase.lost) return -1000.0 + game.totalTicks / 100000;
    var towerValue = 0;
    for (final t in game.towers) {
      towerValue += config.tower(t.type).cost;
    }
    return game.coreHp * 1000.0 + game.energy + 0.8 * towerValue;
  }

  String _key(List<BuildCommand> builds) => builds.map((b) => b.toString()).join(',');

  /// Các cách xây cho đợt hiện tại, lọc trước bằng ước lượng nhanh theo
  /// phương án đã công bố, rồi lấy những cách tốt nhất ở mỗi số lượng tháp.
  List<List<_Add>> _candidates(GameMap map, Game game) {
    final free = [for (final s in map.slots) if (game.towerAt(s.id) == null) s];
    final all = <List<_Add>>[];
    void walk(int index, int energy, List<_Add> chosen) {
      if (index == free.length) {
        all.add(List.of(chosen));
        return;
      }
      walk(index + 1, energy, chosen);
      for (final type in TowerType.values) {
        final cost = config.tower(type).cost;
        if (cost > energy) continue;
        chosen.add(_Add(free[index].id, type));
        walk(index + 1, energy - cost, chosen);
        chosen.removeLast();
      }
    }

    walk(0, game.energy, []);
    final plan = game.currentPlan.plan;
    final scored = [
      for (final adds in all) MapEntry(adds, _estimate(map, game, plan, adds)),
    ];
    scored.sort((x, y) {
      final byValue = y.value.compareTo(x.value);
      return byValue != 0 ? byValue : _addKey(x.key).compareTo(_addKey(y.key));
    });
    final byCount = <int, int>{};
    final perCount = (candidatesPerState / 4).ceil();
    final picked = <List<_Add>>[];
    for (final entry in scored) {
      final n = entry.key.length;
      if ((byCount[n] ?? 0) >= perCount) continue;
      byCount[n] = (byCount[n] ?? 0) + 1;
      picked.add(entry.key);
    }
    picked.sort((x, y) => _addKey(x).compareTo(_addKey(y)));
    final top = [
      for (final entry in scored.take(candidatesPerState)) entry.key,
    ];
    final out = <List<_Add>>[];
    final keys = <String>{};
    for (final adds in [...top, ...picked]) {
      if (keys.add(_addKey(adds))) out.add(adds);
    }
    return out;
  }

  String _addKey(List<_Add> adds) => adds.map((a) => '${a.slotId}:${a.type.name}').join(',');

  /// Ước lượng nhanh: sát thương tháp gây được lên đường có địch, theo phương án.
  double _estimate(GameMap map, Game game, WavePlan plan, List<_Add> adds) {
    final weight = <Lane, double>{};
    final armoredShare = <Lane, double>{};
    var totalHp = 0.0;
    for (final lane in Lane.values) {
      var hp = 0.0;
      var armored = 0.0;
      for (final g in plan.lanes[lane] ?? const <SpawnGroup>[]) {
        final spec = config.robot(g.type);
        hp += spec.hp * g.count;
        if (spec.armor > 0) armored += spec.hp * g.count;
      }
      weight[lane] = hp;
      armoredShare[lane] = hp == 0 ? 0 : armored / hp;
      totalHp += hp;
    }
    if (totalHp == 0) return 0;
    final towers = <(BuildSlot, TowerType)>[
      for (final t in game.towers) (t.slot, t.type),
      for (final a in adds) (map.slot(a.slotId), a.type),
    ];
    var value = 0.0;
    for (final (slot, type) in towers) {
      final spec = config.tower(type);
      for (final lane in Lane.values) {
        final w = weight[lane]! / totalHp;
        if (w == 0) continue;
        final cells = map.geometry[lane]!.cellsInRange(slot.center, spec.range);
        if (cells == 0) continue;
        if (spec.attacks) {
          final armor = config.robot(RobotType.armored).armor;
          final share = armoredShare[lane]!;
          final factor = (1 - share) + share * ((spec.damage - armor).clamp(0, spec.damage) / spec.damage);
          final splash = spec.splash > 0 ? 1.6 : 1.0;
          value += w * spec.dps * factor * splash * cells;
        } else {
          value += w * 6.0 * cells;
        }
      }
    }
    // Giữ điện cho đợt sau cũng có giá trị, nhưng thấp hơn tháp đã đứng.
    final spent = adds.fold<int>(0, (s, a) => s + config.tower(a.type).cost);
    return value + (game.energy - spent) * 0.05;
  }

  /// Bước 3: mang đội hình tốt nhất của map này sang map kia.
  GameResult transfer(BestRun from, GameMap to) {
    final replay = from.formation.toReplay(to, seed);
    return runReplay(config, to, replay);
  }

  /// Bot không nhìn báo trước: chia đều tiền cho hai cánh, xây Xung xen kẽ.
  GameResult noReadRun(GameMap map) {
    final builds = <BuildCommand>[];
    final game = Game(config: config, map: map, seed: seed);
    final spent = <Lane, int>{Lane.a: 0, Lane.b: 0};
    Lane? sideOf(SlotRole role) => switch (role) {
          SlotRole.aGate || SlotRole.aCore => Lane.a,
          SlotRole.bGate || SlotRole.bCore => Lane.b,
          _ => null,
        };
    while (!game.isOver) {
      final pulse = config.tower(TowerType.pulse).cost;
      while (game.energy >= pulse) {
        final lane = spent[Lane.a]! <= spent[Lane.b]! ? Lane.a : Lane.b;
        BuildSlot? pick;
        for (final slot in map.slots) {
          if (game.towerAt(slot.id) == null && sideOf(slot.role) == lane) {
            pick = slot;
            break;
          }
        }
        pick ??= map.slots.where((s) => game.towerAt(s.id) == null).firstOrNull;
        if (pick == null) break;
        game.build(pick.id, TowerType.pulse);
        builds.add(BuildCommand(game.wave, pick.id, TowerType.pulse));
        spent[lane] = spent[lane]! + pulse;
      }
      game.startWave();
      game.runWave();
    }
    return runReplay(config, map, Replay(mapId: map.id, seed: seed, builds: builds));
  }

  /// Cách xây ngẫu nhiên hợp lệ: mỗi đợt chọn ngẫu nhiên số tháp muốn xây
  /// (từ 0 tới số ô còn trống), xếp ô ngẫu nhiên, mỗi tháp chọn ngẫu nhiên
  /// trong các loại còn đủ điện.
  Replay randomReplay(GameMap map, int index) {
    final rng = SeededRng(seed * 7919 + index * 104729 + map.order);
    final game = Game(config: config, map: map, seed: seed);
    final builds = <BuildCommand>[];
    while (!game.isOver) {
      final free = [for (final s in map.slots) if (game.towerAt(s.id) == null) s];
      rng.shuffle(free);
      final want = rng.nextInt(free.length + 1);
      for (final slot in free.take(want)) {
        final affordable = [
          for (final t in TowerType.values)
            if (config.tower(t).cost <= game.energy) t,
        ];
        if (affordable.isEmpty) break;
        final type = affordable[rng.nextInt(affordable.length)];
        game.build(slot.id, type);
        builds.add(BuildCommand(game.wave, slot.id, type));
      }
      game.startWave();
      game.runWave();
    }
    return Replay(mapId: map.id, seed: seed, builds: builds);
  }

  RandomRow randomRow(GameMap map) {
    var wins = 0;
    for (var i = 0; i < thresholds.randomBuilds; i++) {
      final result = runReplay(config, map, randomReplay(map, i));
      if (result.won) wins++;
    }
    return RandomRow(map, thresholds.randomBuilds, wins);
  }

  BalanceReport run(List<GameMap> maps) {
    final best = [for (final m in maps) bestRun(m)];
    final transfers = <TransferRow>[];
    for (final from in best) {
      for (final to in best) {
        if (from.map.id == to.map.id) continue;
        transfers.add(TransferRow(
          from: from.map,
          to: to.map,
          result: transfer(from, to.map),
          bestHp: to.result.coreHp,
          expectation: to.map.expectationFrom(from.map.id),
        ));
      }
    }
    return BalanceReport(
      thresholds: thresholds,
      best: best,
      transfers: transfers,
      noRead: {for (final m in maps) m.id: noReadRun(m)},
      random: [for (final m in maps) randomRow(m)],
    );
  }
}

class _State {
  _State(this.builds, this.game);

  final List<BuildCommand> builds;
  final Game? game;
}

class _Add {
  const _Add(this.slotId, this.type);

  final String slotId;
  final TowerType type;
}

String _sourceText(LeakSource? s, GameConfig config) =>
    s == null ? 'không lọt' : 'cánh ${s.lane.code}, đợt ${s.wave}, robot ${config.robot(s.mainType).name} (${s.hpLost} máu)';

String _ok(bool v) => v ? 'Đạt' : 'Chưa';

/// Bảng kết quả dạng Markdown, để dán vào PR.
String formatReport(BalanceReport report, GameConfig config) {
  final b = StringBuffer();
  final t = report.thresholds;
  b.writeln('### Bước 1–2 · Đội hình tốt nhất khi đọc báo trước (thắng đẹp: lõi còn ≥ ${t.minWinHp}/${config.coreHp})');
  b.writeln();
  b.writeln('| Map | Đội hình | Phương án AI | Lõi còn | Nguồn mất máu | Đạt |');
  b.writeln('|---|---|---|---|---|---|');
  for (final run in report.best) {
    final r = run.result;
    b.writeln('| ${run.map.name} | ${run.formation} | ${r.planIds.join(' → ')} | '
        '${r.coreHp}/${config.coreHp}${r.won ? '' : ' (thua)'} | ${_sourceText(r.mainSource, config)} | '
        '${_ok(r.won && r.coreHp >= t.minWinHp)} |');
  }
  b.writeln();
  b.writeln('### Bước 3–4 · Mang đội hình sang map khác (kém: thua hoặc mất thêm ≥ ${t.transferExtraLoss} máu, nguồn khớp lý do ghi sẵn)');
  b.writeln();
  b.writeln('| Từ → sang | Lõi còn (tốt nhất ở map đích) | Nguồn mất máu | Lý do ghi sẵn | Kém hơn | Khớp lý do |');
  b.writeln('|---|---|---|---|---|---|');
  for (final row in report.transfers) {
    final e = row.expectation;
    final expected = e == null ? 'chưa ghi' : 'cánh ${e.lane.code}${e.wave == null ? '' : ', đợt ${e.wave}'}';
    b.writeln('| ${row.from.name} → ${row.to.name} | ${row.result.coreHp}${row.result.won ? '' : ' (thua)'} '
        '(${row.bestHp}) | ${_sourceText(row.result.mainSource, config)} | $expected | '
        '${_ok(row.playsWorse)} | ${_ok(row.reasonMatches)} |');
  }
  b.writeln();
  b.writeln('### Bước 5 · Báo trước có giá trị');
  b.writeln();
  b.writeln('| Map | Bot không nhìn báo trước | Cách xây ngẫu nhiên thắng |');
  b.writeln('|---|---|---|');
  for (final row in report.random) {
    final nr = report.noRead[row.map.id]!;
    b.writeln('| ${row.map.name} | ${nr.won ? 'thắng, lõi còn ${nr.coreHp}' : 'thua'} | '
        '${row.wins}/${row.runs} (${(row.winRate * 100).toStringAsFixed(1)}%) |');
  }
  b.writeln();
  b.writeln('- Bot không nhìn báo trước thua ở ${report.noRead.values.where((r) => !r.won).length}/${report.noRead.length} map '
      '(cần ≥ ${t.noReadLossMaps}): ${_ok(report.step5NoRead)}');
  b.writeln('- Cách xây ngẫu nhiên thắng không quá ${(t.randomWinRate * 100).round()}% mỗi map: ${_ok(report.step5Random)}');
  b.writeln();
  b.writeln('**Kết quả chung: ${report.passed ? 'đạt cả 5 bước' : 'chưa đạt'}**');
  return b.toString();
}

/// Nhật ký trận dạng dòng, dùng cho test tất định.
String leakLog(GameResult result) => result.leaks.map((e) => e.toLine()).join('\n');
