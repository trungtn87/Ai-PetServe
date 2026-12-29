part of 'progress.dart';

/// Lối thoát khi kẹt: cứ thua đủ [every] lượt ở một bài chưa thắng thì được
/// một lần bỏ một luật khó hoặc đổi bản đồ. Thắng thì xóa, bài về đủ luật.
class Relief {
  Relief({this.losses = 0, this.rolls = 0, Iterable<String> eased = const []})
    : eased = [...eased];
  static const every = 5;
  int losses, rolls;
  final List<String> eased;
  int get left =>
      losses ~/ every - rolls - eased.where((c) => c != 'mission').length;
  int get next => every - losses % every;

  Map<String, dynamic> toJson() => {
    'losses': losses,
    if (rolls > 0) 'rolls': rolls,
    if (eased.isNotEmpty) 'eased': eased,
  };
  factory Relief.read(Map<String, dynamic> data) {
    final r = Relief(
      losses: data['losses'] as int,
      rolls: data['rolls'] as int? ?? 0,
      eased: ((data['eased'] as List?) ?? const []).cast<String>(),
    );
    if (r.losses < 1 || r.rolls < 0 || r.left < 0) {
      throw const FormatException('Sai lượt thua');
    }
    return r;
  }
}

extension Rescue on Progress {
  /// Bài sẽ chơi, đã tính các luật được bỏ. Bài 1–5 không có trong [generated].
  Scenario? battle(int level) =>
      generated[level]?.ease(relief[level]?.eased ?? const []).campaign(level);

  bool easeMission(int level) {
    final r = relief[level];
    if (r == null ||
        r.losses < Relief.every ||
        battle(level)?.missionFor(level) == null) {
      return false;
    }
    r.eased.add('mission');
    return true;
  }

  bool easeRule(int level, String code) {
    final r = relief[level], s = battle(level);
    if (r == null || r.left <= 0 || s == null) return false;
    if (!s.hardships.containsKey(code)) return false;
    r.eased.add(code);
    return true;
  }

  bool redraw(int level) {
    final r = relief[level], s = generated[level];
    if (r == null || r.left <= 0 || s?.lanes == null) return false;
    r.rolls++;
    generated[level] = s!.withLanes(
      LaneMap.draw(level, roll: r.rolls, gates: s.laneGates),
    );
    return true;
  }

  void _countLoss(int level, int earned) {
    if (earned > 0) {
      relief.remove(level);
    } else if (generated.containsKey(level) &&
        (!stars.containsKey(level) ||
            battle(level)?.missionFor(level) != null)) {
      relief.putIfAbsent(level, Relief.new).losses++;
    }
  }
}
