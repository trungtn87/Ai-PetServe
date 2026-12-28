import 'config.dart';

enum Doctrine {
  slayer(
    2,
    'Diệt trùm',
    'Thêm 30% sát thương lên đầu đàn, trùm và bộ phận trùm',
    'Giảm 5% lên quái khác',
  ),
  range(4, 'Đánh xa', 'Thêm 14% sát thương ở hàng 1–7', 'Giảm 9% ở hàng 8–13'),
  mechanic(
    6,
    'Thợ máy',
    'Máy của khu nạp trong 14 giây',
    'Không kích, Vá tường, Xung điện hồi lâu hơn 30%',
  ),
  elite(
    8,
    'Ít mà tinh',
    'Đội tối đa 4 loại tháp gây thêm 11% sát thương',
    'Từ 5 loại giảm 6%',
  ),
  focus(
    10,
    'Dồn hỏa lực',
    'Siêu tháp gây thêm 50% sát thương',
    'Tháp khác giảm 6%',
  ),
  capital(
    14,
    'Vốn sớm',
    'Thêm 75 năng lượng đầu trận',
    'Hạ quái nhận ít hơn 15% năng lượng',
  ),
  burst(
    16,
    'Bùng liên hồi',
    'Bùng sức hồi trong 13 giây',
    'Tốn thêm 10% năng lượng',
  ),
  counter(
    18,
    'Phản công',
    'Tường dưới 60% gây thêm 35% sát thương',
    'Tường trên 90% giảm 5% sát thương',
  );

  const Doctrine(this.level, this.label, this.gain, this.loss);
  final int level;
  final String label, gain, loss;
}

enum TowerPaint {
  bronze(3, 'Đồng cổ', [
    0.837,
    0.468,
    -0.278,
    0.021,
    0.78,
    0.102,
    0.241,
    0.002,
    0.517,
  ]),
  frost(5, 'Băng xanh', [
    0.558,
    0.278,
    0.028,
    0.104,
    0.941,
    0.035,
    0.126,
    0.424,
    0.767,
  ]),
  fire(7, 'Đỏ lửa', [
    0.925,
    0.386,
    0.039,
    0.066,
    0.691,
    0.022,
    0.06,
    0.2,
    0.44,
  ]),
  forest(9, 'Rừng sâu', [
    0.463,
    0.231,
    0.023,
    0.104,
    0.946,
    0.035,
    0.071,
    0.237,
    0.429,
  ]),
  violet(11, 'Tím đêm', [
    0.683,
    0.285,
    0.029,
    0.065,
    0.673,
    0.022,
    0.105,
    0.353,
    0.777,
  ]),
  sand(13, 'Cát vàng', [
    0.819,
    0.483,
    0.049,
    0.124,
    1,
    0.042,
    0.081,
    0.27,
    0.405,
  ]),
  steel(15, 'Thép trắng', [
    0.375,
    0.768,
    0.077,
    0.233,
    0.932,
    0.079,
    0.24,
    0.806,
    0.235,
  ]),
  neon(17, 'Hồng neon', [
    1.027,
    0.355,
    0.036,
    0.059,
    0.709,
    0.02,
    0.09,
    0.302,
    0.815,
  ]),
  turquoise(19, 'Ngọc lam', [
    0.48,
    0.2,
    0.02,
    0.102,
    1.063,
    0.035,
    0.095,
    0.32,
    0.704,
  ]),
  coal(20, 'Than đen', [
    0.254,
    0.332,
    0.033,
    0.099,
    0.487,
    0.033,
    0.107,
    0.359,
    0.204,
  ]),
  invert(21, 'Đảo màu', [
    -0.653,
    1.501,
    0.151,
    0.447,
    0.401,
    0.151,
    0.447,
    1.501,
    -0.949,
  ]),
  emerald(22, 'Lục bảo', [
    -0.021,
    -0.071,
    1.093,
    0.37,
    0.869,
    -0.239,
    -0.653,
    1.502,
    0.151,
  ]),
  ruby(23, 'Hồng ngọc', [
    0.447,
    1.501,
    -0.949,
    0.056,
    0.561,
    0.383,
    1.079,
    -0.072,
    -0.007,
  ]),
  gold(24, 'Hoàng kim', [
    0.786,
    0.748,
    0.075,
    0.178,
    1.049,
    0.06,
    0.072,
    0.241,
    0.205,
  ]);

  const TowerPaint(this.level, this.label, this.rgb);
  final int level;
  final String label;
  final List<double> rgb;

  // Ba hàng RGB, không đổi alpha. Độ mờ đặt tháp áp ngay trên Paint.
  List<double> get matrix => [
    for (var i = 0; i < 9; i += 3) ...[rgb[i], rgb[i + 1], rgb[i + 2], 0, 0],
    0,
    0,
    0,
    1,
    0,
  ];
}

typedef CommandLevel = ({int level, int within, int required});

CommandLevel commandLevel(int xp) {
  var level = 1;
  while (level < 24) {
    final required = 300 + 60 * level;
    if (xp < required) return (level: level, within: xp, required: required);
    xp -= required;
    level++;
  }
  return (level: 24 + xp ~/ 1740, within: xp % 1740, required: 1740);
}

String? rewardAt(int level) {
  if (level == 12) return 'Ô học thuyết thứ hai';
  for (final d in Doctrine.values) {
    if (d.level == level) return 'Học thuyết ${d.label}';
  }
  for (final p in TowerPaint.values) {
    if (p.level == level) return 'Sơn ${p.label}';
  }
  return null;
}

class CommandProgress {
  int _xp = 0;
  int get xp => _xp;
  int get level => commandLevel(xp).level;
  int get slots => level >= 12 ? 2 : 1;
  bool backfilled = false, unseen = false;
  // Khi chỉ đổi schema, giữ nguyên các khóa của bản cũ nếu toàn bộ
  // trạng thái Chỉ huy vẫn suy ra được từ tiến trình.
  bool _inferred = false;
  bool get implicit =>
      _inferred && backfilled && _doctrines.isEmpty && _paints.isEmpty;
  void persist() => _inferred = false;
  final _doctrines = <Doctrine>{};
  final _paints = <TowerType, TowerPaint>{};
  Set<Doctrine> get doctrines => Set.unmodifiable(_doctrines);
  TowerPaint? paint(TowerType t) => _paints[t];

  void earn(int amount) {
    if (amount <= 0) return;
    persist();
    final old = level;
    _xp += amount;
    if (old < 24 && old < level) unseen = true;
  }

  void battle(bool won) => earn(won ? 100 : 40);
  void hunt(int defeated) => earn(60 * defeated);

  bool toggle(Doctrine d) {
    if (_doctrines.remove(d)) return true;
    if (d.level > level || _doctrines.length >= slots) return false;
    return _doctrines.add(d);
  }

  bool applyPaint(TowerType tower, TowerPaint? paint) {
    if (paint == null) {
      _paints.remove(tower);
    } else {
      if (paint.level > level) return false;
      _paints[tower] = paint;
    }
    return true;
  }

  Map<String, dynamic> toJson() => {
    'xp': xp,
    'doctrines': [for (final d in _doctrines) d.name],
    'paints': {for (final e in _paints.entries) e.key.name: e.value.name},
    if (backfilled) 'backfilled': true,
    if (unseen) 'unseen': true,
  };

  void read(Object? raw, int cleared) {
    if (raw is! Map || raw['xp'] is! int || (raw['xp'] as int) < 0) {
      backfilled = cleared > 0;
      earn(cleared * 100);
      _inferred = raw == null;
      return;
    }
    _xp = raw['xp'] as int;
    backfilled = raw['backfilled'] == true;
    unseen = raw['unseen'] == true;
    if (raw['doctrines'] case final List names) {
      for (final name in names) {
        final d = Doctrine.values.where((d) => d.name == name).firstOrNull;
        if (d != null && !_doctrines.contains(d)) toggle(d);
        if (_doctrines.length == slots) break;
      }
    }
    if (raw['paints'] case final Map colors) {
      for (final t in TowerType.values) {
        final p = TowerPaint.values
            .where((p) => p.name == colors[t.name])
            .firstOrNull;
        if (p != null) applyPaint(t, p);
      }
    }
  }
}
