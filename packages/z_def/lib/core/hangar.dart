part of 'progress.dart';

/// Kỷ lục, ván đang dở và lượt thưởng của chế độ Sinh tồn.
class Siege with DailyRuns {
  /// Số đợt đã qua nhiều nhất trong một ván.
  int best = 0;

  /// Máy chỉ huy tự xây và tự đánh. Tắt thì tự tay xếp như trận thường.
  bool auto = true;

  /// Ván đang dở, lưu ở đầu đợt. Nội dung do SiegeRun đọc và ghi.
  Map<String, dynamic>? run;

  static int reward(int cleared, {required bool full}) {
    final base = cleared * 10 + cleared ~/ 5 * 25;
    return full ? base : base ~/ 3;
  }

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

typedef SiegePay = ({int parts, bool record, bool full, int left});
typedef PilotPay = ({int parts, bool first, bool full, int left});

extension SideModes on Progress {
  bool upgradeMech() {
    final price = mechPrice(hangar.level);
    if (parts < price) return false;
    parts -= price;
    hangar.level++;
    return true;
  }

  /// Chốt một ván. Bỏ ván giữa chừng thì không gọi, không mất lượt thưởng.
  PilotPay finishPilot({
    required int floor,
    required int kills,
    required bool won,
    required DateTime now,
  }) {
    if (floor < 1 || floor > hangar.floor || kills < 0) {
      throw ArgumentError('Kết quả không hợp lệ');
    }
    final first = won && floor == hangar.floor;
    final full = hangar.spend(now);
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
  SiegePay finishSiege({required int cleared, required DateTime now}) {
    if (cleared < 0) throw ArgumentError('Kết quả không hợp lệ');
    siege.run = null;
    if (cleared == 0) {
      final left = siege.left(now);
      return (parts: 0, record: false, full: left > 0, left: left);
    }
    final full = siege.spend(now);
    final reward = Siege.reward(cleared, full: full);
    final record = cleared > siege.best;
    if (record) siege.best = cleared;
    parts += reward;
    return (parts: reward, record: record, full: full, left: siege.left(now));
  }
}
