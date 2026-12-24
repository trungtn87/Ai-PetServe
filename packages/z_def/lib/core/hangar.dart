part of 'progress.dart';

typedef PilotPay = ({int parts, bool first, bool full, int left});

extension MechGarage on Progress {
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
    final full = hangar.left(now) > 0;
    final reward = Hangar.reward(
      floor: floor,
      kills: kills,
      first: first,
      full: full,
    );
    final today = Hangar.dayOf(now);
    if (hangar.day != today) {
      hangar
        ..day = today
        ..runs = 0;
    }
    hangar.runs++;
    if (first) hangar.floor++;
    parts += reward;
    return (parts: reward, first: first, full: full, left: hangar.left(now));
  }
}
