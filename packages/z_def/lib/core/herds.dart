import 'config.dart';

enum Herd {
  bomb('Bọc nổ', 'Chết nổ lan, chạm tường mất 40 máu', 'Dùng đại bác hạ từ xa'),
  eater(
    'Kẻ ăn sắt',
    'Mỗi xác gần bên tăng 20% máu, tối đa 5 lần',
    'Dồn đại bác hạ trước',
  ),
  skater(
    'Trượt băng',
    'Đứng 2 giây rồi lao nhanh gấp ba trong 1 giây',
    'Đặt súng băng chặn đường',
  ),
  crab(
    'Cua băng',
    'Băng đỡ 70% đạn cho quái phía sau',
    'Dùng súng cối phá băng gấp đôi',
  ),
  shroom(
    'Nấm xác',
    'Sau 4 giây sống lại một lần với nửa máu',
    'Kết liễu bằng độc, cối hoặc hũ',
  ),
  slug('Sên nhớt', 'Quái sau lưng đi nhanh thêm 35%', 'Dùng cối đánh cả hàng'),
  chain(
    'Cặp xích',
    'Chia đôi sát thương, mất bạn chạy nhanh thêm 50%',
    'Làm chậm cả hai bằng băng',
  ),
  lava(
    'Cầu dung nham',
    'Lăn càng lâu càng nhanh',
    'Dùng băng để nó lăn lại từ đầu',
  ),
  ghost(
    'Bóng ma',
    'Trên hàng 9 chỉ mắt thần, laser và điện nhắm được',
    'Đánh dấu để mọi tháp cùng bắn',
  ),
  spider(
    'Nhện tơ',
    'Trói tháp gần nhất 2 giây, lần đầu ở giây thứ 4 rồi mỗi 8 giây',
    'Dùng mắt thần đánh dấu',
  );

  const Herd(this.label, this.rule, this.tip);
  final String label, rule, tip;
  static const zones = [
    [bomb, eater],
    [skater, crab],
    [shroom, slug],
    [chain, lava],
    [ghost, spider],
  ];
  int get zone => zones.indexWhere((pair) => pair.contains(this));
  static const _damage = [
    {
      TowerType.coil: .3,
      TowerType.beam: .5,
      TowerType.cannon: 1.6,
      TowerType.mortar: 1.6,
    },
    {
      TowerType.beam: .25,
      TowerType.coil: .5,
      TowerType.cannon: .45,
      TowerType.ice: 2.5,
      TowerType.mortar: 1.7,
      TowerType.jar: 1.8,
    },
    {
      TowerType.gun: .6,
      TowerType.cannon: .3,
      TowerType.coil: .6,
      TowerType.beam: .6,
      TowerType.mortar: 2.2,
      TowerType.kennel: 2.2,
      TowerType.seer: 2.0,
    },
    {
      TowerType.beam: .3,
      TowerType.coil: .4,
      TowerType.cannon: .45,
      TowerType.mortar: .8,
      TowerType.ice: 4.0,
      TowerType.jar: 2.2,
    },
    {
      TowerType.coil: .3,
      TowerType.beam: .5,
      TowerType.cannon: .7,
      TowerType.kennel: 2.4,
      TowerType.seer: 3.0,
      TowerType.mortar: 1.4,
    },
  ];
  double factor(TowerType type) => _damage[zone][type] ?? 1;
  List<TowerType> ranked({required bool fear}) {
    final types = TowerType.values.toList()
      ..sort((a, b) {
        final diff = factor(a).compareTo(factor(b));
        return diff == 0
            ? a.index.compareTo(b.index)
            : fear
            ? -diff
            : diff;
      });
    return types.take(2).toList();
  }

  static (RobotType, Herd?) choose(
    int chapter,
    int share,
    int wave,
    int i,
    RobotType type,
  ) {
    if (share <= 0 || chapter < 6) return (type, null);
    final zone = BossKind.zone(chapter);
    if (type == RobotType.flying &&
        (i * 53 + wave * 7) % 100 >= const [25, 100, 10, 20, 70][zone]) {
      type = RobotType.soldier;
    }
    if ((i * 37 + wave * 11) % 100 >= share) return (type, null);
    return (
      type,
      switch (type) {
        RobotType.soldier || RobotType.runner => zones[zone].first,
        RobotType.heavy ||
        RobotType.breaker ||
        RobotType.shielder => zones[zone].last,
        _ => null,
      },
    );
  }
}
