import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/catalog.dart';
import '../core/evolution.dart';
import '../core/config.dart';
import '../core/progress.dart';
import 'palette.dart';
import 'board_painter.dart' show TowerIcon;
import 'boss_look.dart';
import 'boss_intro.dart' show Buzz;
import 'hub.dart';
import 'moments.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

import '../core/game.dart' show Tower, Enhancements;

/// Một nhánh trên cây: vòng tiến độ, chữ giữa vòng và thẻ hiện khi chạm.
typedef Branch = ({
  String id,
  String label,
  double value,
  String? mark,
  IconData? icon,
  bool ready,
  bool locked,
  Widget Function() card,
});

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

enum _Filter {
  all('Tất cả'),
  owned('Đã mở'),
  ready('Có thể nâng');

  const _Filter(this.label);
  final String label;
}

class _TreeState extends State<EvolutionTree> with TickerProviderStateMixin {
  Progress get p => widget.progress;
  late final labels = [
    for (final t in TowerType.values) t.label,
    'Căn cứ',
    'Kỹ năng',
    'Nghiên cứu quái',
    if (p.unlockedChapter >= Fusion.chapter) 'Ghép nguyên tố',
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
    Icons.visibility,
    Icons.crisis_alert,
    Icons.pets,
    Icons.factory,
    Icons.auto_awesome,
    Icons.biotech,
    Icons.hub,
  ];
  _Filter filter = _Filter.all;
  int get garden => TowerType.values.length;
  int tabOf(Upgrade u) =>
      u.tower?.index ??
      switch (u.category) {
        Category.passive => garden,
        Category.active => garden + 1,
        _ => garden + 2,
      };
  Iterable<Upgrade> items(int i) => widget.items.where((u) => tabOf(u) == i);
  bool affordable(Upgrade u) => (u.cost(p) ?? p.parts + 1) <= p.parts;
  bool ready(int i) {
    if (items(i).any(affordable)) return true;
    if (i == garden) return refinable(p, null);
    if (i == garden + 3) return Fusion.values.any(p.canLearn);
    final t = TowerType.values.elementAtOrNull(i);
    return t != null && extras(p, t) > 0;
  }

  int initialTab() {
    final start = widget.items.where((u) => u.id == widget.start).firstOrNull;
    if (start != null) return tabOf(start);
    return labels.indexed.map((e) => e.$1).where(ready).firstOrNull ?? 0;
  }

  /// Danh sách nhánh chốt lúc mở màn hoặc lúc bấm bộ lọc. Nâng xong thì giữ
  /// nguyên, để nút Nâng không trượt sang tháp khác ngay dưới ngón tay.
  late List<int> visible = _match();
  late TabController tabs = _tabs(initialTab());

  List<int> _match() => [
    for (var i = 0; i < labels.length; i++)
      if (switch (filter) {
        _Filter.all => true,
        _Filter.owned => i >= garden || p.owns(TowerType.values[i]),
        _Filter.ready => ready(i),
      })
        i,
  ];

  TabController _tabs(int branch) => TabController(
    length: visible.length,
    initialIndex: math.max(0, visible.indexOf(branch)),
    vsync: this,
  );

  void _pick(_Filter choice) {
    final old = tabs;
    final branch = visible.isEmpty ? initialTab() : visible[old.index];
    setState(() {
      filter = choice;
      visible = _match();
      // Nhánh đang xem không còn trong danh sách mới thì về nhánh gợi ý.
      tabs = _tabs(visible.contains(branch) ? branch : initialTab());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  /// Số lần vừa nâng của từng tab và nhánh vừa nâng, để tháp và nút nảy lên.
  final _beats = <int, int>{};
  String? _hit;
  bool _big = false;

  /// Hình tháp đang đứng giữa một tab. Đổi hình thì khoảnh khắc lớn hơn.
  Object? _look(int i) {
    final t = TowerType.values.elementAtOrNull(i);
    return t == null ? null : (towerTier(p.level(t)), p.apex[t], p.owns(t));
  }

  /// Mua xong bằng [buy] thì tháp nảy, số chạy và máy rung nhẹ.
  void upgradeWith(bool Function() buy) {
    final tab = visible[tabs.index], before = _look(tab);
    if (!buy()) return;
    _big = _look(tab) != before;
    _hit = _shown[tab];
    _beats[tab] = (_beats[tab] ?? 0) + 1;
    p.buzzSoft();
    change();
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

  /// Nhánh đang xem của từng tab. Chưa chạm thì mở nhánh mua được đầu tiên.
  final picked = <int, String>{};

  /// Nhánh đang hiện thẻ của từng tab.
  final _shown = <int, String>{};

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 3, 8, 2),
          child: Row(
            children: [
              for (final choice in _Filter.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: SteelTap(
                      key: ValueKey('tree-filter-${choice.name}'),
                      selected: filter == choice,
                      onTap: () => _pick(choice),
                      outline: filter == choice ? GcColors.core : null,
                      colors: filter == choice
                          ? GcColors.selected
                          : GcColors.steel,
                      radius: 10,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Center(
                        heightFactor: 1,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            choice.label,
                            style: TextStyle(
                              color: filter == choice
                                  ? GcColors.core
                                  : GcColors.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? const Center(child: Text('Chưa có nhánh nào có thể nâng.'))
              : Column(
                  key: ObjectKey(tabs),
                  children: [
                    TabBar(
                      controller: tabs,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      indicatorColor: GcColors.core,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                      tabs: [for (final i in visible) _tab(i, labels[i])],
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: tabs,
                        children: [for (final i in visible) page(i)],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _tab(int i, String label) {
    final t = TowerType.values.elementAtOrNull(i);
    return Tab(
      height: 68,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 44,
                  child: t == null
                      ? Icon(icons[i], size: 28, color: color(i))
                      : Opacity(
                          opacity: p.owns(t) ? 1 : .45,
                          child: TowerIcon(
                            t,
                            coating: p.command.paint(t),
                            size: 44,
                            tier: towerTier(p.level(t)),
                            apex: p.apex[t],
                          ),
                        ),
                ),
                Text(label, style: TextStyle(fontSize: 11.5, color: color(i))),
              ],
            ),
            if (t != null && p.fitted[t] != null)
              Positioned(
                left: -2,
                top: 0,
                child: Icon(
                  Icons.hexagon,
                  size: 15,
                  color: p.fitted[t]!.kind.color,
                ),
              ),
            if (ready(i))
              const Positioned(
                right: 0,
                top: 0,
                child: Icon(
                  Icons.circle,
                  semanticLabel: 'Có thể nâng',
                  size: 11,
                  color: Color(0xffff5a3c),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Branch _level(Upgrade u, Color accent) {
    final n = u.rank(p);
    return (
      id: '${u.category.name}-${u.id}',
      label: switch (u.category) {
        Category.tower => 'Thân',
        Category.ammo => 'Đòn chính',
        _ => u.label,
      },
      value: n / u.cap,
      mark: '$n',
      icon: null,
      ready: affordable(u),
      locked: u.needs(p).isNotEmpty && u.rank(p) < u.cap,
      card: () => upgrade(u, accent),
    );
  }

  Branch _refine(TowerType? t, Color accent) {
    final n = p.refinement(t);
    return (
      id: 'refine',
      label: t == null ? 'Gia cố tường thép' : 'Tinh luyện',
      value: p.canRefine(t) ? math.min(1, p.parts / refinePrice(n)) : 0,
      mark: '$n',
      icon: null,
      ready: refinable(p, t),
      locked: !p.canRefine(t),
      card: () => refine(t, accent),
    );
  }

  /// Các nhánh xếp theo chiều kim đồng hồ từ đỉnh.
  List<Branch> branches(int i, Color accent) {
    final t = TowerType.values.elementAtOrNull(i);
    final own = [for (final u in items(i)) _level(u, accent)];
    if (t == null) return [...own, if (i == garden) _refine(null, accent)];
    final apexNeeds = p.apexNeeds(t);
    final m = p.mastery[t] ?? Mastery();
    final gems = p.mounted[t]?.length ?? 0;
    return [
      (
        id: 'apex',
        label: p.apex[t]?.label ?? 'Đỉnh',
        value: p.apex[t] == null ? 0 : 1,
        mark: null,
        icon: p.apex[t] == null ? Icons.flag_rounded : Icons.check_rounded,
        ready:
            p.apex[t] == null && apexNeeds.isEmpty && p.parts >= p.apexPrice(t),
        locked: apexNeeds.isNotEmpty,
        card: () => apex(t, accent),
      ),
      if (p.sockets > 0) ...[
        (
          id: 'gems',
          label: 'Ngọc',
          value: gems / p.sockets,
          mark: '$gems',
          icon: null,
          ready: false,
          locked: !p.owns(t),
          card: () => sockets(t, accent),
        ),
        (
          id: 'mastery',
          label: 'Thông thạo',
          value: m.points / m.threshold,
          mark: '${m.level}',
          icon: null,
          ready: p.owns(t) && m.pending > 0,
          locked: !p.owns(t),
          card: () => mastery(t, accent),
        ),
      ],
      if (p.coresOpen)
        (
          id: 'core',
          label: p.fitted[t] == null ? 'Lõi' : 'Lõi ${p.fitted[t]!.kind.label}',
          value: (p.fitted[t]?.level ?? 0) / CoreSlot.most,
          mark: '${p.fitted[t]?.level ?? 0}',
          icon: null,
          ready: false,
          locked: !p.owns(t),
          card: () => coreCard(t, accent),
        ),
      _refine(t, accent),
      ...own,
    ];
  }

  Widget page(int i) {
    final t = TowerType.values.elementAtOrNull(i);
    final accent = color(i);
    final list = i == garden + 3 ? const <Branch>[] : branches(i, accent);
    final start = widget.items.where((u) => u.id == widget.start).firstOrNull;
    final opened = start != null && tabOf(start) == i
        ? '${start.category.name}-${start.id}'
        : null;
    final id =
        picked[i] ??
        opened ??
        list.where((b) => b.ready).firstOrNull?.id ??
        list.where((b) => b.id.startsWith('tower-')).firstOrNull?.id ??
        list.firstOrNull?.id;
    if (id != null) _shown[i] = id;
    final beat = _beats[i] ?? 0;
    return ListView(
      key: PageStorageKey(i),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      children: [
        if (list.isNotEmpty)
          BranchWheel(
            branches: list,
            picked: id!,
            accent: accent,
            onPick: (id) => setState(() => picked[i] = id),
            hit: _hit,
            beat: beat,
            big: _big,
            still: p.reduced,
            center: t != null
                ? Opacity(
                    opacity: p.owns(t) ? 1 : .5,
                    child: TowerIcon(
                      t,
                      coating: p.command.paint(t),
                      size: 170,
                      tier: towerTier(p.level(t)),
                      apex: p.apex[t],
                    ),
                  )
                : i == garden
                ? const ArtIcon('core_0', size: 130, plain: GcColors.core)
                : Icon(icons[i], size: 76, color: accent),
          ),
        for (final b in list.where((b) => b.id == id)) b.card(),
        if (t != null) header(t, accent),
        if (i == garden && p.sockets > 0) inventory(accent),
        if (i == garden + 3) ...[
          coreShelf(accent),
          for (final f in Fusion.values) recipe(f, accent),
        ],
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

  /// Loại lõi đang xem ở từng tháp.
  final corePick = <TowerType, BossKind>{};

  Widget coreCard(TowerType t, Color accent) {
    final now = p.fitted[t];
    final pick =
        corePick[t] ??
        now?.kind ??
        BossKind.values.where((k) => p.cores(k) > 0).firstOrNull ??
        BossKind.queen;
    final next = p.nextCore(t, pick);
    final needs = p.coreNeeds(t, pick);
    final warning = p.coreWarning(t, pick);
    final fused = Fusion.values.where(
      (f) => f.base == t && p.recipes.contains(f),
    );
    return panel(
      accent,
      [
        title('Lắp lõi trùm', accent),
        const Text(
          'Mỗi tháp một lõi. Tháo ra lấy lại đủ lõi, không lấy lại linh kiện.',
          style: TextStyle(color: GcColors.textMuted),
        ),
        if (t == TowerType.ice)
          const Text(
            'Súng băng không gây sát thương, nên lõi cho mỗi giây một cú chạm lạnh vào con sát tường nhất.',
          ),
        for (final f in fused) Text('${f.label} dùng chung lõi này.'),
        const SizedBox(height: 8),
        for (final k in BossKind.values)
          CoreRow(
            kind: k,
            level: now?.kind == k ? now!.level : 0,
            spare: p.cores(k),
            known: p.coresEarned(k) > 0,
            picked: k == pick,
            onTap: () => setState(() => corePick[t] = k),
          ),
        if (p.owns(t)) ...[
          if (next != null) ...[
            if (now?.kind == pick)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('Cấp $next: ${pick.coreEffect(next)}.'),
              ),
            SteelButton(
              key: const Key('core-fit'),
              onPressed: needs.isEmpty
                  ? () {
                      upgradeWith(() => p.fitCore(t, pick));
                    }
                  : null,
              child: Text(
                needs.isEmpty
                    ? '${now == null
                          ? 'Lắp lõi'
                          : now.kind == pick
                          ? 'Nâng lõi lên cấp $next'
                          : 'Đổi sang lõi này'} · ${CoreSlot.cores[next - 1]} lõi, ${CoreSlot.parts[next - 1]} linh kiện'
                    : 'Còn thiếu ${needs.join(', ')}',
                textAlign: TextAlign.center,
              ),
            ),
            if (now != null && now.kind != pick)
              Text(
                'Lấy lại ${CoreSlot.held(now.level)} lõi ${now.kind.label} đang lắp.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: GcColors.textMuted),
              ),
            if (warning != null && needs.isEmpty)
              Text(
                warning,
                textAlign: TextAlign.center,
                style: const TextStyle(color: GcColors.energy),
              ),
          ],
          if (now != null && now.kind == pick)
            TextButton(
              key: const Key('core-drop'),
              onPressed: () {
                if (p.dropCore(t)) change();
              },
              child: Text(
                'Tháo, lấy lại ${CoreSlot.held(now.level)} lõi ${now.kind.label}',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ],
      needs: p.towerNeeds(t),
      key: ValueKey('core-${t.name}'),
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
              upgradeWith(() => m.choose(t, i));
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
            TowerIcon(
              f.base,
              coating: p.command.paint(f.base),
              size: 68,
              fusion: f,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title(f.label, accent),
                  Text(f.pair),
                  Text('Ghép hiếm: kéo ${f.other.label} lên ${f.base.label}'),
                ],
              ),
            ),
          ],
        ),
        Text(f.effect),
        if (known)
          const Text(
            'Đã học · Ghép trong trận',
            style: TextStyle(color: GcColors.pulse),
          )
        else ...[
          const Text('${Fusion.cores} lõi trùm · ${Fusion.price} linh kiện'),
          const SizedBox(height: 8),
          if (p.hasParents(f))
            SteelButton(
              onPressed: p.canLearn(f)
                  ? () {
                      upgradeWith(() => p.learn(f));
                    }
                  : null,
              child: Text(
                p.canLearn(f) ? 'Mở bằng $bill' : 'Chưa đủ lõi hoặc linh kiện',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ],
      needs: [
        for (final t in [f.base, f.other])
          if (!p.apex.containsKey(t)) 'Chọn đỉnh ${t.label}',
      ],
    );
  }

  /// Ví dụ "2 lõi Nữ chúa và 1 lõi Mắt chúa".
  String get bill =>
      [for (final e in p.coreBill.entries) '${e.value} lõi ${e.key.label}']
          .join(' và ');

  Widget coreShelf(Color accent) => panel(accent, [
    title('Lõi trùm', accent),
    const Text('Nhận từ bài trùm, đợt thêm 3, tầng Lái máy, mốc Sinh tồn.'),
    const SizedBox(height: 8),
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final k in BossKind.values)
          Expanded(
            child: Column(
              children: [
                BossPortrait(k, size: 58, hidden: p.coresEarned(k) == 0),
                Text(
                  k.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5),
                ),
                Text(
                  '× ${p.cores(k)}',
                  semanticsLabel: '${p.cores(k)} lõi',
                  style: gcNumbers.copyWith(
                    color: k.color,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  ], key: const Key('core-shelf'));

  Widget panel(
    Color color,
    List<Widget> children, {
    List<String> needs = const [],
    Key? key,
  }) => Padding(
    key: key,
    padding: const EdgeInsets.only(bottom: 10),
    child: SteelPlate(
      radius: 16,
      padding: const EdgeInsets.all(14),
      outline: needs.isEmpty ? color.withValues(alpha: .45) : null,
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
        : t == TowerType.kennel
        ? 'Sạc ${(1 / tower.rate).toStringAsFixed(1)} giây'
        : t == TowerType.jar
        ? 'Thả mỗi ${(1 / tower.rate).toStringAsFixed(1)} giây'
        : '${tower.rate.toStringAsFixed(2)} phát/s';
    final damage =
        'Chậm ${math.min(75, (p.slow * (tower.has(Trait.chill) ? 1.05 : 1)).round())}%';
    final unit = switch (t) {
      TowerType.beam => '/s',
      TowerType.kennel => ' mỗi nhát cắn',
      _ => '',
    };
    return panel(accent, [
      title('${t.label} · ${t.element.label}', accent),
      const SizedBox(height: 4),
      Wrap(
        spacing: 14,
        children: [
          if (t == TowerType.ice)
            Text(damage)
          else
            RollingNumber(
              tower.displayDamage,
              (now) => '${now.toStringAsFixed(1)} sát thương$unit',
              key: ValueKey('damage-${t.name}'),
              still: p.reduced,
            ),
          Text(speed),
          Text(
            'Tầm ${tower.width} cột × ${tower.reach.toStringAsFixed(tower.extraRange == 0 ? 0 : 2)} hàng',
          ),
        ],
      ),
      if (t == TowerType.spore)
        const Text(
          'Phun dọc một cột. Mỗi lớp gây sát thương mỗi giây trong 4 giây, tối đa 5 lớp. Khi quái chết, 2 lớp lan sang quái gần nhất.',
        ),
      if (t == TowerType.vine)
        Text(
          'Trói quái nhanh nhất trong ${tower.bindSeconds.toStringAsFixed(2)} giây. Ưu tiên trùm, thời gian trói còn một nửa.',
        ),
      if (t == TowerType.seer)
        Text(
          'Soi con khỏe nhất trên cả bàn. Con bị soi chịu thêm ${tower.sight}% sát thương từ mọi tháp khác, kể cả trùm. Bản thân bắn yếu, gặp bầy nhỏ thì ít tác dụng.',
        ),
      if (t == TowerType.jar)
        Text(
          'Thả bình ra trước mũi quái, để dành tối đa ${tower.stock} bình. Quái đi đất giẫm vào thì nổ lan và dính 2 lớp độc. Không trúng quái bay và quái đang đào đất.',
        ),
      if (t == TowerType.kennel)
        Text(
          'Chó máy chạy ra giữ chân ${tower.jaws} quái đi đất trong ${tower.gripSeconds.toStringAsFixed(1)} giây, cắn mỗi nửa giây rồi về sạc. Trùm chỉ bị cắn, không bị giữ. Không với tới quái bay.',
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
      module: u.category == Category.module,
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
    bool Function() buy, {
    bool module = false,
  }) => panel(accent, [
    Row(
      children: [
        Expanded(child: title(name, accent)),
        Text(cap == null ? 'Bậc $n' : '$n / $cap', style: gcNumbers),
      ],
    ),
    if (module)
      const Text(
        'Nghiên cứu xong, tháp mạnh thêm 60% ngay khi xây. Module gắn ở cấp 3.',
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
              SteelButton(
                key: ValueKey('tree-$id'),
                onPressed: p.parts < cost
                    ? null
                    : () {
                        upgradeWith(buy);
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
                      SteelButton(
                        key: ValueKey('tree-${a.name}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        onPressed: p.parts < price
                            ? null
                            : () {
                                upgradeWith(() => p.choose(a));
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
        if (tower == TowerType.seer) {
          return 'soi +${24 + n}%, ${100 + (n - 1) * 10}% sát thương gốc';
        }
        return '${100 + (n - 1) * 10}% sát thương gốc';
      case Category.ammo:
        final t = tower!;
        return switch (t) {
          TowerType.gun || TowerType.ice => '${t.depth + n - 1} hàng',
          TowerType.swamp => '${100 + (n - 1) * 10}% sát thương axit',
          TowerType.beam => '${100 + 10 * (n - 1)}% tốc độ tích',
          TowerType.seer => 'mức soi +${2 * (n - 1)} điểm %',
          TowerType.kennel =>
            'sạc ${_comma((t.period - 6 * (n - 1)) / 30)} giây',
          TowerType.jar =>
            'thả mỗi ${_comma((t.period - 3 * (n - 1)) / 30)} giây',
          _ =>
            '${t.period - (n - 1) * (t == TowerType.cannon || t == TowerType.mortar || t == TowerType.vine || t == TowerType.spore ? 3 : 1)} nhịp/phát',
        };
      case Category.module:
        final m = Module.values.byName(u.id);
        return m.atRank(n);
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
    if (tower == TowerType.seer) {
      return '+$r điểm % mức soi, +${r * 3}% sát thương';
    }
    return '+${r * 3}% sát thương';
  }

  static String _comma(double v) =>
      v.toStringAsFixed(1).replaceFirst('.', ',').replaceFirst(',0', '');
}

/// Một loại lõi trong thẻ lắp lõi.
class CoreRow extends StatelessWidget {
  const CoreRow({
    super.key,
    required this.kind,
    required this.level,
    required this.spare,
    required this.known,
    required this.picked,
    required this.onTap,
  });
  final BossKind kind;

  /// Cấp đang lắp ở tháp này; 0 là chưa lắp.
  final int level, spare;
  final bool known, picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      button: true,
      selected: picked,
      child: Material(
        color: picked
            ? kind.color.withValues(alpha: .16)
            : const Color(0xff1b232d),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: picked ? kind.color : GcColors.panelBorder,
            width: picked ? 2 : 1,
          ),
        ),
        child: InkWell(
          key: ValueKey('core-row-${kind.name}'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.hexagon_outlined,
                      size: 52,
                      color: known ? kind.color : GcColors.panelBorder,
                    ),
                    BossPortrait(kind, size: 34, hidden: !known),
                  ],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Lõi ${kind.label}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: known ? kind.color : GcColors.textMuted,
                              ),
                            ),
                          ),
                          Text(
                            level > 0 ? 'Cấp $level' : 'Có $spare',
                            style: gcNumbers.copyWith(
                              fontWeight: FontWeight.w600,
                              color: level > 0
                                  ? GcColors.text
                                  : GcColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        kind.coreEffect(level == 0 ? 1 : level),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Tháp đứng giữa, các nhánh vây quanh. Chạm nhánh nào thì thẻ nhánh đó hiện
/// ngay bên dưới, nên cả cây nằm trong một màn.
class BranchWheel extends StatelessWidget {
  const BranchWheel({
    super.key,
    required this.branches,
    required this.picked,
    required this.accent,
    required this.onPick,
    required this.center,
    this.hit,
    this.beat = 0,
    this.big = false,
    this.still = false,
  });

  /// Nhánh [hit] vừa được nâng lần thứ [beat]. [big] là lúc tháp đổi hình.
  final String? hit;
  final int beat;
  final bool big, still;
  final List<Branch> branches;
  final String picked;
  final Color accent;
  final ValueChanged<String> onPick;
  final Widget center;

  static const _dot = 54.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = math.min(box.maxWidth, 420.0);
      final height = width * .92;
      final middle = Offset(width / 2, height * .47);
      Offset at(int i) {
        final a = -math.pi / 2 + i * 2 * math.pi / branches.length;
        return middle +
            Offset(math.cos(a) * width * .37, math.sin(a) * height * .375);
      }

      return Center(
        child: SizedBox(
          width: width,
          height: height,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _WheelPainter(
                      middle,
                      width * .205,
                      [for (var i = 0; i < branches.length; i++) at(i)],
                      [for (final b in branches) b.locked],
                      accent,
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: Rect.fromCenter(
                    center: middle,
                    width: width * .4,
                    height: width * .4,
                  ),
                  child: ExcludeSemantics(
                    child: Punch(
                      beat: beat,
                      color: accent,
                      big: big,
                      still: still,
                      child: FittedBox(child: center),
                    ),
                  ),
                ),
                for (final (i, b) in branches.indexed) _branch(b, at(i), width),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _branch(Branch b, Offset at, double width) {
    final on = b.id == picked;
    // Nhánh sát mép thì thu nhãn lại để chữ không bị cắt.
    final side = math.min(50.0, math.min(at.dx, width - at.dx));
    return Positioned(
      left: at.dx - side,
      width: side * 2,
      top: at.dy - _dot / 2,
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          key: ValueKey('node-${b.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onPick(b.id),
          child: Column(
            children: [
              SizedBox.square(
                dimension: _dot,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: b.value),
                        duration: still || b.id != hit
                            ? Duration.zero
                            : const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        builder: (_, value, _) => CustomPaint(
                          size: Size.infinite,
                          painter: RingPainter(
                            value,
                            b.locked ? GcColors.textMuted : accent,
                            selected: on,
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Punch(
                        beat: b.id == hit ? beat : 0,
                        still: still,
                        sparks: false,
                        big: true,
                        child: b.locked
                            ? const Icon(
                                Icons.lock_rounded,
                                size: 21,
                                semanticLabel: 'Chưa mở',
                                color: GcColors.textMuted,
                              )
                            : b.icon != null
                            ? Icon(b.icon, size: 25, color: accent)
                            : Text(
                                b.mark!,
                                style: gcNumbers.copyWith(
                                  fontSize: b.mark!.length > 2 ? 14 : 19,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ),
                    if (b.ready)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xff1c9a4a),
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.arrow_upward_rounded,
                            size: 15,
                            semanticLabel: 'Mua được ngay',
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                b.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: on ? GcColors.energy : GcColors.text,
                  shadows: const [Shadow(blurRadius: 4), Shadow(blurRadius: 4)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.middle, this.radius, this.ends, this.locked, this.accent);
  final Offset middle;
  final double radius;
  final List<Offset> ends;
  final List<bool> locked;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, end) in ends.indexed) {
      canvas.drawLine(
        middle,
        end,
        Paint()
          ..strokeWidth = 11
          ..color = GcColors.edge,
      );
      canvas.drawLine(
        middle,
        end,
        Paint()
          ..strokeWidth = 4
          ..color = locked[i]
              ? GcColors.panelBorder
              : accent.withValues(alpha: .8),
      );
    }
    canvas.drawCircle(middle, radius + 4, Paint()..color = GcColors.edge);
    canvas.drawCircle(
      middle,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(GcColors.panel, accent, .3)!,
            GcColors.background,
          ],
        ).createShader(Rect.fromCircle(center: middle, radius: radius)),
    );
    canvas.drawCircle(
      middle,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = accent,
    );
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.accent != accent ||
      old.middle != middle ||
      old.ends.length != ends.length ||
      old.locked.toString() != locked.toString();
}
