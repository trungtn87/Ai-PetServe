import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/catalog.dart';
import '../core/evolution.dart';
import '../core/config.dart';
import '../core/progress.dart';
import 'palette.dart';
import 'board_painter.dart' show TowerIcon;

import '../core/game.dart' show Tower, Enhancements;

class EvolutionTree extends StatefulWidget {
  const EvolutionTree({
    super.key,
    required this.progress,
    required this.items,
    required this.onChanged,
    this.start,
  });
  final Progress progress;
  final List<Upgrade> items;
  final VoidCallback onChanged;
  final String? start;

  @override
  State<EvolutionTree> createState() => _TreeState();
}

class _TreeState extends State<EvolutionTree>
    with SingleTickerProviderStateMixin {
  Progress get p => widget.progress;
  late final labels = [
    for (final t in TowerType.values) t.label,
    'Căn cứ',
    'Kỹ năng',
    'Nghiên cứu quái',
    if (p.unlockedChapter >= 22) 'Ghép nguyên tố',
  ];
  static const icons = [
    Icons.track_changes,
    Icons.circle,
    Icons.ac_unit,
    Icons.air,
    Icons.highlight,
    Icons.bolt,
    Icons.local_fire_department,
    Icons.science,
    Icons.phishing,
    Icons.opacity,
    Icons.factory,
    Icons.auto_awesome,
    Icons.biotech,
    Icons.hub,
  ];
  late final tabs = TabController(
    length: labels.length,
    vsync: this,
    initialIndex: initialTab(),
  );
  int get garden => TowerType.values.length;
  int tabOf(Upgrade u) =>
      u.tower?.index ??
      switch (u.category) {
        Category.passive => garden,
        Category.active => garden + 1,
        _ => garden + 2,
      };
  Iterable<Upgrade> items(int i) => widget.items.where((u) => tabOf(u) == i);
  bool ready(int i) {
    if (items(i).any((u) => u.cost(p) != null && u.cost(p)! <= p.parts)) {
      return true;
    }
    final t = TowerType.values.elementAtOrNull(i);
    if (i == garden + 3) return Fusion.values.any(p.canLearn);
    if ((p.mastery[t]?.pending ?? 0) > 0) return true;
    if (t != null && p.apexNeeds(t).isEmpty && p.parts >= p.apexPrice(t)) {
      return true;
    }
    return i <= garden &&
        p.canRefine(t) &&
        p.parts >= refinePrice(p.refinement(t));
  }

  int initialTab() {
    final start = widget.items.where((u) => u.id == widget.start).firstOrNull;
    if (start != null) return tabOf(start);
    return labels.indexed.map((e) => e.$1).where(ready).firstOrNull ?? 0;
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  void change() {
    setState(() {});
    widget.onChanged();
  }

  Color color(int i) => i < garden
      ? (p.owns(TowerType.values[i])
            ? GcColors.tower(TowerType.values[i])
            : GcColors.textMuted)
      : [GcColors.core, GcColors.energy, GcColors.mutation, GcColors.core][i -
            garden];
  @override
  Widget build(BuildContext context) => Column(
    children: [
      TabBar(
        controller: tabs,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        indicatorColor: GcColors.pulse,
        labelPadding: const EdgeInsets.symmetric(horizontal: 12),
        tabs: [
          for (final (i, label) in labels.indexed)
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icons[i], size: 18, color: color(i)),
                  const SizedBox(width: 6),
                  Text(label, style: TextStyle(color: color(i))),
                  if (ready(i))
                    const Padding(
                      padding: EdgeInsets.only(left: 5),
                      child: Icon(
                        Icons.circle,
                        semanticLabel: 'Có thể nâng',
                        size: 9,
                        color: GcColors.energy,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      Expanded(
        child: TabBarView(
          controller: tabs,
          children: [for (int i = 0; i < labels.length; i++) page(i)],
        ),
      ),
    ],
  );
  Widget page(int i) {
    final t = TowerType.values.elementAtOrNull(i);
    final accent = color(i);
    return ListView(
      key: PageStorageKey(i),
      padding: const EdgeInsets.all(12),
      children: [
        if (t != null) header(t, accent),
        for (final u in items(i)) upgrade(u, accent),
        if (i <= garden) refine(t, accent),
        if (t != null && p.sockets > 0) ...[
          sockets(t, accent),
          mastery(t, accent),
        ],
        if (t != null) apex(t, accent),
        if (i == garden && p.sockets > 0) inventory(accent),
        if (i == garden + 3)
          for (final f in Fusion.values) recipe(f, accent),
      ],
    );
  }

  Widget inventory(Color accent) {
    final unique = <Gem>[];
    for (final g in p.gems) {
      if (!unique.any(g.matches)) unique.add(g);
    }
    return panel(accent, [
      title('Kho ngọc · ${p.gems.length} ngọc trống', accent),
      const Text(
        'Ghép 3 ngọc giống nhau để tăng một bậc. Tháo ngọc trên tháp trước khi ghép.',
      ),
      for (final g in unique)
        Builder(
          builder: (_) {
            final count = p.gems.where(g.matches).length;
            return Row(
              children: [
                Expanded(child: Text('${g.label} × $count')),
                TextButton(
                  onPressed: count < 3
                      ? null
                      : () {
                          if (p.combine(g)) change();
                        },
                  child: const Text('Ghép 3'),
                ),
              ],
            );
          },
        ),
    ], key: const Key('inventory'));
  }

  Future<void> pickGem(TowerType t) async {
    final sorted = [...p.gems]..sort((a, b) => b.rank.compareTo(a.rank));
    final g = await showModalBottomSheet<Gem>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: sorted.length,
          itemBuilder: (context, i) => ListTile(
            leading: const Icon(Icons.diamond_outlined),
            title: Text(sorted[i].label),
            onTap: () => Navigator.pop(context, sorted[i]),
          ),
        ),
      ),
    );
    if (mounted && g != null && p.equip(t, g)) change();
  }

  Widget sockets(TowerType t, Color accent) {
    final list = p.mounted[t] ?? [];
    return panel(
      accent,
      [
        title('Ngọc · ${list.length}/${p.sockets}', accent),
        for (final g in list)
          Row(
            children: [
              Expanded(child: Text(g.label)),
              TextButton(
                onPressed: () {
                  if (p.detach(t, g)) change();
                },
                child: const Text('Tháo'),
              ),
            ],
          ),
        if (list.length < p.sockets && p.owns(t))
          OutlinedButton.icon(
            onPressed: p.gems.isEmpty ? null : () => pickGem(t),
            icon: const Icon(Icons.diamond_outlined),
            label: Text(
              p.gems.isEmpty
                  ? 'Kho ngọc trống'
                  : 'Gắn ngọc · ${p.gems.length} trong kho',
            ),
          ),
        if (p.sockets < 3)
          Text('Ô tiếp theo mở ở chương ${p.sockets == 1 ? 22 : 32}'),
      ],
      needs: p.towerNeeds(t),
      key: ValueKey('gems-${t.name}'),
    );
  }

  Widget mastery(TowerType t, Color accent) {
    final m = p.mastery[t] ?? Mastery();
    final choices = talents[t]!;
    return panel(
      accent,
      [
        title('Thông thạo · Cấp ${m.level}', accent),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: m.points / m.threshold, color: accent),
        Text(
          '${m.points ~/ BigInt.from(1000)} / ${m.threshold ~/ BigInt.from(1000)} sát thương',
        ),
        for (final i in m.selected)
          Text('${choices[i].name} · ${choices[i].trait.effect}'),
        if (m.level > 6) Text('Thêm ${m.level - 6}% sát thương'),
        if (m.pending > 0) title('Còn ${m.pending} lượt chọn', GcColors.energy),
        for (final i in m.offers(t))
          OutlinedButton(
            onPressed: () {
              if (m.choose(t, i)) change();
            },
            child: Text(
              '${choices[i].name} · ${choices[i].trait.effect}',
              textAlign: TextAlign.center,
            ),
          ),
      ],
      needs: p.towerNeeds(t),
      key: ValueKey('mastery-${t.name}'),
    );
  }

  Widget recipe(Fusion f, Color accent) {
    final known = p.recipes.contains(f);
    return panel(
      accent,
      [
        Row(
          children: [
            TowerIcon(f.base, size: 68, fusion: f),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title(f.label, accent),
                  Text(f.pair),
                  Text('${f.cost} năng lượng'),
                ],
              ),
            ),
          ],
        ),
        Text(f.effect),
        if (known)
          const Text(
            'Đã mở · Chọn ở Mang theo',
            style: TextStyle(color: GcColors.pulse),
          )
        else ...[
          const Text('3 ngọc bậc 2 trở lên · 1500 linh kiện'),
          if (p.hasParents(f))
            FilledButton(
              onPressed: p.canLearn(f) ? () => pay(f) : null,
              child: const Text('Chọn ngọc để mở'),
            ),
        ],
      ],
      needs: [
        for (final t in [f.base, f.other])
          if (!p.apex.containsKey(t)) 'Chọn đỉnh ${t.label}',
      ],
    );
  }

  Future<void> pay(Fusion f) async {
    final bag = p.gems.where((g) => g.rank >= BigInt.two).toList()
      ..sort((a, b) => a.rank.compareTo(b.rank));
    final selection = <Gem>{};
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => SafeArea(
          child: Column(
            children: [
              title('Mở ${f.label} · ${selection.length}/3', GcColors.energy),
              Expanded(
                child: ListView.builder(
                  itemCount: bag.length,
                  itemBuilder: (context, i) {
                    final g = bag[i];
                    return CheckboxListTile(
                      value: selection.contains(g),
                      title: Text(g.label),
                      onChanged: selection.length == 3 && !selection.contains(g)
                          ? null
                          : (v) => refresh(() {
                              if (v == true) {
                                selection.add(g);
                              } else {
                                selection.remove(g);
                              }
                            }),
                    );
                  },
                ),
              ),
              FilledButton(
                onPressed: selection.length == 3
                    ? () => Navigator.pop(context, true)
                    : null,
                child: const Text('Dùng 3 ngọc và 1500 linh kiện'),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && ok == true && p.learn(f, using: selection.toList())) {
      change();
    }
  }

  Widget panel(
    Color color,
    List<Widget> children, {
    List<String> needs = const [],
    Key? key,
  }) => Container(
    key: key,
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: GcColors.panel,
      border: Border.all(
        color: needs.isEmpty
            ? color.withValues(alpha: .35)
            : GcColors.panelBorder,
      ),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Opacity(
          opacity: needs.isEmpty ? 1 : .62,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
        if (needs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Cần ${needs.join(" · ")}',
              style: const TextStyle(color: GcColors.energy),
            ),
          ),
      ],
    ),
  );
  Widget title(String text, Color color) => Text(
    text,
    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
  );
  Widget header(TowerType t, Color accent) {
    final tower = Tower(
      4,
      t,
      enhancements: p.sockets == 0 ? null : Enhancements(p, t),
      level: p.level(t),
      ammo: p.rounds(t),
      apex: p.apex[t],
      refinement: p.refinement(t),
    );
    final speed = tower.period <= 1
        ? 'Liên tục'
        : '${tower.rate.toStringAsFixed(2)} phát/s';
    final damage = t == TowerType.ice
        ? 'Chậm ${math.min(75, (p.slow * (tower.has(Trait.chill) ? 1.05 : 1)).round())}%'
        : '${tower.displayDamage.toStringAsFixed(1)} sát thương${t == TowerType.beam ? "/s" : ""}';
    return panel(accent, [
      Row(
        children: [
          TowerIcon(t, size: 82, tier: tower.appearance, apex: tower.apex),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title('${t.label} · ${t.element.label}', accent),
                Text(damage),
                Text(speed),
                Text(
                  'Tầm ${tower.width} cột × ${tower.reach.toStringAsFixed(tower.extraRange == 0 ? 0 : 2)} hàng',
                ),
              ],
            ),
          ),
        ],
      ),
      if (t == TowerType.spore)
        const Text(
          'Phun dọc một cột. Mỗi lớp gây sát thương mỗi giây trong 4 giây, tối đa 5 lớp. Khi quái chết, 2 lớp lan sang quái gần nhất.',
        ),
      if (t == TowerType.vine)
        Text(
          'Trói quái nhanh nhất trong ${tower.bindSeconds.toStringAsFixed(2)} giây. Ưu tiên Nữ chúa, thời gian trói còn một nửa.',
        ),
      if (t == TowerType.swamp)
        Text(
          'Axit làm chậm ${tower.mudStrength}% và kéo Quái đào đất lên mặt đất. Quái bay không bị ảnh hưởng.',
        ),
    ], needs: p.towerNeeds(t));
  }

  Widget upgrade(Upgrade u, Color accent) {
    final n = u.rank(p);
    final name = switch (u.category) {
      Category.tower => 'Thân',
      Category.ammo => 'Đòn chính',
      Category.module =>
        'Module ${1 + Module.values.byName(u.id).index % 2} · ${u.label}',
      _ => u.label,
    };
    return levelCard(
      name,
      accent,
      n,
      u.cap,
      value(u, n),
      n == u.cap ? null : value(u, n + 1),
      u.needs(p),
      u.price(p),
      '${u.category.name}-${u.id}',
      () => u.buy(p),
    );
  }

  Widget refine(TowerType? t, Color accent) {
    final n = p.refinement(t);
    return levelCard(
      t == null ? 'Gia cố tường thép' : 'Tinh luyện',
      accent,
      n,
      null,
      bonus(t, n),
      bonus(t, n + 1),
      p.canRefine(t)
          ? []
          : [t == null ? 'Tường thép dày cấp 5' : 'Chọn hướng đỉnh'],
      refinePrice(n),
      'refine-${t?.name ?? "wall"}',
      () => p.refine(t),
    );
  }

  Widget levelCard(
    String name,
    Color accent,
    int n,
    int? cap,
    String current,
    String? next,
    List<String> needs,
    int? cost,
    String id,
    bool Function() buy,
  ) => panel(accent, [
    Row(
      children: [
        Expanded(child: title(name, accent)),
        Text(cap == null ? 'Bậc $n' : '$n / $cap', style: gcNumbers),
      ],
    ),
    const SizedBox(height: 8),
    LinearProgressIndicator(
      value: cap == null ? math.min(1, p.parts / cost!) : n / cap,
      color: accent,
      backgroundColor: GcColors.background,
      borderRadius: BorderRadius.circular(8),
    ),
    const SizedBox(height: 10),
    Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: current,
            style: const TextStyle(color: GcColors.textMuted),
          ),
          if (next != null) ...[
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  Icons.arrow_forward,
                  size: 16,
                  color: GcColors.pulse,
                ),
              ),
            ),
            TextSpan(text: next),
          ],
        ],
      ),
    ),
    if (cost != null)
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            const Icon(Icons.memory, color: GcColors.energy, size: 17),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                '$cost',
                style: const TextStyle(color: GcColors.energy),
              ),
            ),
            if (needs.isEmpty)
              FilledButton(
                key: ValueKey('tree-$id'),
                onPressed: p.parts < cost
                    ? null
                    : () {
                        if (buy()) change();
                      },
                child: const Text('Nâng'),
              ),
          ],
        ),
      ),
  ], needs: needs);
  Widget apex(TowerType t, Color accent) {
    final needs = p.apexNeeds(t), chosen = p.apex[t], price = p.apexPrice(t);
    return panel(accent, [
      title('Đỉnh · $price linh kiện', accent),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final a in Apex.of(t))
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    Opacity(
                      opacity: chosen == null || chosen == a ? 1 : .6,
                      child: Column(
                        children: [
                          title(a.label, GcColors.text),
                          Text(a.effect, textAlign: TextAlign.center),
                        ],
                      ),
                    ),
                    if (chosen == a)
                      const Text(
                        'Đã chọn',
                        style: TextStyle(color: GcColors.pulse),
                      )
                    else if (needs.isEmpty)
                      FilledButton(
                        key: ValueKey('tree-${a.name}'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: p.parts < price
                            ? null
                            : () {
                                if (p.choose(a)) change();
                              },
                        child: Text(
                          chosen == null ? 'Chọn' : 'Đổi hướng · $price',
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
      if (needs.isEmpty && p.parts < price)
        Text('Thiếu ${price - p.parts} linh kiện'),
    ], needs: needs);
  }

  String value(Upgrade u, int n) {
    final tower = u.tower;
    if (n == 0) return 'Chưa mở';
    switch (u.category) {
      case Category.tower:
        if (tower == TowerType.ice) {
          return 'chậm ${40 + ((n - 1) * 20 / 9).round()}%, ${n >= 6 ? 5 : 3} cột';
        }
        return '${100 + (n - 1) * 10}% sát thương gốc';
      case Category.ammo:
        final t = tower!;
        return switch (t) {
          TowerType.gun || TowerType.ice => '${t.depth + n - 1} hàng',
          TowerType.swamp => '${100 + (n - 1) * 10}% sát thương axit',
          TowerType.beam => '${100 + 10 * (n - 1)}% tốc độ tích',
          _ =>
            '${t.period - (n - 1) * (t == TowerType.cannon || t == TowerType.mortar || t == TowerType.vine || t == TowerType.spore ? 3 : 1)} nhịp/phát',
        };
      case Category.module:
        final m = Module.values.byName(u.id);
        // Bảng ba cấp trong catalog cũng là nguồn số cho thẻ.
        return m.description.replaceFirstMapped(
          RegExp(r'(\d+(?:,\d+)?) / (\d+(?:,\d+)?) / (\d+(?:,\d+)?)'),
          (match) => match[n]!,
        );
      case Category.passive:
        return switch (Passive.values.byName(u.id)) {
          Passive.wall => '+${10 * n}% máu tường thép',
          Passive.battery => '+${25 * n} năng lượng',
          Passive.generator => '+${n * .5} năng lượng/giây',
          Passive.recovery => 'Giảm ${5 * n}% hồi chiêu',
          Passive.turret => '+$n ô đặt tháp',
        };
      case Category.active:
        return switch (Skill.values.byName(u.id)) {
          Skill.strike => '${70 + n * 10} sát thương · ${n == 5 ? 2 : 1} hàng',
          Skill.repair => 'Hồi ${10 + 5 * n}% máu tường thép',
          Skill.emp => 'Phá màng nhầy, dừng ${1 + n * .5} giây',
        };
      case Category.tech:
        return switch (Mutation.values.byName(u.id)) {
          Mutation.armor => 'Bỏ qua $n giáp',
          Mutation.shield => '+${40 * n} khiên mỗi đợt',
          Mutation.resist => '+${10 * n}% chậm lên quái có Kháng lạnh',
          Mutation.divide => '${15 * n}% chặn tách đôi',
          Mutation.scatter => '+${10 * n}% bán kính nổ',
          Mutation.flank =>
            '+$n lượt dời${n == 3 ? ", dời giữa đợt 10 năng lượng" : ""}',
        };
    }
  }

  String bonus(TowerType? tower, int r) {
    if (tower == null) return '+${r * 2}% máu tường thép';
    if (tower == TowerType.ice) {
      final extra = math.max(0, r - 15);
      return 'Chậm ${60 + math.min(r, 15)}%${extra > 0 ? " · giữ thêm ${(extra / 10).toStringAsFixed(1)} giây" : ""}';
    }
    return '+${r * 3}% sát thương';
  }
}
