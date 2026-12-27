import 'dart:isolate';
import 'dart:math';

import 'config.dart';
import 'game.dart';
import 'progress.dart';
import 'rng.dart';

enum AreaStyle { careful, slip, fill, random }

/// Một dự đoán về sức bắn, không dùng để tính sát thương trong trận.
typedef _Gun = ({TowerType type, int rank, TowerType? gift});
typedef _Field = Map<int, _Gun>;
typedef _Choice = (TowerType, int);

class AreaBot {
  AreaBot(this.area);
  final Area area;
  int bossTurns = 0, slow = 0, expired = 0;
  final _ranges = <(int, TowerType), List<double>>{};
  late final _probe = AreaRun(area).board;
  late final _power = {
    for (final t in area.kinds) t: _probe.preview(area.seats.first, t).factor,
  };
  static const _weight = {
    TowerType.gun: 40,
    TowerType.cannon: 55,
    TowerType.antiAir: 22,
    TowerType.beam: 50,
    TowerType.coil: 48,
    TowerType.mortar: 75,
    TowerType.spore: 34,
    TowerType.vine: 18,
    TowerType.swamp: 40,
    TowerType.seer: 34,
    TowerType.jar: 50,
    TowerType.kennel: 36,
    TowerType.ice: 30,
  };

  List<double> _range(int slot, TowerType type) => _ranges.putIfAbsent(
    (slot, type),
    () {
      final t = _probe.preview(slot, type);
      bool hit(Cell c) =>
          c.column >= t.left &&
          c.column <= t.right &&
          c.row >= t.top &&
          c.row <= t.bottom;
      if (area.boss) {
        return [
          for (final lane in area.paths) lane.where(hit).length.toDouble(),
          for (int c = 1; c <= columns; c++)
            if (type.hitsAir && c >= t.left && c <= t.right)
              (min(13, t.bottom) - t.top + 1) *
                  (type == TowerType.antiAir ? 3.0 : 1.0)
            else
              0.0,
        ];
      }
      final map = area.map;
      var flight = 0.0;
      if (type.hitsAir) {
        for (var c = max(1, t.left); c <= min(columns, t.right); c++) {
          if (map.gates.any((g) => (g.left - c).abs() <= 1)) {
            flight +=
                max(0, min(13, t.bottom) - t.top + 1) / (3 * map.gates.length);
          }
        }
      }
      return [
        for (final lane in area.paths) lane.where(hit).length.toDouble(),
        flight * (type == TowerType.antiAir ? 3 : 1),
      ];
    },
  );

  // Trên bàn rộng, quái bay đi thẳng ở mọi cột. Tính riêng hỏa lực
  // phòng không theo cột thay vì giả định quái bay về đầu trái của cổng.
  final _ground = List.filled(columns, 0.0), _air = List.filled(columns, 0.0);
  void _forecast(int wave) {
    _ground.fillRange(0, columns, 1);
    _air.fillRange(0, columns, .12);
    for (final s in area.spawns(wave)) {
      final i = s.column - 1;
      if (s.type.flies) {
        _air[i] += 2;
      } else {
        _ground[i] += s.type == RobotType.swarm ? .06 : .6;
      }
    }
    if (area.bossAt(wave)) {
      _ground[3] += 12;
      _ground[2] += 4;
      _ground[4] += 4;
    }
  }

  double _value(_Field field) {
    final n = area.paths.length;
    final lanes = List.filled(area.boss ? n * 2 : n + 1, 0.0);
    final support = <TowerType>{};
    for (final e in field.entries) {
      final g = e.value, t = g.type;
      var damage = _weight[t]! * _power[t]! * const [0, 1, 1.25, 1.75][g.rank];
      if (g.gift == t) {
        damage *= 1.7;
      } else if (g.gift case final gift?) {
        damage += _weight[gift]! * _power[gift]! * 1.25;
      }
      if (Area.support.contains(t) && !support.add(t)) damage *= .35;
      final reach = _range(e.key, t);
      for (var i = 0; i < lanes.length; i++) {
        lanes[i] += reach[i] * damage;
      }
    }
    if (area.boss) {
      double result = 0;
      for (int i = 0; i < n; i++) {
        result +=
            _ground[i] * log(1 + lanes[i]) + _air[i] * log(1 + lanes[n + i]);
      }
      return result / n;
    }
    var total = .22 * log(1 + lanes.last);
    for (var i = 0; i < n; i++) {
      total += log(1 + lanes[i]) / n;
    }
    return total;
  }

  _Field _field(AreaRun run) => {
    for (final t in run.board.towers)
      t.slot: (type: t.type, rank: t.battleLevel, gift: t.absorbed),
  };
  _Gun _raise(_Gun? before, TowerType t) =>
      (type: t, rank: (before?.rank ?? 0) + 1, gift: null);
  List<_Choice> _options(_Field f, Iterable<TowerType> tray) => [
    for (final type in tray.toSet())
      for (final slot in area.seats)
        if (f[slot] == null || f[slot]!.type == type && f[slot]!.rank < 3)
          (type, slot),
  ];

  T _best<T>(Iterable<T> options, double Function(T) value) {
    var best = options.first, high = double.negativeInfinity;
    for (final choice in options) {
      final score = value(choice);
      if (score > high) {
        high = score;
        best = choice;
      }
    }
    return best;
  }

  _Choice _place(_Field field, List<_Choice> options) =>
      _best(options, (choice) {
        final (type, slot) = choice;
        return _value({...field, slot: _raise(field[slot], type)});
      });

  List<(int, int)> _pairs(AreaRun run) => [
    for (final keep in run.board.towers)
      for (final add in run.board.towers)
        if (run.board.canFuse(keep, add)) (keep.slot, add.slot),
  ];

  // So cả hai chiều, tính thêm súng còn trong khay và súng sắp phát.
  void _join(AreaRun run, AreaStyle style, SeededRng rng) {
    if (style != AreaStyle.random &&
        run.board.towers.length < area.seats.length) {
      return;
    }
    final pairs = _pairs(run);
    if (pairs.isEmpty) return;
    if (style == AreaStyle.fill || style == AreaStyle.random) {
      if (style == AreaStyle.random && rng.nextInt(2) == 0) return;
      final (keep, add) = style == AreaStyle.fill
          ? pairs.first
          : pairs[rng.nextInt(pairs.length)];
      run.board.fuse(keep, add);
      return;
    }
    double filled(_Field f) {
      for (final type in [...run.tray.map((t) => t.type), run.next].take(2)) {
        final opts = _options(f, [type]);
        if (opts.isEmpty) continue;
        final slot = _place(f, opts).$2;
        f[slot] = _raise(f[slot], type);
      }
      return _value(f);
    }

    final field = _field(run);
    var high = filled({...field});
    (int, int)? pick;
    for (final (keep, add) in pairs) {
      final joined = {
        ...field,
        keep: (type: field[keep]!.type, rank: 3, gift: field[add]!.type),
      }..remove(add);
      final gain = filled(joined);
      if (gain > high) {
        high = gain;
        pick = (keep, add);
      }
    }
    if (pick != null) run.board.fuse(pick.$1, pick.$2);
  }

  void _arrange(AreaRun run) {
    for (var pass = 0; pass < 3; pass++) {
      final f = _field(run);
      var high = _value(f);
      (int, int)? pick;
      for (final a in f.keys) {
        for (final b in area.seats) {
          if (a == b || b < a && f.containsKey(b)) continue;
          final other = {...f}..remove(a);
          if (f.containsKey(b)) other[a] = f[b]!;
          other[b] = f[a]!;
          final v = _value(other);
          if (v > high + 1e-6) {
            high = v;
            pick = (a, b);
          }
        }
      }
      if (pick == null) return;
      run.move(pick.$1, pick.$2, swap: true);
    }
  }

  void plan(AreaRun run, AreaStyle style, SeededRng rng, {bool fusion = true}) {
    if (area.boss) _forecast(run.wave);
    bool mistake() =>
        style == AreaStyle.random ||
        style == AreaStyle.slip && rng.nextInt(3) == 0;
    void place() {
      while (run.tray.isNotEmpty) {
        final field = _field(run);
        final opts = _options(field, run.tray.map((t) => t.type));
        if (opts.isEmpty) return;
        final (type, slot) = switch (style) {
          AreaStyle.fill => opts.firstWhere(
            (o) => field[o.$2] == null,
            orElse: () => opts.first,
          ),
          _ when mistake() => opts[rng.nextInt(opts.length)],
          _ => _place(field, opts),
        };
        run.put(run.tray.indexWhere((t) => t.type == type), slot);
      }
    }

    if (fusion) _join(run, style, rng);
    place();
    while (run.chips > 0) {
      final f = _field(run);
      final slots = f.keys.where((s) => f[s]!.rank < 3).toList();
      if (slots.isEmpty) break;
      final slot = mistake()
          ? slots[rng.nextInt(slots.length)]
          : _best(slots, (s) {
              if (style == AreaStyle.fill) return f[s]!.rank.toDouble();
              return _value({...f, s: _raise(f[s], f[s]!.type)}) +
                  (f[s]!.rank == 2 ? .02 : 0.0);
            });
      run.upgrade(slot);
    }
    if (fusion) {
      _join(run, style, rng);
      if (style != AreaStyle.fill && style != AreaStyle.random) place();
    }
    while (run.tray.length > 3) {
      run.discard(0);
    }
    if (style == AreaStyle.careful) _arrange(run);
  }

  AreaRun play(AreaStyle style, int seed, {bool fusion = true}) {
    final run = AreaRun(area), rng = SeededRng(seed);
    while (!run.done) {
      plan(run, style, rng, fusion: fusion);
      if (!run.begin()) throw StateError('Chưa xếp xong');
      final turn = run.board;
      while (!run.done && !run.arranging) {
        run.step();
      }
      if (turn.scenario.boss) {
        bossTurns++;
        if (turn.tick >= 180 * hz) slow++;
        if (turn.tick >= 300 * hz) expired++;
      }
    }
    return run;
  }
}

class AreaMarks {
  const AreaMarks(
    this.seed,
    this.silver,
    this.fill,
    this.cleared,
    this.attempts, {
    this.region = 1,
    this.boss = false,
  });
  final int seed, silver, fill, cleared, attempts, region;
  final bool boss;
  int get pass =>
      (silver * (boss ? 55 : min(75, 65 + 3 * (region - 1))) / 100).round();
  int get gold => (silver * 1.2).round();
}

AreaMarks rateArea(
  int seed,
  String snapshot, {
  int region = 1,
  bool boss = false,
}) {
  final p = Progress.decode(snapshot);
  final reroll = SeededRng(seed ^ 0x7aa1);
  AreaMarks? best;
  for (var i = 1; i <= 8; i++) {
    final bot = AreaBot(Area.fromSnapshot(seed, p, region: region, boss: boss));
    var winner = bot.play(AreaStyle.careful, 1);
    for (var j = 0; j < 5; j++) {
      final trial = bot.play(AreaStyle.slip, 900 + j);
      if (trial.score.total > winner.score.total) winner = trial;
    }
    final cleared = winner.wave - 1;
    if (best == null || cleared > best.cleared) {
      final fill = [
        for (var k = 0; k < 3; k++)
          bot.play(AreaStyle.fill, 100 + k).score.total,
      ]..sort();
      best = AreaMarks(
        seed,
        winner.score.total,
        fill[1],
        cleared,
        i,
        region: region,
        boss: boss,
      );
    }
    if (cleared >= 8) return best;
    seed = reroll.nextInt(0x7fffffff);
  }
  return AreaMarks(
    best!.seed,
    best.silver,
    best.fill,
    best.cleared,
    8,
    region: region,
    boss: boss,
  );
}

// Xếp hàng cả khi thoát rồi vào lại lúc isolate trước chưa xong.
Future<void> _queue = Future.value();
Future<AreaMarks> rateInBackground(
  int seed,
  Progress progress, {
  int region = 1,
  bool boss = false,
}) {
  final snapshot = progress.encode(includeLevels: false);
  final task = _queue.then((_) => _isolate(seed, snapshot, region, boss));
  _queue = task.then<void>((_) {}, onError: (Object _) {});
  return task;
}

Future<AreaMarks> _isolate(int seed, String snapshot, int region, bool boss) =>
    Isolate.run(() => rateArea(seed, snapshot, region: region, boss: boss));
