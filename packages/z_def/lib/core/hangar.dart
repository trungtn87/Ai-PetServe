part of 'progress.dart';

/// Kỷ lục, ván đang dở và lượt thưởng của chế độ Sinh tồn.
class Siege with DailyRuns {
  /// Số đợt đã qua nhiều nhất trong một ván.
  int best = 0;

  /// Máy chỉ huy tự xây và tự đánh. Tắt thì tự tay xếp như trận thường.
  bool auto = true;

  /// Ván đang dở, lưu ở đầu đợt. Nội dung do SiegeRun đọc và ghi.
  Map<String, dynamic>? run;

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

  bool get fresh => best == 0 && runs == 0 && auto && run == null;
  Map<String, dynamic> toJson({bool playing = true}) => {
    'best': best,
    if (!auto) 'auto': false,
    if (runs > 0) ...{'day': day, 'runs': runs},
    if (playing && run != null) 'run': run,
  };
  void read(Map<String, dynamic> data) {
    best = data['best'] as int;
    auto = data['auto'] != false;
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
    var n = bossStages(kind);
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
    final chain = run.leg > 0 ? hangar.chain : null;
    final pay = finishPilot(
      floor: run.floor,
      kills: run.kills,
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
    if (first) hangar.floor++;
    parts += reward;
    return (parts: reward, first: first, full: full, left: hangar.left(now));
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
