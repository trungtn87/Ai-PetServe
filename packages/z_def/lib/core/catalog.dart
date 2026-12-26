import 'config.dart';
import 'evolution.dart';
import 'progress.dart';

const skillUnlock = {Skill.strike: 0, Skill.repair: 2, Skill.emp: 5};
String unlockLabel(int level, Progress p, {bool result = false}) => [
  for (final e in towerUnlock.entries)
    if (e.value == level && (!result || p.owns(e.key)))
      if (parents[e.key] case (final t, final rank)
          when !result && p.level(t) < rank)
        '${e.key.label} (cần ${t.label} cấp $rank)'
      else
        e.key.label,
  for (final e in skillUnlock.entries)
    if (e.value == level) e.key.label,
  if (level == towerUnlock[TowerType.mortar] &&
      (result
          ? p.towerLimit == 5
          : TowerType.values
                    .take(7)
                    .where((t) => t != TowerType.mortar)
                    .every(p.owns) &&
                p.level(TowerType.cannon) >= 5))
    'Khe tháp thứ 5',
  if (stageOf(level) == 5) 'Chương ${chapterOf(level) + 1}',
  if ((level > 5 ||
          result &&
              towerUnlock.entries.any(
                (e) => e.value == level && !p.owns(e.key),
              )) &&
      stageOf(level) != 5)
    'Bài ${stageOf(level) + 1}',
].join(' · ');

enum Module {
  pierce(
    TowerType.gun,
    'Đạn xuyên giáp',
    'Bỏ qua 4 / 7 / 10 giáp.',
    0xfffacc15,
  ),
  chain(
    TowerType.gun,
    'Đạn nảy',
    'Nảy sang 1 / 2 / 3 quái gần đó. Gây gấp đôi sát thương lên màng nhầy.',
    0xff409cff,
  ),
  cluster(
    TowerType.cannon,
    'Đạn chùm',
    'Thêm 3 / 5 / 7 mảnh đạn, mỗi mảnh bằng 20% sát thương.',
    0xffffdc80,
  ),
  fire(
    TowerType.cannon,
    'Đạn cháy',
    'Đốt 5 / 8 / 12 máu mỗi giây trong 4 giây, ngăn hồi máu.',
    0xffff6020,
  ),
  freeze(
    TowerType.ice,
    'Đóng băng',
    'Mỗi 8 giây giữ chân 1 / 1,5 / 2 giây.',
    0xffa5f3fc,
  ),
  brittle(
    TowerType.ice,
    'Giòn lạnh',
    'Quái bị chậm nhận thêm 15 / 25 / 35% sát thương.',
    0xffff85dc,
  ),
  twin(
    TowerType.antiAir,
    'Quạt đôi',
    'Bắn thêm mục tiêu thứ hai với 100 / 110 / 120% sát thương.',
    0xffbef264,
  ),
  burst(
    TowerType.antiAir,
    'Luồng xoáy',
    'Lốc lan 1 ô trong bầy mắt bay với 50 / 75 / 100% sát thương.',
    0xfffb7185,
  ),
  ion(
    TowerType.beam,
    'Laser phá màng',
    'Sát thương lên màng nhầy gấp 2 / 3 / 4 lần.',
    0xffc084fc,
  ),
  split(
    TowerType.beam,
    'Tách tia',
    'Thêm một tia vào cột cạnh với 50 / 65 / 80% sức.',
    0xff67e8f9,
  ),
  surge(
    TowerType.coil,
    'Giật choáng',
    'Giữ chân 0,3 / 0,5 / 0,7 giây.',
    0xffabffed,
  ),
  capacitor(
    TowerType.coil,
    'Tụ điện',
    'Mỗi quái hạ được tăng 10 / 15 / 20% sát thương phát sau.',
    0xffffad43,
  ),
  penetrator(
    TowerType.mortar,
    'Đầu nổ xuyên',
    'Bỏ qua 5 / 8 / 12 giáp.',
    0xffffe9c9,
  ),
  smoke(
    TowerType.mortar,
    'Khói mù',
    'Làm chậm 20 / 30 / 40% trong 3 giây.',
    0xffadbfee,
  ),
  toxin(
    TowerType.spore,
    'Độc đậm đặc',
    'Sát thương mỗi lớp +10 / 20 / 30%.',
    0xffb8ed66,
  ),
  spores(
    TowerType.spore,
    'Vòi phun dài',
    'Tầm phun +1 / 2 / 3 hàng.',
    0xffb779ed,
  ),
  knot(TowerType.vine, 'Khóa cáp', 'Trói lâu hơn 10 / 20 / 30%.', 0xff81c75a),
  barb(TowerType.vine, 'Móc thép', 'Sát thương +20 / 40 / 60%.', 0xffd4a65a),
  silt(
    TowerType.swamp,
    'Axit mạnh',
    'Sát thương axit +10 / 20 / 30%.',
    0xffc6a268,
  ),
  bog(
    TowerType.swamp,
    'Axit đặc',
    'Chậm thêm 3 / 6 / 9 điểm phần trăm.',
    0xff81bbb2,
  ),
  lens(
    TowerType.seer,
    'Kính khuếch đại',
    'Mức soi thêm 4 / 7 / 10 điểm phần trăm.',
    0xffffb3d9,
  ),
  gap(
    TowerType.seer,
    'Soi khe giáp',
    'Con bị soi mất 3 / 5 / 8 giáp.',
    0xffb0e36a,
  ),
  wideBlast(
    TowerType.jar,
    'Bình nén',
    'Nổ rộng thêm 0,2 / 0,4 / 0,6 ô.',
    0xffffcf5c,
  ),
  glue(
    TowerType.jar,
    'Bình keo',
    'Quái trúng nổ chậm 20 / 30 / 40% trong 3 giây.',
    0xff8fd6ff,
  ),
  fangs(
    TowerType.kennel,
    'Răng lửa',
    'Đốt 5 / 8 / 12 máu mỗi giây trong 4 giây, ngăn hồi máu.',
    0xffff7a3c,
  ),
  packCell(
    TowerType.kennel,
    'Pin lớn',
    'Giữ chân lâu hơn 15 / 30 / 45%.',
    0xff7dffb0,
  );

  const Module(this.owner, this.label, this.description, this.color);
  final TowerType owner;
  final String label, description;
  final int color;

  String atRank(int rank) => description.replaceFirstMapped(
    RegExp(r'(\d+(?:,\d+)?) / (\d+(?:,\d+)?) / (\d+(?:,\d+)?)'),
    (match) => match[rank]!,
  );
}

final catalog = <Upgrade>[
  for (final t in TowerType.values) ...[
    Upgrade(
      Category.tower,
      t.name,
      t.label,
      cap: 10,
      after: towerUnlock[t]!,
      description: t == TowerType.ice
          ? 'Chậm 40–60%, rộng thêm 2 cột từ cấp 6. Giữ chậm lâu hơn mỗi cấp.'
          : t == TowerType.seer
          ? '+1 điểm phần trăm mức soi và +10% sát thương mỗi cấp.'
          : '+10% sát thương mỗi cấp.',
    ),
    Upgrade(
      Category.ammo,
      t.name,
      'Đòn chính · ${t.label}',
      cap: 5,
      body: 2,
      after: towerUnlock[t]!,
      description: switch (t) {
        TowerType.gun || TowerType.ice => 'Thêm 1 hàng tầm bắn mỗi cấp.',
        TowerType.cannon ||
        TowerType.mortar => 'Giảm 0,1 giây giữa hai phát mỗi cấp.',
        TowerType.antiAir ||
        TowerType.coil => 'Giảm 1 nhịp (1/30 giây) giữa hai phát mỗi cấp.',
        TowerType.spore ||
        TowerType.vine => 'Giảm 0,1 giây giữa hai đòn mỗi cấp.',
        TowerType.swamp => 'Sát thương axit +10% mỗi cấp.',
        TowerType.beam => 'Tích nhiệt nhanh hơn 10% mỗi cấp.',
        TowerType.seer => 'Mức soi thêm 2 điểm phần trăm mỗi cấp.',
        TowerType.jar => 'Giảm 0,1 giây giữa hai lượt thả mỗi cấp.',
        TowerType.kennel => 'Sạc nhanh hơn 0,2 giây mỗi cấp.',
      },
    ),
  ],
  for (final m in Module.values)
    Upgrade(
      Category.module,
      m.name,
      m.label,
      cap: 3,
      after: towerUnlock[m.owner]!,
      owner: m.owner,
      body: m.index.isEven ? 4 : 6,
      description: '${m.owner.label} · ${m.description}',
    ),
  for (final s in Skill.values)
    Upgrade(
      Category.active,
      s.name,
      s.label,
      cap: 5,
      after: skillUnlock[s]!,
      description: switch (s) {
        Skill.strike =>
          '80 sát thương, thêm 10 mỗi cấp. Cấp 5 trúng 2 hàng. Hồi 40 giây.',
        Skill.repair => 'Hồi 15–35% máu tường thép. Hồi chiêu 60 giây.',
        Skill.emp =>
          'Phá mọi màng nhầy và dừng quái 1,5–3,5 giây. Hồi 50 giây.',
      },
    ),
  for (final m in Mutation.values)
    Upgrade(
      Category.tech,
      m.name,
      switch (m) {
        Mutation.armor => 'Đạn cứng',
        Mutation.shield => 'Tường phủ khiên',
        Mutation.resist => 'Lạnh sâu',
        Mutation.divide => 'Ngăn tách đôi',
        Mutation.scatter => 'Nổ rộng',
        Mutation.flank => 'Ray trượt',
      },
      cap: 3,
      description: switch (m) {
        Mutation.armor => 'Súng liên thanh bỏ qua thêm 1 giáp mỗi cấp.',
        Mutation.shield => 'Đầu mỗi đợt thêm 40 khiên tường thép mỗi cấp.',
        Mutation.resist =>
          'Súng băng làm chậm thêm 10% mỗi cấp với quái có Kháng lạnh.',
        Mutation.divide => 'Mỗi cấp thêm 15% cơ hội chặn tách đôi.',
        Mutation.scatter => 'Đại bác tăng bán kính nổ 10% mỗi cấp.',
        Mutation.flank => 'Mỗi cấp thêm 1 lần dời miễn phí lúc nghỉ. Cấp 3 dời giữa đợt chỉ 10 năng lượng.',
      },
    ),
  for (final s in Passive.values)
    Upgrade(
      Category.passive,
      s.name,
      s.label,
      cap: s.cap,
      description: switch (s) {
        Passive.wall => '+10% máu tường thép mỗi cấp.',
        Passive.battery => '+25 năng lượng đầu trận mỗi cấp.',
        Passive.generator => '+0,5 năng lượng mỗi giây mỗi cấp.',
        Passive.turret => 'Mở ô ở hàng 13, cột 2 rồi cột 6.',
        Passive.recovery => 'Giảm 5% thời gian hồi kỹ năng mỗi cấp.',
      },
    ),
];
