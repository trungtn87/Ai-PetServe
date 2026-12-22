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
  pierce(TowerType.gun, 'Xuyên giáp', 'Bỏ qua 4 / 7 / 10 giáp.', 0xfffacc15),
  chain(
    TowerType.gun,
    'Điện chuỗi',
    'Nảy sang 1 / 2 / 3 robot gần đó. Gấp đôi vào khiên.',
    0xff409cff,
  ),
  cluster(
    TowerType.cannon,
    'Chùm',
    'Thêm 3 / 5 / 7 bom nhỏ, mỗi bom bằng 20% sát thương.',
    0xffffdc80,
  ),
  fire(
    TowerType.cannon,
    'Cháy',
    'Đốt 5 / 8 / 12 máu mỗi giây trong 4 giây, chặn sửa chữa.',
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
    'Giòn',
    'Robot bị chậm nhận thêm 15 / 25 / 35% sát thương.',
    0xffff85dc,
  ),
  twin(
    TowerType.antiAir,
    'Tên lửa đôi',
    'Bắn thêm mục tiêu thứ hai với 100 / 110 / 120% sát thương.',
    0xffbef264,
  ),
  burst(
    TowerType.antiAir,
    'Nổ trên không',
    'Nổ lan 1 ô vào nhóm bay với 50 / 75 / 100% sát thương.',
    0xfffb7185,
  ),
  ion(TowerType.beam, 'Ion', 'Gấp 2 / 3 / 4 lần vào khiên.', 0xffc084fc),
  split(
    TowerType.beam,
    'Chẻ',
    'Thêm một tia vào cột cạnh với 50 / 65 / 80% sức.',
    0xff67e8f9,
  ),
  surge(TowerType.coil, 'Quá áp', 'Giữ chân 0,3 / 0,5 / 0,7 giây.', 0xffabffed),
  capacitor(
    TowerType.coil,
    'Tụ điện',
    'Mỗi robot hạ được tăng 10 / 15 / 20% sát thương phát sau.',
    0xffffad43,
  ),
  penetrator(
    TowerType.mortar,
    'Đạn xuyên',
    'Bỏ qua 5 / 8 / 12 giáp.',
    0xffffe9c9,
  ),
  smoke(
    TowerType.mortar,
    'Bom khói',
    'Làm chậm 20 / 30 / 40% trong 3 giây.',
    0xffadbfee,
  );

  const Module(this.owner, this.label, this.description, this.color);
  final TowerType owner;
  final String label, description;
  final int color;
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
          : '+10% sát thương mỗi cấp.',
    ),
    Upgrade(
      Category.ammo,
      t.name,
      'Đạn chính · ${t.label}',
      cap: 5,
      body: 2,
      after: towerUnlock[t]!,
      description: switch (t) {
        TowerType.gun || TowerType.ice => 'Thêm 1 hàng tầm bắn mỗi cấp.',
        TowerType.cannon ||
        TowerType.mortar => 'Giảm 0,1 giây giữa hai phát mỗi cấp.',
        TowerType.antiAir ||
        TowerType.coil => 'Giảm 1 nhịp (1/30 giây) giữa hai phát mỗi cấp.',
        TowerType.beam => 'Tăng công suất nhanh hơn 10% mỗi cấp.',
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
        Skill.repair => 'Hồi 15–35% máu tường. Hồi chiêu 60 giây.',
        Skill.emp => 'Phá mọi khiên và dừng robot 1,5–3,5 giây. Hồi 50 giây.',
      },
    ),
  for (final m in Mutation.values)
    Upgrade(
      Category.tech,
      m.name,
      switch (m) {
        Mutation.armor => 'Đạn xuyên giáp cải tiến',
        Mutation.shield => 'Khiên cho tường',
        Mutation.resist => 'Băng sâu',
        Mutation.divide => 'Hủy lõi',
        Mutation.scatter => 'Đạn chùm rộng',
        Mutation.flank => 'Bệ trượt',
      },
      cap: 3,
      description: switch (m) {
        Mutation.armor => 'Súng máy bỏ qua thêm 1 giáp mỗi cấp.',
        Mutation.shield => 'Đầu mỗi đợt thêm 40 khiên tường mỗi cấp.',
        Mutation.resist => 'Băng làm chậm robot miễn chậm thêm 10% mỗi cấp.',
        Mutation.divide => 'Mỗi cấp thêm 15% cơ hội chặn chia đôi.',
        Mutation.scatter => 'Pháo tăng bán kính nổ 10% mỗi cấp.',
        Mutation.flank => 'Mỗi cấp thêm 1 lần dời miễn phí lúc nghỉ. Cấp 3 dời giữa đợt chỉ 10 điện.',
      },
    ),
  for (final s in Passive.values)
    Upgrade(
      Category.passive,
      s.name,
      s.label,
      cap: s.cap,
      description: switch (s) {
        Passive.wall => '+10% máu tường mỗi cấp.',
        Passive.battery => '+25 điện đầu trận mỗi cấp.',
        Passive.generator => '+0,5 điện mỗi giây mỗi cấp.',
        Passive.turret => 'Mở ô ở hàng 13, cột 2 rồi cột 6.',
        Passive.recovery => 'Giảm 5% thời gian hồi kỹ năng mỗi cấp.',
      },
    ),
];
