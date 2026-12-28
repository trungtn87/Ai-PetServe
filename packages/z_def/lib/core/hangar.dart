part of 'progress.dart';

/// Kỷ lục, ván đang dở và lượt thưởng của chế độ Sinh tồn.
class Siege with DailyRuns {
  /// Số đợt đã qua nhiều nhất trong một ván.
  int best = 0;

  /// Chỉ để tất toán lần đầu vào bản đồ. Không phát lại ván cũ.
  Map<String, dynamic>? run;

  static ({int wave, int start, int extra})? legacy(
    Map<String, dynamic>? data,
  ) {
    if (data == null) return null;
    try {
      final wave = data['wave'] as int,
          start = data['start'] as int? ?? 1,
          extra = data['extra'] as int? ?? 0,
          wall = data['wall'] as int;
      if (start < 1 ||
          wave < start ||
          wave > 100000 ||
          extra < 0 ||
          extra > 17 * (wave - 1) ||
          wall < 1 ||
          wall > 1000 ||
          (data['energy'] as num? ?? 0) < 0 ||
          data['seed'] is! int ||
          data['kills'] is! int ||
          data['ticks'] is! int) {
        return null;
      }
      Loadout.fromJson(data['loadout'] as Map<String, dynamic>);
      // Chỉ nhận mã của bản cũ. Không giữ hiệu ứng hay luật chọn thẻ.
      const codes = {
        'power',
        'speed',
        'mend',
        'charge',
        'plate',
        'dynamo',
        'scope',
        'drill',
        'cheap',
        'barrel',
        'meteor',
        'thunder',
        'frostfall',
        'reload',
        'bounty',
        'barrier',
        'weld',
        'hunter',
        'slick',
        'spikes',
        'master',
        'spare',
      };
      if (!(data['cards'] as List).every(codes.contains)) return null;
      for (final t in data['towers'] as List) {
        final rank = t['rank'] as int;
        if ((t['seat'] as int) < 0 || rank < 1 || rank > 3) return null;
        TowerType.values.byName(t['type'] as String);
        Priority.values.byName(t['priority'] as String);
        if (t['fusion'] != null) Fusion.values.byName(t['fusion'] as String);
      }
      for (final c in (data['cooldowns'] as Map).entries) {
        Skill.values.byName(c.key as String);
        if (c.value is! int) return null;
      }
      return (wave: wave, start: start, extra: extra);
    } on Object {
      return null;
    }
  }

  static int reward(int cleared, {required bool full, int extra = 0}) {
    final base = cleared * 10 + cleared ~/ 5 * 25 + extra;
    return full ? base : base ~/ 3;
  }

  /// Mốc nhận lõi: đợt 10 rồi cứ 5 đợt một mốc, tới [best].
  static Iterable<int> milestones(int best) sync* {
    for (var m = 10; m <= best; m += 5) {
      yield m;
    }
  }

  /// Lõi của trùm ở mốc đó khi đi đường quen.
  static BossKind coreAt(int wave) => BossKind.at((wave - 1) ~/ 5);

  bool get fresh => best == 0 && runs == 0 && run == null;
  Map<String, dynamic> toJson({bool playing = true}) => {
    'best': best,
    if (runs > 0) ...{'day': day, 'runs': runs},
    if (playing && run != null) 'run': run,
  };
  void read(Map<String, dynamic> data) {
    best = data['best'] as int;
    day = data['day'] as String? ?? '';
    runs = data['runs'] as int? ?? 0;
    if (data['run'] case final Map<String, dynamic> saved) run = saved;
    if (best < 0 || runs < 0) throw const FormatException('Sai Sinh tồn');
  }
}

typedef SiegePay = ({
  int parts,
  bool record,
  bool full,
  int left,
  List<BossKind> cores,
});
typedef PilotPay = ({int parts, bool first, bool full, int left});

/// Lõi trùm. Mỗi bài trùm chiến dịch, mỗi chương có đợt thêm 3, mỗi tầng Lái
/// máy và mỗi mốc Sinh tồn cho một lõi ở lần đầu. Số lõi suy từ sao, tầng và
/// kỷ lục nên thắng từ trước khi có lõi cũng được tính; bản lưu chỉ ghi số đã
/// tiêu và số đang lắp trong tháp.
extension BossCores on Progress {
  int coresEarned(BossKind kind) {
    var n = bossStages(kind) + starCores(kind);
    for (int rank = 1; rank <= hangar.hunt; rank++) {
      if (Hangar.huntCore(rank) == kind) n++;
    }
    for (var f = 1; f < hangar.floor; f++) {
      if (BossKind.at(f - 1) == kind) n++;
    }
    final deep = {
      for (final e in extras.entries)
        if (e.value >= Extra.coreAt) chapterOf(e.key),
    };
    n += deep.where((c) => bossOf(c * 5) == kind).length;
    for (final m in Siege.milestones(siege.best)) {
      if (Siege.coreAt(m) == kind) n++;
    }
    return n +
        areas.entries.values
            .where((e) => e.boss && e.passed && BossKind.at(e.region) == kind)
            .length;
  }

  int cores(BossKind kind) =>
      max(0, coresEarned(kind) - (spentCores[kind] ?? 0) - coresHeld(kind));

  /// Còn thiếu gì để mở [rig]; rỗng là mở được.
  List<String> rigNeeds(Rig rig) => [
    if (rig.core case final kind? when cores(kind) == 0) '1 lõi ${kind.label}',
    if (parts < Rig.price) '${Rig.price - parts} linh kiện',
  ];

  bool openRig(Rig rig) {
    if (hangar.owns(rig) || rigNeeds(rig).isNotEmpty) return false;
    final kind = rig.core!;
    parts -= Rig.price;
    spentCores[kind] = (spentCores[kind] ?? 0) + 1;
    hangar
      ..opened.add(rig)
      ..rig = rig;
    return true;
  }
}

extension SideModes on Progress {
  bool upgradeMech() {
    final price = mechPrice(hangar.level);
    if (parts < price) return false;
    parts -= price;
    hangar.level++;
    return true;
  }

  /// Chốt một ván. Bỏ ván giữa chừng thì không gọi, không mất lượt thưởng.
  /// Cả chuỗi chạy tiếp tính một lượt, chốt ở chặng đầu.
  PilotPay settlePilot(PilotRun run, DateTime now) {
    if (!run.over) throw ArgumentError('Ván chưa kết thúc');
    final paid = _pilotPayouts[run];
    if (paid != null) return paid;
    // Săn trùm ghi từng lần hạ vào sổ, kể cả khi thua giữa chuỗi.
    // Lái máy thường không ghi sổ và nhận XP ở finishPilot.
    int total() => BossKind.values.fold<int>(0, (sum, k) => sum + beaten(k));
    final before = total();
    final pay = _settlePilot(run, now);
    command.hunt(total() - before);
    return _pilotPayouts[run] = pay;
  }

  PilotPay _settlePilot(PilotRun run, DateTime now) {
    if (run.rank case final rank?) {
      if (!hangar.canHunt || rank > hangar.nextHunt || !run.over) {
        throw ArgumentError('Ván săn chưa kết thúc hoặc bậc chưa mở');
      }
      final full = hangar.spend(now);
      final first = run.won && rank > hangar.hunt;
      if (first) {
        hangar
          ..hunt = rank
          ..hunted = 0;
      } else if (rank > hangar.hunt) {
        hangar.hunted = max(hangar.hunted, run.felled);
      }
      for (int i = 0; i < run.felled; i++) {
        felled(BossKind.at(i));
      }
      final reward = Hangar.reward(
        floor: run.floor,
        kills: run.rewardKills,
        first: first,
        full: full,
      );
      parts += reward;
      return (parts: reward, first: first, full: full, left: hangar.left(now));
    }
    final chain = run.leg > 0 ? hangar.chain : null;
    final pay = finishPilot(
      floor: run.floor,
      kills: run.rewardKills,
      won: run.won,
      now: now,
      full: chain?.full,
    );
    if (run.won) {
      hangar
        ..chain = MechChain.after(run, full: pay.full)
        ..streak = max(hangar.streak, run.leg + 1);
    } else if (run.leg > 0) {
      hangar.chain = null;
    }
    return pay;
  }

  PilotPay finishPilot({
    required int floor,
    required int kills,
    required bool won,
    required DateTime now,
    bool? full,
  }) {
    if (floor < 1 || floor > hangar.floor || kills < 0) {
      throw ArgumentError('Kết quả không hợp lệ');
    }
    final first = won && floor == hangar.floor;
    full ??= hangar.spend(now);
    final reward = Hangar.reward(
      floor: floor,
      kills: kills,
      first: first,
      full: full,
    );
    command.battle(won);
    if (first) hangar.floor++;
    parts += reward;
    return (parts: reward, first: first, full: full, left: hangar.left(now));
  }

  /// Ghi tiền, mốc cũ và xóa ván trong cùng bản lưu. Kể từ đây các khu
  /// mới không còn cập nhật kỷ lục đợt nữa.
  SiegePay? closeLegacy(DateTime now) {
    final raw = siege.run;
    if (raw == null) return null;
    siege.run = null;
    final old = Siege.legacy(raw);
    if (old == null) return null;
    return finishSiege(
      cleared: old.wave - 1,
      start: old.start,
      extra: old.extra,
      now: now,
    );
  }

  /// Chốt một ván Sinh tồn sau [cleared] đợt. Chưa qua đợt nào thì không có
  /// thưởng và không mất lượt.
  /// [start] là đợt vào ván: vào thẳng mà chưa qua đợt nào cũng tính như vậy.
  SiegePay finishSiege({
    required int cleared,
    required DateTime now,
    int start = 1,
    int extra = 0,
  }) {
    if (cleared < 0 || extra < 0) throw ArgumentError('Kết quả không hợp lệ');
    siege.run = null;
    if (cleared < start) {
      final left = siege.left(now);
      return (
        parts: 0,
        record: false,
        full: left > 0,
        left: left,
        cores: const [],
      );
    }
    final full = siege.spend(now);
    final reward = Siege.reward(cleared, full: full, extra: extra);
    final record = cleared > siege.best;
    final cores = [
      for (final m in Siege.milestones(cleared))
        if (m > siege.best) Siege.coreAt(m),
    ];
    if (record) siege.best = cleared;
    parts += reward;
    return (
      parts: reward,
      record: record,
      full: full,
      left: siege.left(now),
      cores: cores,
    );
  }
}
