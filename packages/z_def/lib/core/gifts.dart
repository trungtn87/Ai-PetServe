part of 'progress.dart';

/// Kho linh kiện ở căn cứ. Chỉ tính theo đồng hồ lúc mở game, không chạy ngầm.
class Depot {
  static const full = Duration(hours: 8);

  /// Lần dọn kho gần nhất, tính bằng mili giây.
  int? since;

  /// Phần đã đầy, từ 0 tới 1. Đồng hồ lùi về trước lần dọn thì kho trống và
  /// chờ tới đúng mốc cũ, nên chỉnh giờ không nhận thêm được lần nào.
  double fill(DateTime now) {
    final from = since;
    if (from == null) return 1;
    return ((now.millisecondsSinceEpoch - from) / full.inMilliseconds)
        .clamp(0, 1)
        .toDouble();
  }

  Duration left(DateTime now) => Duration(
    milliseconds: max(
      0,
      (since ?? 0) + full.inMilliseconds - now.millisecondsSinceEpoch,
    ),
  );
}

/// Ba chế độ chơi, mỗi ngày mỗi chế độ một việc.
enum GameMode {
  campaign('Chiến dịch'),
  mech('Lái máy'),
  siege('Sinh tồn');

  const GameMode(this.label);
  final String label;
}

/// Việc hôm nay. Mỗi ngày chọn một việc ở mỗi chế độ.
enum Quest {
  win(GameMode.campaign, 'Thắng 1 trận', 1),
  sweep(GameMode.campaign, 'Hạ 300 quái', 300),
  deputy(GameMode.campaign, 'Cho máy đánh giúp 1 trận', 1),
  fly(GameMode.mech, 'Chơi xong 1 ván', 1),
  hunt(GameMode.mech, 'Hạ 400 quái', 400),
  ace(GameMode.mech, 'Hạ 1 trùm', 1),
  hold(GameMode.siege, 'Qua 10 đợt', 10),
  purge(GameMode.siege, 'Hạ 400 quái', 400),
  slay(GameMode.siege, 'Phá kỷ lục một khu', 1);

  const Quest(this.mode, this.label, this.goal);
  final GameMode mode;
  final String label;
  final int goal;
}

/// Việc và hộp quà trong ngày. Nghỉ ngày nào cũng không mất gì.
class Daily {
  String day = '';
  final done = <Quest, int>{};

  /// Hộp của hôm nay đã mở, số hộp để dành từ hôm trước, tổng đã mở.
  bool opened = false;
  int owed = 0, boxes = 0;

  static List<Quest> of(String day) {
    // Băm ngày thành số, giống nhau trên mọi máy.
    var h = 17;
    for (final c in day.codeUnits) {
      h = (h * 31 + c) % 1000003;
    }
    return [
      for (final (i, mode) in GameMode.values.indexed)
        () {
          final pool = Quest.values.where((q) => q.mode == mode).toList();
          return pool[(h ~/ const [1, 7, 53][i]) % pool.length];
        }(),
    ];
  }

  int count(Quest q) => min(q.goal, done[q] ?? 0);
  bool met(Quest q) => (done[q] ?? 0) >= q.goal;
}

/// Huy hiệu, mỗi loại ba bậc đồng, bạc, vàng. Tính thẳng từ tiến trình nên
/// bản lưu cũ có sẵn những bậc đã đạt.
enum Medal {
  march('Tiến quân', 'bài chiến dịch đã thắng', [15, 60, 150]),
  stars('Gom sao', 'sao chiến dịch', [40, 150, 400]),
  hunter('Săn trùm', 'lần hạ trùm', [5, 30, 100]),
  faces('Đủ mặt trùm', 'loại trùm đã hạ', [2, 3, 4]),
  holdout('Trụ vững', 'khu Sinh tồn đã qua', [5, 20, 50]),
  pilot('Phi công', 'tầng Lái máy đã thắng', [5, 15, 40]),
  smith('Thợ máy', 'tháp lên cấp 10', [1, 5, 10]),
  regular('Đều tay', 'hộp quà đã mở', [3, 15, 50]);

  const Medal(this.label, this.unit, this.goals);
  final String label, unit;
  final List<int> goals;

  int value(Progress p) => switch (this) {
    march => p.stars.length,
    stars => p.stars.values.fold(0, (a, b) => a + b),
    hunter => BossKind.values.fold(0, (n, k) => n + p.beaten(k)),
    faces => BossKind.values.where((k) => p.beaten(k) > 0).length,
    holdout => p.areas.cleared,
    pilot => p.hangar.floor - 1,
    smith => p.towers.values.where((n) => n >= 10).length,
    regular => p.gifts.daily.boxes,
  };

  /// Số bậc đã đạt, từ 0 tới 3.
  int tier(Progress p) {
    final score = value(p);
    final current = goals.where((g) => score >= g).length;
    return this == holdout
        ? max(current, (p.siege.best ~/ 10).clamp(0, 3))
        : current;
  }
}

class Gifts {
  final depot = Depot();
  final daily = Daily();

  /// Lượt máy đánh giúp trong ngày.
  final deputy = DeputyRuns();

  /// Số huy hiệu người chơi đã xem.
  int seen = 0;

  bool get fresh =>
      depot.since == null &&
      daily.day.isEmpty &&
      daily.owed == 0 &&
      daily.boxes == 0 &&
      deputy.runs == 0 &&
      seen == 0;

  Map<String, dynamic> toJson() => {
    'depot': ?depot.since,
    if (daily.day.isNotEmpty) 'day': daily.day,
    if (daily.done.isNotEmpty)
      'done': {for (final e in daily.done.entries) e.key.name: e.value},
    if (daily.opened) 'opened': true,
    if (daily.owed > 0) 'owed': daily.owed,
    if (daily.boxes > 0) 'boxes': daily.boxes,
    if (deputy.runs > 0) 'deputy': {'day': deputy.day, 'runs': deputy.runs},
    if (seen > 0) 'seen': seen,
  };

  /// Quà hỏng thì bỏ phần quà, không bỏ cả tiến trình.
  void read(Map<String, dynamic> data) {
    try {
      final done = <Quest, int>{};
      for (final e in (data['done'] as Map<String, dynamic>? ?? {}).entries) {
        final q = Quest.values.asNameMap()[e.key];
        if (q != null) done[q] = max(0, e.value as int);
      }
      final since = data['depot'] as int?, day = data['day'] as String? ?? '';
      final owed = data['owed'] as int? ?? 0;
      final boxes = data['boxes'] as int? ?? 0;
      final runs = data['deputy'] as Map<String, dynamic>? ?? {};
      final spent = runs['runs'] as int? ?? 0;
      final last = runs['day'] as String? ?? '';
      seen = max(0, data['seen'] as int? ?? 0);
      depot.since = since;
      daily
        ..day = day
        ..opened = data['opened'] == true
        ..owed = max(0, owed)
        ..boxes = max(0, boxes)
        ..done.addAll(done);
      deputy
        ..day = last
        ..runs = max(0, spent);
    } on TypeError {
      return;
    }
  }
}

class DeputyRuns with DailyRuns {}

typedef DeputyPay = ({int missionBonus, int parts, bool full, int left});

extension GiftRules on Progress {
  /// Linh kiện của một trận thắng lại ở bài [s], không tính sao mới.
  int battleWorth(int level, Scenario s) {
    s = s.original;
    var kills = 0, swarm = 0;
    for (final wave in s.waves) {
      for (final spawn in wave) {
        // Bầy tính thưởng theo cả nhóm, không theo từng con.
        if (spawn.type == RobotType.swarm) {
          swarm++;
        } else {
          kills += s.parts[spawn.type] ?? 0;
        }
      }
    }
    kills += swarm ~/ 10 * (s.parts[RobotType.swarm] ?? 0);
    return payFor(level, kills ~/ 2 + 20 * s.waves.length + 50, s);
  }

  /// Chưa thắng bài nào thì kho chưa có gì.
  double depotFill(DateTime now) =>
      gifts.depot.since == null && stars.isEmpty ? 0 : gifts.depot.fill(now);
  int depotParts(DateTime now, int worth) =>
      (depotFill(now) * (worth ~/ 2)).floor();
  int emptyDepot(DateTime now, int worth) {
    final gained = depotParts(now, worth);
    if (gained == 0) return 0;
    parts += gained;
    gifts.depot.since = now.millisecondsSinceEpoch;
    return gained;
  }

  List<Quest> quests(DateTime now) {
    final today = DailyRuns.dayOf(now), daily = gifts.daily;
    // Đồng hồ lùi thì giữ nguyên việc của ngày mới nhất đã chơi.
    final day = today.compareTo(daily.day) < 0 ? daily.day : today;
    return Daily.of(day);
  }

  bool _old(DateTime now) =>
      DailyRuns.dayOf(now).compareTo(gifts.daily.day) > 0;

  int questCount(Quest q, DateTime now) => _old(now) ? 0 : gifts.daily.count(q);

  /// Việc đã xong hôm nay.
  int questsMet(DateTime now) =>
      _old(now) ? 0 : quests(now).where((q) => gifts.daily.met(q)).length;

  /// Số hộp quà đang chờ mở.
  int boxesReady(DateTime now) {
    final daily = gifts.daily;
    final today = !daily.opened && _allMet ? 1 : 0;
    return daily.owed + today;
  }

  bool get _allMet {
    final d = gifts.daily;
    return d.day.isNotEmpty && Daily.of(d.day).every(d.met);
  }

  void _turn(DateTime now) {
    if (!_old(now)) return;
    final daily = gifts.daily;
    if (!daily.opened && _allMet) daily.owed++;
    daily
      ..day = DailyRuns.dayOf(now)
      ..opened = false
      ..done.clear();
  }

  /// Ghi thêm phần đã làm trong ngày.
  void tally(DateTime now, Map<Quest, int> gained) {
    _turn(now);
    for (final e in gained.entries) {
      if (e.value > 0) {
        gifts.daily.done[e.key] = (gifts.daily.done[e.key] ?? 0) + e.value;
      }
    }
  }

  /// Mở mọi hộp đang chờ, mỗi hộp bằng một trận thắng.
  int openBoxes(DateTime now, int worth) {
    _turn(now);
    final n = boxesReady(now);
    if (n == 0) return 0;
    final daily = gifts.daily;
    if (_allMet) daily.opened = true;
    daily
      ..owed = 0
      ..boxes += n;
    parts += n * worth;
    return n * worth;
  }

  int get medals => Medal.values.fold(0, (n, m) => n + m.tier(this));

  /// Trận do máy đánh giúp. Không đụng tới sao, kháng tháp hay thông thạo.
  DeputyPay finishDeputy({
    required int level,
    required int killsReward,
    required int waves,
    required bool won,
    bool missionGood = false,
    required DateTime now,
  }) {
    if (!stars.containsKey(level)) {
      throw ArgumentError('Chỉ đánh giúp bài đã thắng');
    }
    if (won) command.earn(30);
    final full = gifts.deputy.spend(now);
    final played = battle(level);
    final whole = payFor(
      level,
      ((killsReward ~/ 2 + 20 * waves) * (played?.rewardScale ?? 1)).round() +
          (won ? 50 : 0),
      played,
    );
    final reward = full ? whole : whole ~/ 3;
    if (played?.missionFor(level) != null ||
        played?.eased.contains('mission') == true) {
      _countLoss(level, won ? 1 : 0);
    }
    final bonus = _missionBonus(level, reward, won && missionGood);
    parts += reward + bonus;
    return (
      missionBonus: bonus,
      parts: reward + bonus,
      full: full,
      left: gifts.deputy.left(now),
    );
  }
}
