part of 'game.dart';

/// Chế độ Sinh tồn. Mỗi đợt là một trận một đợt, mang theo tháp, năng lượng,
/// máu tường và thẻ của ván. Nhờ vậy lưu ở đầu đợt là chơi tiếp được đúng chỗ.
enum Rarity {
  common('Thường'),
  rare('Hiếm'),
  epic('Cực hiếm');

  const Rarity(this.label);
  final String label;
}

/// Bốn bộ thẻ. Gom đủ 3 thẻ rồi 6 thẻ của một bộ thì có sức riêng.
enum CardSet {
  fire(
    'Hỏa lực',
    'Mọi tháp +50% sát thương',
    'Cứ 10 giây có 5 giây bắn gấp đôi',
  ),
  sky('Thiên tai', 'Thiên tai ra nhanh hơn 25%', 'Thiên tai mạnh thêm 30%'),
  wall(
    'Thành trì',
    'Tường tự hồi 0,4% mỗi giây',
    'Tường dưới nửa thì đẩy lùi cả bầy, mỗi đợt một lần',
  ),
  supply(
    'Hậu cần',
    'Quá tải rẻ một nửa, thêm 5 năng lượng mỗi giây',
    'Mọi tháp +60%, mỗi đợt có một Siêu tháp',
  );

  const CardSet(this.label, this.first, this.second);
  final String label, first, second;
  static const steps = [3, 6];
}

enum SiegeCard {
  power(
    'Nạp đạn nóng',
    'Mọi tháp +15% sát thương',
    Rarity.common,
    CardSet.fire,
  ),
  speed(
    'Quay nòng nhanh',
    'Mọi tháp bắn nhanh hơn 10%',
    Rarity.common,
    CardSet.fire,
  ),
  mend('Vá tường', 'Hồi 35% máu tường', Rarity.common, CardSet.wall),
  charge(
    'Pin dự phòng',
    'Nhận ngay 120 năng lượng',
    Rarity.common,
    CardSet.supply,
  ),
  plate('Thép dày', 'Máu tường tối đa +15%', Rarity.common, CardSet.wall),
  dynamo(
    'Máy phát',
    'Thêm 1 năng lượng mỗi giây',
    Rarity.common,
    CardSet.supply,
  ),
  scope('Kính ngắm', 'Tháp bắn xa thêm nửa ô', Rarity.common, CardSet.fire, 4),
  drill(
    'Đầu đạn thép',
    'Đạn xuyên thêm 4 giáp',
    Rarity.common,
    CardSet.fire,
    4,
  ),
  cheap('Kho pin', 'Quá tải rẻ hơn 25%', Rarity.common, CardSet.supply, 2),
  barrel(
    'Súng liên thanh',
    'Súng liên thanh bắn thêm 1 mục tiêu',
    Rarity.rare,
    CardSet.fire,
    3,
  ),
  meteor(
    'Mưa sao băng',
    'Mỗi 10 giây rơi 6 quả cầu lửa',
    Rarity.rare,
    CardSet.sky,
    2,
  ),
  thunder(
    'Sấm rền',
    'Mỗi 8 giây sét đánh ba con khỏe nhất',
    Rarity.rare,
    CardSet.sky,
    3,
  ),
  frostfall(
    'Bão tuyết',
    'Mỗi 12 giây mọi quái đứng yên nửa giây',
    Rarity.rare,
    CardSet.sky,
    2,
  ),
  reload(
    'Hồi chiêu nhanh',
    'Kỹ năng hồi nhanh hơn 25%',
    Rarity.rare,
    CardSet.supply,
    3,
  ),
  bounty(
    'Săn thưởng',
    'Hạ quái nhận thêm 50% năng lượng',
    Rarity.rare,
    CardSet.supply,
    3,
  ),
  barrier(
    'Khiên đầu đợt',
    'Mỗi đợt tường có thêm 120 khiên',
    Rarity.rare,
    CardSet.wall,
    4,
  ),
  weld('Hàn tự động', 'Tường hồi 0,3% mỗi giây', Rarity.rare, CardSet.wall, 3),
  hunter('Khắc trùm', 'Đánh trùm mạnh hơn 50%', Rarity.rare, CardSet.fire, 3),
  slick('Sàn trơn', 'Quái chậm hơn 8%', Rarity.rare, CardSet.sky, 4),
  spikes(
    'Tường gai',
    'Quái chạm tường mất 5% máu mỗi giây',
    Rarity.epic,
    CardSet.wall,
    1,
  ),
  master(
    'Nâng cấp thần tốc',
    'Mọi tháp lên 1 cấp trận',
    Rarity.epic,
    CardSet.supply,
  ),
  spare(
    'Lõi dự phòng',
    'Vỡ tường thì dựng lại 40% máu, một lần',
    Rarity.epic,
    CardSet.wall,
    1,
  );

  const SiegeCard(
    this.label,
    this.detail,
    this.rarity,
    this.set, [
    this.most = 1 << 20,
  ]);
  final String label, detail;
  final Rarity rarity;
  final CardSet set;

  /// Số lần chọn nhiều nhất trong một ván.
  final int most;
}

/// Tháp đứng ở ghế nào của bản đồ. Đổi bản đồ thì tháp về đúng thứ tự ghế.
typedef Seated = ({
  int seat,
  TowerType type,
  Fusion? fusion,
  int rank,
  Priority priority,
});

class _SiegeBuffs extends Enhancements {
  _SiegeBuffs(super.p, super.t, this.boss);
  final int boss;
  @override
  int bonus(Robot r) => super.bonus(r) + (r is BossPart ? boss : 0);
}

class SiegeScenario extends Scenario {
  const SiegeScenario(
    super.waves,
    super.restSeconds,
    super.rewards, {
    required super.hpPercent,
    required super.boss,
    required super.layout,
    required super.lanes,
    required super.weather,
    super.step,
    this.pace = 1,
  }) : super(name: 'Sinh tồn');

  /// Quái chậm đi vì thẻ Sàn trơn.
  final double pace;
  @override
  double get speedTenths => super.speedTenths * pace;
}

/// Ván Sinh tồn đang chơi. Chỉ đổi ở ranh giới giữa hai đợt.
class SiegeRun {
  SiegeRun({
    required this.seed,
    required this.loadout,
    this.wave = 1,
    this.wall = 1000,
    this.energy,
    this.kills = 0,
    this.ticks = 0,
    this.spared = false,
    this.choosing = false,
    this.start = 1,
    this.risky = false,
    this.forking = false,
    this.extra = 0,
  });

  /// Bắt đầu ván mới với đội mạnh nhất đang có. Vào thẳng đợt [start] thì có
  /// sẵn năng lượng để xây đủ đội và thẻ của các đợt đã bỏ qua, nghiêng về bộ
  /// [lean].
  factory SiegeRun.fresh(Progress p, int seed, {int start = 1, CardSet? lean}) {
    final run = SiegeRun(seed: seed, loadout: team(p), start: start);
    final rng = SeededRng(seed ^ 0x1ea7);
    while (run.wave < start) {
      run
        ..wave += 1
        ..choosing = true;
      // Cứ ba thẻ thì chắc chắn có một thẻ của bộ đã chọn.
      final own = [
        for (final c in SiegeCard.values)
          // Pin chỉ có tác dụng một lần nên không tính là thẻ có sẵn.
          if (c.set == lean && c != SiegeCard.charge && run.eligible(c)) c,
      ];
      if (run.wave % 3 == 0 && own.isNotEmpty) {
        run
          ..choosing = false
          .._take(own[rng.nextInt(own.length)]);
      } else {
        run.pick(
          run.offer.where((c) => c.set == lean).firstOrNull ?? run.suggested,
        );
      }
    }
    if (start > 1) {
      run
        ..wall = 1000
        ..energy = (run.energy ?? 0) + 1000;
    }
    return run;
  }

  /// Các đợt được vào thẳng: đầu mỗi khu, tới ba phần tư kỷ lục.
  static List<int> starts(int best) => [
    1,
    for (var w = every + 1; w <= best * 3 ~/ 4; w += every) w,
  ];

  final int seed;
  final Loadout loadout;

  /// Đợt sắp đánh hoặc đang đánh, đếm từ 1.
  int wave;

  /// Máu tường còn lại, phần nghìn.
  int wall;
  double? energy;
  int kills, ticks;
  bool spared;

  /// Vừa xong một đợt và chưa chọn thẻ.
  bool choosing;

  /// Đợt bắt đầu ván. Các đợt trước đó được bỏ qua.
  final int start;

  /// Khu này đi đường hiểm: quái trâu hơn, linh kiện gấp rưỡi.
  bool risky;

  /// Vừa hạ trùm và chưa chọn đường sang khu sau.
  bool forking;

  /// Linh kiện thêm của các đợt đi đường hiểm.
  int extra;
  final cards = <SiegeCard>[];
  final towers = <Seated>[];
  final cooldowns = <Skill, int>{};

  int get cleared => wave - 1;
  int get bosses => cleared ~/ every - (start - 1) ~/ every;
  static const every = 5;
  int get zone => zoneAt(wave);
  static int zoneAt(int wave) => (wave - 1) ~/ every;
  static bool bossAt(int wave) => wave % every == 0;

  /// Số bài tương ứng, để trận dùng đúng khu, khắc hệ và chiêu của Nữ chúa.
  static int levelAt(int wave) => (11 + zoneAt(wave)) * 5 + stageOf(wave);

  /// Đường hiểm đổi bản đồ, thời tiết, đột biến và trùm của khu.
  static const _detour = 0x2f6e2b1, riskHealth = 1.25;
  int _path(int wave) => risky && zoneAt(wave) == zone ? seed ^ _detour : seed;
  int get level => levelAt(wave) + (risky ? 10 : 0);
  BossKind get bossKind => BossKind.at(zone + (risky ? 2 : 0));
  List<Mutation> get mutations => mutationsAt(_path(wave), wave);

  /// Ván như khi rẽ vào đường hiểm hoặc đường quen, để xem trước.
  SiegeRun _fork({required bool risk}) =>
      SiegeRun(seed: seed, loadout: loadout, wave: wave, risky: risk);
  SiegeRun get safePath => _fork(risk: false);
  SiegeRun get riskPath => _fork(risk: true);

  /// Thẻ nhận ngay khi đi đường hiểm, ưu tiên bộ đang gom.
  SiegeCard get prize {
    final pool = [
      for (final c in SiegeCard.values)
        if (c.rarity != Rarity.common && eligible(c)) c,
    ];
    SeededRng(seed ^ (wave * 7907) ^ 0x91c).shuffle(pool);
    return pool.take(3).reduce((a, b) => have(b.set) > have(a.set) ? b : a);
  }

  void go({required bool risk}) {
    if (choosing || !forking) throw StateError('Chưa tới ngã rẽ');
    final card = risk ? prize : null;
    forking = false;
    risky = risk;
    if (card != null) _take(card);
  }

  int count(SiegeCard c) => cards.where((e) => e == c).length;
  int have(CardSet s) => cards.where((c) => c.set == s).length;

  /// Mốc đã đạt của một bộ: 0, 1 khi đủ 3 thẻ, 2 khi đủ 6 thẻ.
  int tier(CardSet s) => CardSet.steps.where((n) => have(s) >= n).length;

  /// Máu quái theo đợt. Tăng nhanh dần nên ván nào cũng có hồi kết.
  static int health(int wave) {
    final n = wave - 1;
    return min(1 << 30, 27 * pow(1.19, n) * pow(1.003, n * n)).round();
  }

  /// Quái phá tường mạnh dần, để thẻ hồi máu không giữ ván kéo dài mãi.
  static double fury(int wave) => 1 + .05 * (wave - 1);

  static const _rewards = {
    RobotType.soldier: 2,
    RobotType.runner: 2,
    RobotType.heavy: 6,
    RobotType.swarm: 1,
    RobotType.flying: 3,
    RobotType.breaker: 4,
    RobotType.engineer: 4,
    RobotType.shielder: 4,
    RobotType.digger: 4,
    RobotType.nest: 4,
    RobotType.larva: 1,
    RobotType.moth: 3,
    RobotType.worm: 10,
  };

  /// Loài quái ra dần theo đợt.
  static const _debut = {
    RobotType.soldier: 1,
    RobotType.runner: 2,
    RobotType.swarm: 2,
    RobotType.flying: 4,
    RobotType.heavy: 6,
    RobotType.breaker: 7,
    RobotType.engineer: 8,
    RobotType.digger: 11,
    RobotType.shielder: 12,
    RobotType.larva: 13,
    RobotType.moth: 14,
    RobotType.worm: 17,
    RobotType.nest: 18,
  };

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

  List<Spawn> spawns(int wave) {
    final rng = SeededRng(_path(wave) ^ (wave * 7919) ^ 0x5e1);
    final boss = bossAt(wave);
    // Đội chưa có Quạt lốc thì quái bay ra muộn hơn.
    final delay = loadout.towers.contains(TowerType.antiAir) ? 0 : 5;
    int debut(RobotType t) => _debut[t]! + (t.flies ? delay : 0);
    // Đột biến màng nhầy đi cùng Quái màng nhầy thì không tháp nào bắn thủng.
    final film = mutationsAt(_path(wave), wave).contains(Mutation.shield);
    final open = _debut.keys
        .where((t) => debut(t) <= wave && !(film && t == RobotType.shielder))
        .toList();
    final fresh = open.where((t) => debut(t) == wave).toList();
    rng.shuffle(open);
    final cast = <RobotType>[
      ...fresh.take(2),
      for (final t in open)
        if (!fresh.contains(t)) t,
    ].take(min(3, wave)).toList();
    var budget = min(5000, wave < 6 ? 340 + 150 * wave : 205 * wave);
    if (boss) budget = budget ~/ 3;
    final span = (boss ? 20 : min(20, 13 + wave ~/ 4)) * hz;
    final result = <Spawn>[];
    // Loài đứng đầu chiếm nửa ngân sách, hai loài sau chia phần còn lại.
    for (final (i, type) in cast.indexed) {
      final share = cast.length == 1
          ? budget
          : i == 0
          ? budget ~/ 2
          : budget ~/ (2 * (cast.length - 1));
      var n = max(1, share ~/ _cost(type));
      if (type == RobotType.nest) n = 1;
      if (type == RobotType.worm) n = min(n, 2);
      final lead = 1 + rng.nextInt(columns);
      final from = i * span ~/ 6;
      for (var k = 0; k < n; k++) {
        final column = k.isEven ? lead : 1 + rng.nextInt(columns);
        final tick = from + (span - from) * k ~/ n;
        for (var j = 0; j < (type == RobotType.swarm ? 10 : 1); j++) {
          result.add((tick: tick + j * 4, column: column, type: type));
        }
      }
    }
    // Bầy ký sinh phải đứng liền nhau để tính đúng từng cụm mười con.
    return result..sort((a, b) => a.tick.compareTo(b.tick));
  }

  /// Đột biến của khu, từ khu thứ ba.
  static List<Mutation> mutationsAt(int seed, int wave) {
    final zone = zoneAt(wave);
    if (zone < 2) return const [];
    final all = [...Mutation.values];
    SeededRng(seed ^ (zone * 131) ^ 0x77).shuffle(all);
    return all.take(zone < 5 ? 1 : 2).toList();
  }

  Weather get weather {
    if (zone < 1) return Weather.clear;
    return Weather.values[SeededRng(_path(wave) ^ (zone * 977))
        .nextInt(Weather.values.length)];
  }

  /// Bốn đợt đầu của khu đi theo đường, đợt trùm đánh trên bàn rộng.
  /// Khu đầu dùng bàn thẳng cho dễ làm quen.
  LaneMap? get lanes => zone == 0 || bossAt(wave)
      ? null
      : LaneMap.draw(60 + (_path(wave) % 9973) + zone, gates: zone < 3 ? 2 : 4);
  MapLayout get layout => zone == 0
      ? MapLayout.straight
      : MapLayout.values[SeededRng(_path(wave) ^ (zone * 389))
            .nextInt(MapLayout.values.length)];

  SiegeScenario get scenario => SiegeScenario(
    [spawns(wave)],
    0,
    {
      for (final e in _rewards.entries)
        e.key: (e.value * (2 + count(SiegeCard.bounty)) / 2).ceil(),
    },
    hpPercent:
        ((bossAt(wave)
                    ? health(wave) * 9 ~/ 20
                    : lanes == null
                    ? health(wave)
                    // Đường dài nên tháp bắn được lâu, máu quái bù lại.
                    : health(wave) * 8 ~/ 5) *
                (risky ? riskHealth : 1))
            .round(),
    boss: bossAt(wave),
    layout: layout,
    lanes: lanes,
    weather: weather,
    step: zone ~/ 4,
    pace: pow(.92, count(SiegeCard.slick)).toDouble(),
  );

  SiegeGame open(Progress progress, {bool effects = false}) =>
      SiegeGame._(this, scenario, progress, effects);

  /// Ghi lại trận vừa thắng rồi sang đợt sau, chờ chọn thẻ.
  void close(SiegeGame g) {
    if (g.phase != Phase.won) throw StateError('Đợt chưa xong');
    _tally(g);
    final total = g._gates.fold(0, (a, b) => a + max(0, b));
    wall = (total * 1000 / (g.maxWall * hz)).round().clamp(1, 1000);
    energy = g.energy;
    towers
      ..clear()
      ..addAll([
        for (final t in g.towers)
          (
            seat: g.seats.indexOf(t.slot),
            type: t.type,
            fusion: t.fusion,
            rank: t.battleLevel,
            priority: t.priority == Priority.focus
                ? Priority.nearest
                : t.priority,
          ),
      ]);
    cooldowns
      ..clear()
      ..addAll(g.cooldowns);
    final boss = bossAt(wave);
    if (risky) extra += 5 + (boss ? 12 : 0);
    if (boss) risky = false;
    forking = boss;
    wave++;
    choosing = true;
  }

  void _tally(SiegeGame g) {
    kills += g.killed;
    ticks += g.tick;
    spared = g.spared;
  }

  /// Trận thua: chỉ cộng số liệu, đợt đang dở không được tính.
  void lose(SiegeGame g) => _tally(g);

  bool eligible(SiegeCard c) =>
      count(c) < c.most &&
      switch (c) {
        SiegeCard.mend => wall < 900,
        SiegeCard.barrel => loadout.towers.contains(TowerType.gun),
        SiegeCard.reload => loadout.skills.isNotEmpty,
        SiegeCard.master => towers.any((t) => t.rank < 3),
        SiegeCard.hunter => wave >= 3,
        _ => true,
      };

  /// Ba thẻ khác nhau sau mỗi đợt. Hạ trùm thì chắc chắn có thẻ hiếm.
  List<SiegeCard> get offer {
    final rng = SeededRng(seed ^ (wave * 104729) ^ 0xca2d);
    final pool = SiegeCard.values.where(eligible).toList();
    rng.shuffle(pool);
    final result = <SiegeCard>[];
    for (var i = 0; i < 3; i++) {
      final roll = rng.nextInt(100);
      var rarity = roll < 10
          ? Rarity.epic
          : roll < 40
          ? Rarity.rare
          : Rarity.common;
      if (i == 0 && bossAt(cleared) && rarity == Rarity.common) {
        rarity = Rarity.rare;
      }
      final next =
          pool.where((c) => c.rarity == rarity).firstOrNull ?? pool.first;
      pool.remove(next);
      result.add(next);
    }
    return result..sort((a, b) => a.rarity.index.compareTo(b.rarity.index));
  }

  /// Máy chọn giúp: vá tường khi cần, còn lại lấy thẻ có lợi nhất.
  SiegeCard get suggested {
    // Thẻ làm đủ mốc của bộ thì đáng giá hơn hẳn.
    int step(SiegeCard c) {
      final n = have(c.set);
      return CardSet.steps.contains(n + 1)
          ? 25
          : n < CardSet.steps.last
          ? n * 2
          : 0;
    }

    int worth(SiegeCard c) =>
        step(c) +
        switch (c) {
          SiegeCard.mend =>
            wall < 350
                ? 100
                : wall < 650
                ? 62
                : 10,
          SiegeCard.spare => 90,
          SiegeCard.master => 80,
          SiegeCard.spikes => 70,
          SiegeCard.barrel => 66,
          SiegeCard.power => 64,
          SiegeCard.speed => 60,
          SiegeCard.meteor => 58,
          SiegeCard.charge => towers.length < 6 ? 61 : 20,
          SiegeCard.dynamo => wave < 8 ? 59 : 25,
          SiegeCard.slick => 55,
          SiegeCard.barrier => 45,
          SiegeCard.plate => 42,
          SiegeCard.bounty => wave < 10 ? 50 : 22,
          SiegeCard.drill => 35,
          SiegeCard.hunter => 34,
          SiegeCard.scope => 32,
          SiegeCard.reload => 30,
          SiegeCard.thunder => 57,
          SiegeCard.frostfall => 56,
          SiegeCard.weld => 46,
          SiegeCard.cheap => 28,
        };
    return offer.reduce((a, b) => worth(a) >= worth(b) ? a : b);
  }

  void pick(SiegeCard card) {
    if (!choosing || !offer.contains(card)) {
      throw ArgumentError('Thẻ không có trong lượt chọn');
    }
    choosing = false;
    _take(card);
  }

  void _take(SiegeCard card) {
    cards.add(card);
    switch (card) {
      case SiegeCard.mend:
        wall = min(1000, wall + 350);
      case SiegeCard.charge:
        energy = (energy ?? 0) + 120;
      case SiegeCard.plate:
        // Phần thép mới còn nguyên.
        final n = count(card);
        wall = min(1000, (wall * (85 + 15 * n) + 15000) ~/ (100 + 15 * n));
      case SiegeCard.master:
        for (var i = 0; i < towers.length; i++) {
          final t = towers[i];
          towers[i] = (
            seat: t.seat,
            type: t.type,
            fusion: t.fusion,
            rank: min(3, t.rank + 1),
            priority: t.priority,
          );
        }
      default:
        break;
    }
  }

  /// Đội tự chọn: đủ tháp chống bay, phần còn lại ưu tiên cấp cao. Bài chiến
  /// dịch đưa thêm giới hạn tháp và cho biết có quái bay hay không.
  static Loadout team(
    Progress p, {
    TowerLimit? limit,
    bool air = true,
    bool merge = true,
    TowerType? star,
  }) {
    final open = p.opened;
    double worth(TowerType t) =>
        (t == star ? 100 : 0) +
        p.level(t) * 1.0 +
        p.rounds(t) * .6 +
        (p.apex.containsKey(t) ? 3 : 0) +
        p.refinement(t) * .3 +
        switch (t) {
          TowerType.gun => 2.5,
          TowerType.cannon => 3,
          TowerType.beam || TowerType.coil => 2,
          TowerType.mortar => 1.5,
          TowerType.spore => 1,
          TowerType.seer || TowerType.jar || TowerType.kennel => 1.5,
          TowerType.ice => .5,
          _ => 0,
        };
    final ranked = open.toList()
      ..sort((a, b) {
        final d = worth(b).compareTo(worth(a));
        return d != 0 ? d : a.index.compareTo(b.index);
      });
    final recipes =
        p.recipes
            .where(
              (f) => merge && p.hasParents(f) && f.allowed(limit, const {}),
            )
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    final fusion = recipes.isEmpty
        ? null
        : recipes.reduce(
            (a, b) =>
                worth(a.base) + worth(a.other) >= worth(b.base) + worth(b.other)
                ? a
                : b,
          );
    final room = p.towerLimit - (fusion == null ? 0 : 1);
    final towers = <TowerType>[];
    for (final t in [
      if (air && open.contains(TowerType.antiAir)) TowerType.antiAir,
      for (final t in ranked)
        if (t != TowerType.antiAir) t,
    ]) {
      final next = {...towers, t};
      final fits = fusion == null
          ? limit?.allows(next) ?? true
          : fusion.allowed(limit, next);
      if (towers.length < room && fits) towers.add(t);
    }
    final modules = <TowerType, String>{};
    for (final t in towers) {
      final own = Module.values.where(
        (m) => m.owner == t && (p.modules[m.name] ?? 0) > 0,
      );
      if (own.isEmpty) continue;
      modules[t] = own
          .reduce((a, b) => p.modules[a.name]! >= p.modules[b.name]! ? a : b)
          .name;
    }
    return Loadout(
      fusion: fusion,
      towers: towers,
      skills: [
        for (final s in Skill.values)
          if (skillUnlock[s] == 0 || p.stars.containsKey(skillUnlock[s])) s,
      ].take(2),
      modules: modules,
    );
  }

  Map<String, dynamic> toJson() => {
    'seed': seed,
    'loadout': loadout.toJson(),
    'wave': wave,
    'wall': wall,
    'energy': ?energy,
    'kills': kills,
    'ticks': ticks,
    if (spared) 'spared': true,
    if (choosing) 'choosing': true,
    if (start > 1) 'start': start,
    if (risky) 'risky': true,
    if (forking) 'forking': true,
    if (extra > 0) 'extra': extra,
    'cards': [for (final c in cards) c.name],
    'towers': [
      for (final t in towers)
        {
          'seat': t.seat,
          'type': t.type.name,
          if (t.fusion != null) 'fusion': t.fusion!.name,
          'rank': t.rank,
          'priority': t.priority.name,
        },
    ],
    'cooldowns': {for (final e in cooldowns.entries) e.key.name: e.value},
  };

  /// Ván lưu hỏng hoặc của bản khác thì bỏ, không làm hỏng cả bản lưu.
  static SiegeRun? read(Map<String, dynamic>? data) {
    if (data == null) return null;
    try {
      final run = SiegeRun(
        seed: data['seed'] as int,
        loadout: Loadout.fromJson(data['loadout'] as Map<String, dynamic>),
        wave: data['wave'] as int,
        wall: data['wall'] as int,
        energy: (data['energy'] as num?)?.toDouble(),
        kills: data['kills'] as int,
        ticks: data['ticks'] as int,
        spared: data['spared'] == true,
        choosing: data['choosing'] == true,
        start: data['start'] as int? ?? 1,
        risky: data['risky'] == true,
        forking: data['forking'] == true,
        extra: data['extra'] as int? ?? 0,
      );
      for (final c in data['cards'] as List) {
        run.cards.add(SiegeCard.values.byName(c as String));
      }
      for (final e in (data['towers'] as List).cast<Map<String, dynamic>>()) {
        run.towers.add((
          seat: e['seat'] as int,
          type: TowerType.values.byName(e['type'] as String),
          fusion: e['fusion'] == null
              ? null
              : Fusion.values.byName(e['fusion'] as String),
          rank: e['rank'] as int,
          priority: Priority.values.byName(e['priority'] as String),
        ));
      }
      for (final e in (data['cooldowns'] as Map<String, dynamic>).entries) {
        run.cooldowns[Skill.values.byName(e.key)] = e.value as int;
      }
      final valid =
          run.start >= 1 &&
          run.wave >= run.start &&
          run.extra >= 0 &&
          run.wall >= 1 &&
          run.wall <= 1000 &&
          (run.energy ?? 0) >= 0 &&
          run.towers.every((t) => t.seat >= 0 && t.rank >= 1 && t.rank <= 3);
      return valid ? run : null;
    } on Object {
      return null;
    }
  }
}

/// Một đợt Sinh tồn. Kế thừa trận thường, chỉ thêm phần của thẻ.
class SiegeGame extends Game {
  SiegeGame._(this.run, SiegeScenario scenario, Progress progress, bool effects)
    : spared = run.spared,
      super(
        scenario,
        seed: (run.seed ^ (run.wave * 2654435)) & 0x7fffffff,
        level: run.level,
        effects: effects,
        mutations: run.mutations,
        loadout: run.loadout,
        progress: progress,
      ) {
    for (var i = 0; i < _gates.length; i++) {
      _gates[i] = max(1, gateMax[i] * run.wall ~/ 1000);
    }
    if (run.energy case final e?) energy = e;
    cooldowns.addAll(run.cooldowns);
    for (final t in run.towers) {
      if (t.seat >= seats.length) {
        // Bản đồ mới ít ô hơn thì hoàn lại đủ năng lượng của tháp dư.
        energy += t.type.cost * const [0, 1, 2, 3.5][t.rank];
        continue;
      }
      final tower = preview(seats[t.seat], t.type, fusion: t.fusion)
        ..battleLevel = t.rank
        ..priority = t.priority;
      towers.add(tower);
      history.add(tower);
    }
    _barrier = 120 * hz * _of(SiegeCard.barrier);
  }

  final SiegeRun run;
  @override
  // Giữ lại lúc vào đợt, vì xong đợt thì ván đã sang khu khác.
  late final BossKind bossKind = run.bossKind;

  /// Đủ 6 thẻ Hậu cần thì mỗi đợt được một Siêu tháp.
  @override
  bool get surgeOpen =>
      _tier(CardSet.supply) > 1 && fighting && champion == null;
  bool spared;
  int _of(SiegeCard c) => run.count(c);
  int _tier(CardSet s) => run.tier(s);
  @override
  int get overloadPrice =>
      (super.overloadPrice *
              (1 - .25 * _of(SiegeCard.cheap)) *
              (_tier(CardSet.supply) > 0 ? .5 : 1))
          .round();

  @override
  Tower preview(int slot, TowerType type, {Fusion? fusion}) {
    final t = super.preview(slot, type, fusion: fusion);
    final buffs = _SiegeBuffs(progress, t.type, 50 * _of(SiegeCard.hunter));
    if (t.enhancements == null) {
      buffs
        ..damage = 0
        ..speed = 0
        ..range = 0
        ..pierce = 0
        ..splash = 0
        ..prey.clear()
        ..skills.clear();
    }
    buffs
      ..speed += 10 * _of(SiegeCard.speed)
      ..range += 5 * _of(SiegeCard.scope)
      ..pierce += 4 * _of(SiegeCard.drill);
    return Tower(
      slot,
      t.type,
      fusion: t.fusion,
      core: t.core,
      enhancements: buffs,
      resistance: t.resistance,
      apex: t.apex,
      refinement: t.refinement,
      level: t.level,
      ammo: t.ammo,
      module: t.module,
      rank: t.rank,
      scale:
          t.scale *
          (1 + .15 * _of(SiegeCard.power)) *
          (_tier(CardSet.fire) > 0 ? 1.5 : 1) *
          (_tier(CardSet.supply) > 1 ? 1.6 : 1),
      weather: t.weather,
      open: t.open,
    );
  }

  late final int _wall =
      super.maxWall * (100 + 15 * _of(SiegeCard.plate)) ~/ 100;
  @override
  int get maxWall => _wall;
  @override
  double get income =>
      super.income +
      _of(SiegeCard.dynamo) +
      (_tier(CardSet.supply) > 0 ? 5 : 0);
  @override
  ActiveStats stats(Skill skill) {
    final s = super.stats(skill);
    return (
      power: s.power,
      cooldownTicks: (s.cooldownTicks * pow(.75, _of(SiegeCard.reload)))
          .round(),
    );
  }

  @override
  void _hurtWall(int damage, [Robot? r]) =>
      super._hurtWall((damage * SiegeRun.fury(run.wave)).round(), r);

  @override
  bool _fire(Tower t) {
    final extra = t.type == TowerType.gun ? _of(SiegeCard.barrel) : 0;
    final hit = {if (extra > 0) ?t.target(robots)};
    final fired = super._fire(t);
    if (fired) {
      for (var i = 0; i < extra; i++) {
        final next = t.target(robots.where((r) => !hit.contains(r)));
        if (next == null) break;
        hit.add(next);
        _bullet(t, next);
      }
    }
    return fired;
  }

  /// Nghỉ trước đợt khi tự tay xếp: dời hoặc đổi chỗ tháp miễn phí.
  void breathe() {
    if (phase != Phase.prepare) return;
    phase = Phase.rest;
    rest = 20 * hz;
    movesLeft = 2;
  }

  /// Ô vừa có cầu lửa rơi hoặc sét đánh, để giao diện vẽ.
  final meteors = <({int tick, int column, int row})>[];
  final bolts = <({int tick, int column, int row})>[];

  /// Nhịp gần nhất có Bão tuyết và sóng đẩy lùi của bộ Thành trì.
  int frostAt = -100, waveAt = -100;

  /// Thiên tai ra nhanh hơn khi đủ 3 thẻ và mạnh hơn khi đủ 6 thẻ.
  bool _due(int seconds, int shift) {
    final period = seconds * hz * (_tier(CardSet.sky) > 0 ? 4 : 5) ~/ 5;
    return waveTick % period == shift * hz;
  }

  double get _wrath => _tier(CardSet.sky) > 1 ? 1.3 : 1;

  void _thunderclap() {
    final alive = robots.where((r) => r.hp > 0 && !r.submerged).toList()
      ..sort((a, b) => b.hp.compareTo(a.hp));
    final power =
        30 * pow(1.16, run.wave - 1) * _of(SiegeCard.thunder) * _wrath;
    for (final r in alive.take(3)) {
      bolts.add((tick: tick, column: r.column, row: r.row));
      _hit(r, power);
    }
    _resolveDefeats();
  }

  void _blizzard() {
    frostAt = tick;
    final hold = (hz * .5 * _of(SiegeCard.frostfall) * _wrath).round();
    for (final r in robots) {
      if (r is! BossPart) r.frozen = max(r.frozen, hold);
    }
  }

  /// Hồi tường từ thẻ Hàn tự động và bộ Thành trì. Cổng đã vỡ thì thôi.
  void _weldWall() {
    final part =
        .003 * _of(SiegeCard.weld) + (_tier(CardSet.wall) > 0 ? .004 : 0);
    if (part == 0) return;
    for (var i = 0; i < _gates.length; i++) {
      if (_gates[i] <= 0) continue;
      _gates[i] = min(gateMax[i], _gates[i] + (gateMax[i] * part).round());
    }
  }

  void _repel() {
    waveAt = tick;
    for (final r in robots) {
      if (r is BossPart || r.hp <= 0 || r.distance < units * 7) continue;
      r
        ..distance = r.distance - units * 3
        ..frozen = max(r.frozen, 2 * hz);
    }
  }

  late final _sky = SeededRng(seed ^ 0x3e7e);
  late final _spark = Tower(4, TowerType.mortar);

  void _rain() {
    final alive = robots.where((r) => r.hp > 0 && !r.submerged).toList();
    if (alive.isEmpty) return;
    // Mạnh lên theo đợt nhưng chậm hơn máu quái, nên không gánh mãi được.
    final power = 25 * pow(1.16, run.wave - 1) * _of(SiegeCard.meteor) * _wrath;
    for (var i = 0; i < 6; i++) {
      final aim = alive[_sky.nextInt(alive.length)];
      meteors.add((tick: tick, column: aim.column, row: aim.row));
      _fires[(aim.column, aim.row)] = (source: _spark, until: tick + hz);
      for (final r in alive) {
        if (r.hp > 0 && _near(r, aim, 1)) {
          _hit(r, power);
        }
      }
    }
    _resolveDefeats();
  }

  @override
  void step() {
    super.step();
    if (phase == Phase.lost && _of(SiegeCard.spare) > 0 && !spared) {
      spared = true;
      phase = Phase.battle;
      for (var i = 0; i < _gates.length; i++) {
        _gates[i] = max(_gates[i], gateMax[i] * 2 ~/ 5);
      }
      // Đẩy bật những con đang phá tường để có đường thở.
      for (final r in robots) {
        if (r.distance == end) r.frozen = max(r.frozen, 3 * hz);
      }
    }
    if (!fighting) return;
    meteors.removeWhere((m) => tick - m.tick > hz);
    bolts.removeWhere((m) => tick - m.tick > hz);
    if (_of(SiegeCard.meteor) > 0 && _due(10, 5)) _rain();
    if (_of(SiegeCard.thunder) > 0 && _due(8, 4)) _thunderclap();
    if (_of(SiegeCard.frostfall) > 0 && _due(12, 3)) _blizzard();
    if (waveTick % hz == 0) _weldWall();
    if (_tier(CardSet.wall) > 1 && waveAt < 0 && wall * 2 < maxWall) _repel();
    // Bộ Hỏa lực: nòng nguội nhanh gấp đôi trong 5 giây đầu mỗi 10 giây.
    if (_tier(CardSet.fire) > 1 && waveTick % (10 * hz) < 5 * hz) {
      for (final t in towers) {
        if (t.cooldown > 0) t.cooldown--;
      }
    }
    if (_of(SiegeCard.spikes) > 0 && waveTick % hz == 0) {
      for (final r in robots) {
        if (r.distance != end || r.hp <= 0) continue;
        final part = r is BossPart ? 10 : 50;
        _apply(r, r.maxHp * part * _of(SiegeCard.spikes), null);
      }
      _resolveDefeats();
    }
  }
}

/// Máy chỉ huy: xây, nâng, dùng kỹ năng và Bùng sức bằng đúng các lệnh của
/// người chơi, mỗi giây một lượt nghĩ.
class SiegeCommander {
  /// [lead] xoay thứ tự xây để thử cách đánh khác.
  SiegeCommander(this.game, {int lead = 0}) : plan = _plan(game.loadout, lead);
  final Game game;
  final List<TowerType> plan;
  int _last = -1000;

  static List<TowerType> _plan(Loadout kit, int lead) {
    final own = kit.towers.toList();
    final order = [
      for (final t in const [
        TowerType.gun,
        TowerType.cannon,
        TowerType.beam,
        TowerType.coil,
        TowerType.mortar,
        TowerType.spore,
        TowerType.jar,
        TowerType.kennel,
        TowerType.vine,
        TowerType.swamp,
      ])
        if (own.contains(t)) t,
    ];
    // Mắt thần và Súng băng chỉ trợ lực nên mỗi loại một tháp là đủ.
    if (order.isEmpty) return own;
    final turn = lead % order.length;
    final strike = [...order.skip(turn), ...order.take(turn)];
    final a = strike.first, b = strike.length > 1 ? strike[1] : a;
    return [
      a,
      b,
      if (own.contains(TowerType.antiAir)) TowerType.antiAir,
      ...strike.skip(2),
      if (own.contains(TowerType.seer)) TowerType.seer,
      if (own.contains(TowerType.ice)) TowerType.ice,
      a,
      b,
      ...strike.skip(2),
      a,
      b,
    ];
  }

  /// Trả về true khi vừa ra lệnh.
  bool think() {
    final g = game;
    if (g.phase == Phase.choice) return g.choose(g.choices.first);
    if (g.over || g.tick - _last < hz && g.fighting) return false;
    _last = g.tick;
    final before = g.commands.length;
    _build();
    if (g.fighting) {
      _skills();
      _upgrade();
      _surge();
      if (g.fusionOpen && !g.surgeOpen && g.towers.length == g.seats.length) {
        if (g.mergeWeakest()) _build();
      }
    }
    return g.commands.length != before;
  }

  void _build() {
    final g = game;
    for (final slot in g.seats) {
      if (g.at(slot) != null) continue;
      if (g.canBuildFusion && g.towers.isNotEmpty) {
        if (!g.buildFusion(slot)) return;
        continue;
      }
      final left = [...plan];
      for (final t in g.towers) {
        if (g.freeFusion || t.fusion == null) left.remove(t.type);
      }
      final type = left.firstOrNull ?? plan.first;
      if (!g.build(slot, type)) return;
      if (type == TowerType.gun) g.aim(slot, Priority.danger);
    }
  }

  /// Mắt chúa đang nhắm thì để dành đòn mạnh cho lúc nó mở mắt.
  bool get _wait => game.mother?.shut ?? false;

  void _skills() {
    final g = game;
    if (g.wall * 100 < g.maxWall * 75) g.cast(Skill.repair);
    if (g.robots.any((r) => r.row >= 10)) g.cast(Skill.emp);
    if (g.loadout.skills.contains(Skill.strike) &&
        g.airCooldown == 0 &&
        (!_wait || g.robots.any((r) => r.row >= 11))) {
      final scores = List.filled(wallRow, 0);
      final power = g.stats(Skill.strike).power;
      for (final r in g.robots) {
        scores[r.row] += min(r.hp, power);
      }
      final best = scores.reduce(max);
      if (best >= power * 2 || scores[13] > 0) g.strike(scores.indexOf(best));
    }
  }

  void _upgrade() {
    final g = game;
    if (g.towers.length < g.seats.length) return;
    for (final rank in const [1, 2]) {
      for (final t in g.towers) {
        if (t.battleLevel != rank) continue;
        if (!g.upgrade(t.slot)) return;
      }
    }
  }

  void _surge() {
    final g = game;
    final done =
        g.towers.length == g.seats.length &&
        g.towers.every((t) => t.battleLevel == 3);
    final danger = g.robots.any((r) => r.remaining < units * 3);
    if (g.surgeOpen && done) {
      if (g.surgePick case final t?) g.surge(t.slot);
      if (g.surgeOpen && !danger) return;
    }
    if (!done && !danger && g.energy < 220) return;
    if (_wait && !danger) return;
    for (final t in [...g.towers]) {
      if (!g.fighting || g.energy < g.overloadPrice) return;
      if (t.cooldown == 0 && g.robots.any(t.covers)) g.overload(t.slot);
    }
  }
}
