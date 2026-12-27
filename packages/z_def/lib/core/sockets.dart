part of 'progress.dart';

/// Lõi trùm đang lắp ở một tháp.
typedef TowerCore = ({BossKind kind, int level});

abstract final class CoreSlot {
  static const most = 3;

  /// Lõi và linh kiện để lên từng cấp.
  static const cores = [1, 2, 3], parts = [200, 400, 800];

  /// Sức của lõi theo cấp, so với cấp 2.
  static const strength = [.6, 1.0, 1.6];

  /// Tổng số lõi nằm trong tháp ở cấp [level].
  static int held(int level) => level * (level + 1) ~/ 2;

  /// Nữ chúa: mỗi bọ cắn bằng bao nhiêu giây bắn của tháp.
  static const bite = 1.4;

  /// Mắt chúa: phát thứ tư đau thêm bao nhiêu lần.
  static const crit = 1.4;

  /// Khổng lồ độc: axit thêm bao nhiêu phần đòn trúng.
  static const acid = .4;

  /// Chó ba đầu: mỗi con bên cạnh chịu bao nhiêu phần đòn trúng.
  static const spill = .15;

  /// Súng băng không gây sát thương nên mỗi giây có một cú chạm lạnh.
  static const chill = 40;
}

extension CoreText on BossKind {
  String coreEffect(int level) {
    final k = CoreSlot.strength[level - 1];
    String comma(double v) =>
        v.toStringAsFixed(1).replaceFirst('.', ',').replaceFirst(',0', '');
    return switch (this) {
      BossKind.queen =>
        'Cứ 8 giây thả 3 bọ cắn con khỏe nhất trong tầm, mỗi con bằng ${comma(CoreSlot.bite * k)} giây bắn',
      BossKind.eye =>
        'Phát thứ tư trúng yếu điểm, đau gấp ${comma(1 + CoreSlot.crit * k)} lần',
      BossKind.giant =>
        'Đòn trúng ngấm axit, mất thêm ${(CoreSlot.acid * k * 100).round()}%, bỏ qua giáp và màng nhầy',
      BossKind.hound =>
        'Đòn trúng văng lửa sang 2 con bên cạnh, mỗi con ${(CoreSlot.spill * k * 100).round()}%',
    };
  }
}

/// Lắp, nâng và tháo lõi. Lõi trong tháp tính là đang dùng, tháo ra thì về đủ;
/// linh kiện không trả lại.
extension CoreSlots on Progress {
  bool get coresOpen => BossKind.values.any((k) => coresEarned(k) > 0);
  int coresHeld(BossKind kind) => fitted.values.fold(
    0,
    (n, c) => n + (c.kind == kind ? CoreSlot.held(c.level) : 0),
  );

  /// Cấp sẽ có nếu bấm lắp hoặc nâng [kind]; null khi đã kịch.
  int? nextCore(TowerType type, BossKind kind) {
    final now = fitted[type];
    if (now == null || now.kind != kind) return 1;
    return now.level == CoreSlot.most ? null : now.level + 1;
  }

  List<String> coreNeeds(TowerType type, BossKind kind) {
    final next = nextCore(type, kind);
    if (next == null) return const [];
    final cost = CoreSlot.cores[next - 1], price = CoreSlot.parts[next - 1];
    return [
      if (!owns(type)) 'mở ${type.label}',
      if (cores(kind) < cost) '${cost - cores(kind)} lõi ${kind.label}',
      if (parts < price) '${price - parts} linh kiện',
    ];
  }

  bool fitCore(TowerType type, BossKind kind) {
    final next = nextCore(type, kind);
    if (next == null || coreNeeds(type, kind).isNotEmpty) return false;
    parts -= CoreSlot.parts[next - 1];
    fitted[type] = (kind: kind, level: next);
    return true;
  }

  bool dropCore(TowerType type) => fitted.remove(type) != null;

  /// Lắp xong thì có thiếu lõi cho việc khác không. Chỉ nhắc, không chặn.
  String? coreWarning(TowerType type, BossKind kind) {
    final next = nextCore(type, kind);
    if (next == null) return null;
    final spend = CoreSlot.cores[next - 1];
    final left = cores(kind) - spend;
    if (left < 0) return null;
    final rig = Rig.values.where((r) => r.core == kind).firstOrNull;
    if (rig != null && !hangar.owns(rig) && left == 0) {
      return '${rig.label} còn cần 1 lõi ${kind.label}';
    }
    final spare = BossKind.values.fold(0, (n, k) => n + cores(k)) - spend;
    if (spare < Fusion.cores &&
        Fusion.values.any((f) => hasParents(f) && !recipes.contains(f))) {
      return 'Ghép tháp còn cần ${Fusion.cores} lõi, lắp xong còn $spare';
    }
    return null;
  }

  /// Mục hỏng hoặc quá số lõi đang có thì bỏ riêng mục đó.
  void readFitted(Object? data, {bool battleCopy = false}) {
    if (data is! Map<String, dynamic>) return;
    for (final e in data.entries) {
      final type = TowerType.values.asNameMap()[e.key];
      if (type == null || !owns(type)) continue;
      if (e.value case [final String name, final int level]
          when level >= 1 && level <= CoreSlot.most) {
        final kind = BossKind.values.asNameMap()[name];
        // Bản chép nội bộ đã kiểm lõi khi mở bản lưu, không mang bản đồ khu.
        if (kind == null || !battleCopy && cores(kind) < CoreSlot.held(level)) {
          continue;
        }
        fitted[type] = (kind: kind, level: level);
      }
    }
  }
}
