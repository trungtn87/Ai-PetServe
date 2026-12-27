part of 'game.dart';

/// Luồng riêng cho bản đồ, loại súng, thứ tự phát, quái chính và mỗi đợt.
/// Chỉ dùng bản chép tiến trình của khu trong suốt các lần thử.
class Area {
  factory Area(int seed, Progress progress) => Area.fromSnapshot(
    seed,
    Progress.decode(progress.encode(includeLevels: false), battleCopy: true),
  );

  Area.fromSnapshot(
    this.seed,
    Progress snapshot, {
    this.region = 1,
    this.boss = false,
    List<TowerType>? weapons,
    double? strength,
  }) : _progress = snapshot,
       kinds = List.unmodifiable(
         weapons ?? _draw(seed, snapshot.opened.toList()),
       ) {
    if (strength != null) {
      power = strength;
    } else {
      final probe = _probe();
      _positions = probe.positions;
      power =
          kinds
              .map((t) => probe.preview(seats.first, t).factor)
              .reduce((a, b) => a + b) /
          kinds.length;
    }
  }

  // Xem hình thu nhỏ trên bản đồ không cần dựng trận để tìm ô đặt tháp.
  Game _probe() => Game._area(
    this,
    Scenario(const [], 0, const {}, lanes: lanes, layout: layout),
    seed,
    false,
  );

  final int seed, region;
  final Progress _progress;
  final List<TowerType> kinds;
  late final double power;
  List<int>? _positions;
  List<int> get seats => _positions ??= _probe().positions;
  late final loadout = Loadout(towers: kinds, skills: const []);
  final bool boss;
  bool bossAt(int wave) => boss && wave % 6 == 0;
  BossKind get bossKind => BossKind.at(region);
  late final weather = region == 1
      ? Weather.clear
      : Weather.values[max(0, SeededRng(seed ^ 0x44).nextInt(8) - 3)];
  late final mutations = region < 3
      ? const <Mutation>[]
      : (() {
          final pool = [...Mutation.values];
          SeededRng(seed ^ 0x66).shuffle(pool);
          return pool.take(region < 6 ? 1 : 2).toList();
        })();
  late final layout = boss
      ? MapLayout.values[SeededRng(seed ^ 0x11)
            .nextInt(MapLayout.values.length)]
      : MapLayout.straight;
  BattleMap get map => lanes ?? layout;
  late final paths =
      lanes?.lanes ??
      [
        for (var c = 1; c <= columns; c++)
          [
            for (var r = 1; r < wallRow; r++)
              if (!layout.rock(c, r)) (column: c, row: r),
          ],
      ];
  late final roadCells = lanes?.cells ?? paths.expand((l) => l).toSet();
  late final lanes = boss
      ? null
      : LaneMap.draw(60 + SeededRng(seed ^ 0x11).nextInt(9973), gates: 4);
  late final lead = const [
    RobotType.runner,
    RobotType.swarm,
    RobotType.flying,
    RobotType.heavy,
    RobotType.soldier,
  ][SeededRng(seed ^ 0x55).nextInt(5)];

  static const support = {TowerType.ice, TowerType.seer};
  static const air = {
    TowerType.gun,
    TowerType.beam,
    TowerType.coil,
    TowerType.antiAir,
    TowerType.spore,
  };
  static const splashTypes = {
    TowerType.cannon,
    TowerType.mortar,
    TowerType.coil,
    TowerType.jar,
    TowerType.swamp,
    TowerType.spore,
  };
  static const main = {
    TowerType.gun,
    TowerType.beam,
    TowerType.coil,
    TowerType.cannon,
    TowerType.mortar,
    TowerType.jar,
    TowerType.spore,
  };

  static int _quality(List<TowerType> bag) {
    if (bag.where(main.contains).length < 3) return 0;
    if (bag.where(air.contains).length < 2) return 1;
    if (!bag.any(splashTypes.contains)) return 2;
    return bag.where(support.contains).length > 1 ? 3 : 4;
  }

  static List<TowerType> _draw(int seed, List<TowerType> open) {
    if (open.length <= 5) return open;
    final rng = SeededRng(seed ^ 0x77);
    for (var i = 0; i < 32; i++) {
      rng.shuffle(open);
      final bag = open.take(5).toList();
      if (_quality(bag) == 4) return bag;
    }
    // Duyệt tối đa C(13,5) bộ trước khi nới điều kiện cuối cùng.
    var best = <TowerType>[], score = -1;
    final pick = <TowerType>[];
    void visit(int from) {
      if (pick.length == 5) {
        final q = _quality(pick);
        if (q > score) {
          best = [...pick];
          score = q;
        }
        return;
      }
      for (var i = from; i <= open.length - 5 + pick.length && score < 4; i++) {
        pick.add(open[i]);
        visit(i + 1);
        pick.removeLast();
      }
    }

    visit(0);
    return best;
  }

  late final _dealer = SeededRng(seed ^ 0x99);
  final _deck = <TowerType>[];
  TowerType card(int index) {
    while (_deck.length <= index) {
      final bag = [
        for (final t in kinds) ...[t, if (!support.contains(t)) t],
      ];
      _dealer.shuffle(bag);
      if (_deck.isEmpty) {
        // Ưu tiên hai súng chính, trong đó có súng phòng không nếu có.
        final choices = bag.toSet().where((t) => !support.contains(t)).toList();
        final head = <TowerType>[];
        void take(bool Function(TowerType) test) {
          final t = choices.where(test).firstOrNull;
          if (t == null || head.length >= 3) return;
          choices.remove(t);
          head.add(t);
          bag.remove(t);
        }

        take((t) => main.contains(t) && air.contains(t));
        while (head.length < 2 && choices.any(main.contains)) {
          take(main.contains);
        }
        if (!head.any(air.contains)) take(air.contains);
        while (head.length < 3 && choices.isNotEmpty) {
          take((_) => true);
        }
        // Nếu chỉ mở Liên thanh, Đại bác và Băng, bắt buộc dùng cả Băng.
        if (head.length < 3) {
          choices.addAll(bag.where(support.contains));
          while (head.length < 3 && choices.isNotEmpty) {
            take((_) => true);
          }
        }
        _dealer.shuffle(head);
        _deck.addAll(head);
      }
      _deck.addAll(bag);
    }
    return _deck[index];
  }

  static int _cost(RobotType t) => switch (t) {
    RobotType.swarm => 150,
    RobotType.heavy => 480,
    RobotType.nest => 320,
    RobotType.worm => 520,
    RobotType.larva => 90,
    RobotType.runner => 50,
    RobotType.flying || RobotType.moth => 75,
    _ => t.hp,
  };

  static const _first = {
    RobotType.soldier: 1,
    RobotType.runner: 1,
    RobotType.swarm: 2,
    RobotType.flying: 4,
    RobotType.heavy: 5,
    RobotType.breaker: 6,
    RobotType.engineer: 7,
    RobotType.digger: 7,
    RobotType.shielder: 7,
    RobotType.moth: 8,
    RobotType.larva: 8,
    RobotType.worm: 9,
    RobotType.nest: 9,
  };
  final _waves = <int, List<Spawn>>{};
  List<Spawn> spawns(int wave) =>
      _waves.putIfAbsent(wave, () => List.unmodifiable(_spawn(wave)));

  Iterable<Spawn> _spawn(int wave) sync* {
    final rng = SeededRng(seed ^ (wave * 7919) ^ 0x5e1);
    final age = wave + (region >= 5 ? 2 : 0);
    final cast = _first.keys.where((t) => _first[t]! <= age).toList();
    if (mutations.contains(Mutation.shield)) cast.remove(RobotType.shielder);
    rng.shuffle(cast);
    if (wave.isOdd && age >= (lead == RobotType.heavy ? 3 : _first[lead]!)) {
      cast.remove(lead);
      cast.insert(0, lead);
    }
    final size = min(3, wave + 1);
    final budget =
        (1500 + 200 * wave - (wave <= 2 ? 150 : 0)) ~/ (bossAt(wave) ? 2 : 1);
    const span = 16 * hz;
    for (final (i, type) in cast.take(size).indexed) {
      final share = budget ~/ (i == 0 ? 2 : 2 * (size - 1));
      var count = max(1, share ~/ Area._cost(type));
      if (type.flies && wave < 9) count = max(2, count * (wave + 1) ~/ 10);
      if (type == RobotType.nest) count = 1;
      if (type == RobotType.worm) count = min(count, 2);
      final first = 1 + rng.nextInt(columns), start = i * span ~/ 6;
      final cluster = type == RobotType.swarm ? 10 : 1;
      // Game._schedule gán nhóm trước khi xếp theo thời gian.
      for (var k = 0; k < count; k++) {
        final column = k.isEven ? first : 1 + rng.nextInt(columns);
        final tick = start + (span - start - 4 * (cluster - 1)) * k ~/ count;
        for (var j = 0; j < cluster; j++) {
          yield (tick: tick + j * 4, column: column, type: type);
        }
      }
    }
  }

  int health(int wave) {
    final n = wave - 1;
    return ((boss ? 59 : 65) *
            power *
            (1 + .5 * n + .05 * n * n) *
            (boss ? 1 : 1.6) *
            seats.length /
            6)
        .round();
  }

  Scenario _turn(int wave, int count) => Scenario(
    [
      [
        for (var i = 0; i < count; i++)
          for (final s in spawns(wave + i))
            (tick: s.tick + 6 * hz * i, column: s.column, type: s.type),
      ],
    ],
    0,
    const {},
    name: 'Khu',
    lanes: lanes,
    layout: layout,
    weather: weather,
    boss: bossAt(wave),
    bossKind: bossKind,
    bossHp: 50,
    hpPercent: health(wave),
  );
}

class AreaScore {
  double above = 0, below = 0;
  int wall = 0;
  int get total => (above + below).round() + wall;

  void kill(Robot r, double multiplier) {
    if (r is BossPart) {
      if (r.core) below += 1200 * multiplier;
      return;
    }
    if (r.child || r.summoned || r.touched && r.type == RobotType.breaker) {
      return;
    }
    final points =
        Area._cost(r.type) *
        multiplier /
        switch (r.type) {
          RobotType.swarm => 60,
          RobotType.worm => 30,
          _ => 6,
        };
    if (r.row <= 7) {
      above += 2 * points;
    } else {
      below += points;
    }
  }

  void clear(int wave, int count, double fraction) {
    for (var w = wave; w < wave + count; w++) {
      wall += (30 * w * fraction * (count > 1 ? 1.5 : 1)).round();
    }
  }
}

enum AreaAction { place, swap, upgrade, fuse }

/// Tháp sẽ ở ô đích và cấp của nó sau khi thả.
typedef AreaDrop = ({AreaAction action, Tower tower, int level});

/// Bàn đang xếp là một trận ở pha chuẩn bị. Khi bấm Đánh dựng lại theo
/// thứ tự ô cố định, kể cả khi hai người kéo theo thứ tự khác nhau.
class AreaRun {
  AreaRun(this.area, {this.effects = false}) {
    board = AreaGame._(this, 1);
    _deal(area.boss ? 6 : 4);
  }
  final Area area;
  final bool effects;
  final score = AreaScore();
  // Khi đổi chỗ với tháp trên sân, khay giữ cả cấp, module và quà.
  final tray = <Tower>[];
  late AreaGame board;
  int wave = 1, chips = 0, _dealt = 0, ticks = 0;
  bool done = false;
  bool get arranging => !done && board.phase == Phase.prepare;
  bool get ready => arranging && tray.length <= 3;
  TowerType get next => area.card(_dealt);
  void _deal(int count) {
    for (var i = 0; i < count; i++) {
      tray.add(board.preview(area.seats.first, area.card(_dealt++)));
    }
  }

  bool discard(int index) {
    if (!arranging || index < 0 || index >= tray.length) return false;
    tray.removeAt(index);
    return true;
  }

  bool canCombine(Tower keep, Tower add) =>
      board._pairReady(keep, add) &&
      board.towers.contains(keep) &&
      (tray.contains(add) || board.towers.contains(add));

  AreaDrop planDrop(Tower add, Tower? keep, {bool swap = false}) {
    if (keep != null && keep != add && !swap) {
      if (canCombine(keep, add)) {
        return (action: AreaAction.fuse, tower: keep, level: keep.battleLevel);
      }
      if (keep.type == add.type &&
          !keep.paired &&
          !add.paired &&
          keep.battleLevel < 3 &&
          add.battleLevel < 3) {
        return (
          action: AreaAction.upgrade,
          tower: keep,
          level: min(3, keep.battleLevel + add.battleLevel),
        );
      }
    }
    return (
      action: keep == null || keep == add ? AreaAction.place : AreaAction.swap,
      tower: add,
      level: add.battleLevel,
    );
  }

  bool put(int index, int slot, {bool swap = false}) {
    if (!arranging ||
        !area.seats.contains(slot) ||
        index < 0 ||
        index >= tray.length) {
      return false;
    }
    final add = tray[index], keep = board.at(slot);
    final drop = planDrop(add, keep, swap: swap);
    if (drop.action == AreaAction.fuse) {
      board._merge(drop.tower, add);
      board._reward(drop.tower);
      tray.removeAt(index);
      return true;
    }
    if (drop.action == AreaAction.upgrade) {
      board._raise(drop.tower, to: drop.level);
      tray.removeAt(index);
      return true;
    }
    if (keep == null) {
      tray.removeAt(index);
    } else {
      tray[index] = keep;
      board.towers.remove(keep);
    }
    add.slot = slot;
    add.gift?.slot = slot;
    if (add.type == TowerType.gun) add.priority = Priority.danger;
    board.towers.add(add);
    return true;
  }

  bool upgrade(int slot) {
    final t = board.at(slot);
    if (!arranging || t == null || chips == 0 || t.battleLevel >= 3) {
      return false;
    }
    board._raise(t);
    chips--;
    return true;
  }

  bool move(int from, int to, {bool swap = false}) {
    final add = board.at(from), keep = board.at(to);
    if (!arranging || from == to || add == null || !area.seats.contains(to)) {
      return false;
    }
    final drop = planDrop(add, keep, swap: swap);
    if (drop.action == AreaAction.fuse) return board.fuse(to, from);
    if (drop.action == AreaAction.upgrade) {
      board.towers.remove(add);
      board._raise(drop.tower, to: drop.level);
      return true;
    }
    add.slot = to;
    add.gift?.slot = to;
    keep?.slot = from;
    keep?.gift?.slot = from;
    return true;
  }

  bool equip(int slot, Module module) =>
      arranging && board.switchModule(slot, module);

  bool canGroup(int count) =>
      count >= 1 &&
      count <= 3 &&
      (count == 1 || !List.generate(count, (i) => wave + i).any(area.bossAt));

  bool begin([int count = 1]) {
    if (!ready || !canGroup(count)) return false;
    board = AreaGame._(this, count, board);
    return board.start();
  }

  void step() {
    if (done || !board.fighting) return;
    board.step();
    ticks++;
    if (!board.over) return;
    if (board.phase == Phase.lost) {
      done = true;
      return;
    }
    final count = board.count;
    score.clear(wave, count, board.fraction);
    wave += count;
    chips += count;
    _deal(count);
    board = AreaGame._(this, 1, board);
  }

  void stop() {
    done = true;
  }
}

class AreaGame extends Game {
  AreaGame._(this.run, this.count, [AreaGame? previous])
    : super._area(
        run.area,
        run.area._turn(run.wave, count),
        (run.area.seed ^ run.wave * 2654435) & 0x7fffffff,
        run.effects,
      ) {
    energy = 0;
    if (previous == null) return;
    _gates.setAll(0, previous._gates);
    for (final slot in positions) {
      final old = previous.at(slot);
      if (old == null) continue;
      final t = _place(slot, old.type, old.battleLevel, old.module);
      if (old.absorbed case final type?) {
        _attach(t, preview(slot, type)..battleLevel = 3);
      }
    }
  }

  /// Không dời tháp thật hay ghi vào danh sách module lúc người chơi còn kéo.
  Tower previewDrop(AreaDrop drop, int slot) {
    final t = drop.tower;
    if (drop.action == AreaAction.fuse) return t;
    final module = drop.level == 3
        ? t.module ?? progress.preferredModule(t.type)
        : null;
    return preview(slot, t.type)
      ..level = t.level
      ..ammo = t.ammo
      ..apex = t.apex
      ..battleLevel = drop.level
      ..module = module
      ..rank = progress.modules[module?.name] ?? 0;
  }

  Iterable<Cell> coverage(Tower tower) => run.area.roadCells.where(
    (c) =>
        c.column >= tower.left &&
        c.column <= tower.right &&
        c.row >= tower.top &&
        c.row <= tower.bottom,
  );

  final AreaRun run;
  final int count;
  @override
  double get income => 0;
  @override
  bool get surgeOpen => false;
  @override
  bool get _fusionPhase => run.arranging;
  @override
  bool get _unstoppable => tick >= 180 * hz;
  double get fraction =>
      _gates.fold<int>(0, (sum, g) => sum + max(0, g)) / (maxWall * hz);

  Tower _place(int slot, TowerType type, int rank, [Module? module]) {
    final t = preview(slot, type)..battleLevel = rank;
    if (type == TowerType.gun) t.priority = Priority.danger;
    towers.add(t);
    history.add(t);
    if (rank == 3) _autoEquip(t, module);
    return t;
  }

  void _raise(Tower t, {int? to}) {
    t.battleLevel = to ?? t.battleLevel + 1;
    if (t.battleLevel == 3) _autoEquip(t, null);
  }

  void _autoEquip(Tower t, Module? choice) {
    final m = choice ?? progress.preferredModule(t.type);
    if (m != null) _equip(t, m);
  }

  @override
  bool issue(Order order, [int column = 0, int argument = 0, int? target]) {
    if (!run.arranging ||
        order == Order.start && !run.ready ||
        !const {Order.start, Order.fuse, Order.switchModule}.contains(order)) {
      return false;
    }
    if (!super.issue(order, column, argument, target)) return false;
    if (order == Order.switchModule) at(column)!.offline = 0;
    if (order == Order.fuse) _reward(at(column)!);
    return true;
  }

  void _reward(Tower keep) {
    keep.offline = 0;
    run.chips += 2;
  }

  void _scoreFallen() {
    for (final r in robots) {
      if (r.hp <= 0) run.score.kill(r, count > 1 ? 1.5 : 1);
    }
  }

  @override
  void _resolveDefeats() {
    _scoreFallen();
    super._resolveDefeats();
  }

  @override
  void step() {
    if (!fighting) return;
    super.step();
    // Game kết thúc ngay khi vỡ cổng, trước bước thu quái chết do độc.
    if (phase == Phase.lost) _scoreFallen();
    if (_unstoppable) {
      // Xóa cả dấu hiệu khống chế vừa gắn cuối nhịp để hình và luật khớp nhau.
      for (final r in robots) {
        r.bound = r.frozen = r.slowLeft = r.smokeTicks = r.frostTicks = r.mud =
            0;
        r.slowed = false;
      }
    }
    if (fighting && tick >= 300 * hz) {
      _gates[0] = 0;
      phase = Phase.lost;
    }
  }
}

/// Điểm chụp trước lượt. Lưu đơn vị máu nội bộ, không làm tròn theo thanh tường.
extension AreaCheckpoint on AreaRun {
  Map<String, dynamic> checkpoint() {
    if (done || board.fighting && board.tick != 0) {
      throw StateError('Chỉ lưu đầu lượt');
    }
    List<int> gun(Tower t) => [
      t.type.index,
      t.battleLevel,
      t.module?.index ?? -1,
      t.absorbed?.index ?? -1,
    ];
    // Súng vừa phát chưa xếp nằm ngoài ba chỗ dành lại của khay.
    final extra = max(0, tray.length - 3);
    if (extra > 3 || board.fighting && extra > 0) {
      throw StateError('Khay quá đầy');
    }
    return {
      'wave': wave,
      'chips': chips,
      'ticks': ticks,
      'score': [score.above, score.below, score.wall],
      'gates': [...board._gates],
      'field': [
        for (final t in board.towers) [t.slot, ...gun(t)],
      ],
      'tray': tray.take(3).map(gun).toList(),
      if (extra > 0) 'deal': tray.skip(3).map(gun).toList(),
      if (board.fighting) 'fight': board.count,
    };
  }

  static AreaRun restore(
    Area area,
    Map<String, dynamic> state, {
    bool effects = false,
  }) {
    void check(bool valid) {
      if (!valid) throw const FormatException('Ván khu không hợp lệ');
    }

    final r = AreaRun(area, effects: effects);
    final g = r.board;
    r.wave = state['wave'] as int;
    r.chips = state['chips'] as int;
    r.ticks = state['ticks'] as int;
    check(r.wave >= 1 && r.wave <= 100000 && r.chips >= 0 && r.ticks >= 0);
    r._dealt = (area.boss ? 6 : 4) + r.wave - 1;
    final raw = state['score'] as List;
    check(
      raw.length == 3 && raw.every((x) => x is num && x.isFinite && x >= 0),
    );
    r.score
      ..above = (raw[0] as num).toDouble()
      ..below = (raw[1] as num).toDouble()
      ..wall = raw[2] as int;
    final gates = (state['gates'] as List).cast<int>();
    check(gates.length == g.gateMax.length);
    for (final (i, hp) in gates.indexed) {
      check(hp > 0 && hp <= g.gateMax[i]);
      g._gates[i] = hp;
    }
    Tower read(List row, int slot) {
      check(row.length == 4);
      final type = TowerType.values[row[0] as int], level = row[1] as int;
      check(area.kinds.contains(type) && level >= 1 && level <= 3);
      final m = row[2] == -1 ? null : Module.values[row[2] as int];
      check(
        m == null ||
            level == 3 &&
                m.owner == type &&
                (g.progress.modules[m.name] ?? 0) > 0,
      );
      final t = g.preview(slot, type)..battleLevel = level;
      if (type == TowerType.gun) t.priority = Priority.danger;
      if (level == 3) g._autoEquip(t, m);
      if (row[3] != -1) {
        final gift = TowerType.values[row[3] as int];
        check(level == 3 && area.kinds.contains(gift));
        g._attach(t, g.preview(slot, gift)..battleLevel = 3);
      }
      return t;
    }

    for (final row in (state['field'] as List).cast<List>()) {
      final slot = row.first as int;
      check(g.positions.contains(slot) && g.at(slot) == null);
      final t = read(row.sublist(1), slot);
      g.towers.add(t);
      g.history.add(t);
    }
    final held = state['tray'] as List,
        deal = state['deal'] as List? ?? const [];
    check(
      held.length <= 3 &&
          deal.length <= 3 &&
          (deal.isEmpty || held.length == 3 && !state.containsKey('fight')),
    );
    r.tray.clear();
    for (final row in [...held, ...deal]) {
      r.tray.add(read(row as List, area.seats.first));
    }
    if (state.containsKey('fight')) check(r.begin(state['fight'] as int));
    return r;
  }
}
