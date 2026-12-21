import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'palette.dart';
import 'play_screen.dart';

enum Facility {
  weapons('Xưởng vũ khí', 'Tháp và đạn chính', Icons.gps_fixed, GcColors.pulse),
  lab('Phòng nghiên cứu', 'Module', Icons.science_outlined, GcColors.slow),
  command(
    'Trung tâm chỉ huy',
    'Kỹ năng chủ động',
    Icons.radar,
    GcColors.cannon,
  ),
  power('Nhà máy điện', 'Điện và hồi chiêu', Icons.bolt, GcColors.energy),
  mechanics(
    'Xưởng cơ khí',
    'Tường và ụ súng',
    Icons.build_outlined,
    GcColors.core,
  ),
  data('Kho dữ liệu', 'Đang khóa', Icons.lock_outline, GcColors.textMuted);

  const Facility(this.label, this.subtitle, this.icon, this.color);
  final String label, subtitle;
  final IconData icon;
  final Color color;

  bool includes(Upgrade u) => switch (u.category) {
    Category.tower || Category.ammo => this == weapons,
    Category.module => this == lab,
    Category.active => this == command,
    Category.passive =>
      [Passive.wall.name, Passive.turret.name].contains(u.id)
          ? this == mechanics
          : this == power,
  };
}

class ZDefHome extends StatefulWidget {
  const ZDefHome({
    super.key,
    required this.storage,
    this.rules = const CombatRules(),
    this.levels = const [],
    this.items = const [],
  });
  final ZDefStorage storage;
  final CombatRules rules;
  final List<Scenario> levels;
  final List<Upgrade> items;

  @override
  State<ZDefHome> createState() => _HomeState();
}

class _HomeState extends State<ZDefHome> {
  late Future<Campaign> _campaign = Campaign.open(widget.storage);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _campaign,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return Base(
          campaign: snapshot.requireData,
          rules: widget.rules,
          levels: widget.levels,
          items: widget.items,
        );
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Z def')),
        body: Center(
          child: snapshot.hasError
              ? TextButton(
                  onPressed: () =>
                      setState(() => _campaign = Campaign.open(widget.storage)),
                  child: const Text('Không đọc được tiến trình · Thử lại'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}

class Base extends StatefulWidget {
  const Base({
    super.key,
    required this.campaign,
    required this.rules,
    required this.levels,
    required this.items,
  });
  final Campaign campaign;
  final CombatRules rules;
  final List<Scenario> levels;
  final List<Upgrade> items;
  @override
  State<Base> createState() => _BaseState();
}

class _BaseState extends State<Base> {
  Progress get p => widget.campaign.progress;
  Facility? facility;
  int? level;
  bool selecting = false, saveError = false;
  final towers = <TowerType>{};
  final skills = <Skill>{};
  final modules = <TowerType, String>{};
  bool get atBase => facility == null && !selecting;

  void back() {
    if (atBase) {
      Navigator.maybePop(context);
      return;
    }
    setState(() {
      if (level != null) {
        level = null;
        return;
      }
      selecting = false;
      facility = null;
    });
  }

  void select(int n) {
    setState(() {
      level = n;
      towers.clear();
      modules.clear();
      skills.clear();
      for (final i in widget.items.where((u) => u.unlocked(p))) {
        if (i.category == Category.tower && towers.length < 4) {
          towers.add(TowerType.values.byName(i.id));
        }
        if (i.category == Category.active && skills.length < 2) {
          skills.add(Skill.values.byName(i.id));
        }
      }
    });
  }

  Future<void> play() async {
    final n = level!;
    final loadout = Loadout(towers: towers, skills: skills, modules: modules);
    if (!p.available(n) || !loadout.allowed(p, widget.items)) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayScreen(
          campaign: widget.campaign,
          scenario: widget.levels[n - 1],
          level: n,
          rules: widget.rules,
          loadout: loadout,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        level = null;
        selecting = false;
      });
    }
  }

  Future<void> save() async {
    try {
      await widget.campaign.save();
      if (mounted) setState(() => saveError = false);
    } catch (_) {
      if (mounted) setState(() => saveError = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title =
        facility?.label ??
        (level != null
            ? 'Mang theo'
            : selecting
            ? 'Chương 1'
            : 'Z def');
    return PopScope(
      canPop: atBase,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: Theme(
        data: ThemeData(
          brightness: Brightness.dark,
          useMaterial3: true,
          colorSchemeSeed: GcColors.pulse,
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
        ),
        child: Scaffold(
          backgroundColor: GcColors.background,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 16, 8),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Quay lại',
                            onPressed: back,
                            icon: const Icon(Icons.arrow_back),
                          ),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.settings_outlined,
                            color: GcColors.energy,
                            size: 19,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${p.parts}',
                            semanticsLabel: '${p.parts} linh kiện',
                            style: gcNumbers.copyWith(
                              fontWeight: FontWeight.bold,
                              color: GcColors.energy,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (saveError)
                      TextButton(
                        onPressed: save,
                        child: const Text('Không lưu được · Thử lại'),
                      )
                    else if (widget.campaign.corrupt)
                      const Text('Bản lưu hỏng. Đang dùng tiến trình mới.'),
                    Expanded(
                      child: SingleChildScrollView(
                        key: ValueKey((title, level)),
                        padding: const EdgeInsets.all(16),
                        child: facility != null
                            ? _shop(facility!)
                            : level != null
                            ? _loadout(level!)
                            : selecting
                            ? _levels()
                            : _circuit(),
                      ),
                    ),
                    if (atBase || level != null)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: GcColors.core,
                              foregroundColor: GcColors.background,
                            ),
                            icon: Icon(
                              atBase
                                  ? Icons.map_outlined
                                  : Icons.play_arrow_rounded,
                            ),
                            label: Text(
                              atBase ? 'Chọn bài' : 'Vào trận',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: atBase
                                ? () => setState(() => selecting = true)
                                : towers.isEmpty
                                ? null
                                : play,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _circuit() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'CĂN CỨ',
        style: TextStyle(
          color: GcColors.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Text(
            'Chương 1',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
          ),
          const Spacer(),
          const Icon(Icons.star_rounded, color: GcColors.energy),
          Text(
            ' ${p.stars.values.fold(0, (a, b) => a + b)} / 15',
            style: gcNumbers,
          ),
        ],
      ),
      const SizedBox(height: 18),
      CustomPaint(
        painter: const _Traces(),
        child: Column(
          children: [
            for (var i = 0; i < 6; i += 2) ...[
              if (i != 0) const SizedBox(height: 32),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _tile(Facility.values[i])),
                    const SizedBox(width: 26),
                    Expanded(child: _tile(Facility.values[i + 1])),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 20),
      const Text(
        'Dùng linh kiện để nâng cấp ngay tại căn cứ.',
        textAlign: TextAlign.center,
        style: TextStyle(color: GcColors.textMuted),
      ),
    ],
  );

  Widget _tile(Facility f) => Material(
    color: GcColors.panel,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: f.color.withValues(alpha: .5)),
    ),
    child: InkWell(
      onTap: f == Facility.data ? null : () => setState(() => facility = f),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 7),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: f.color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(f.icon, color: f.color, size: 30),
            ),
            const SizedBox(height: 12),
            Text(
              f.label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: f == Facility.data ? GcColors.textMuted : GcColors.text,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              f.subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: GcColors.textMuted),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _shop(Facility f) {
    final items = widget.items.where(f.includes);
    return Column(
      children: [
        if (items.isEmpty) const Text('Chưa có nâng cấp khả dụng.'),
        for (final item in items)
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: f.color,
                    fontSize: 16,
                  ),
                ),
                if (item.description.isNotEmpty) Text(item.description),
                if (!item.unlocked(p))
                  Text('Mở khi thắng bài ${item.after}')
                else
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.rank(p) == 0
                              ? 'Chưa mở'
                              : 'Cấp ${item.rank(p)}/${item.cap}',
                        ),
                      ),
                      if (item.cost(p) case final price?)
                        OutlinedButton(
                          onPressed: p.parts < price
                              ? null
                              : () async {
                                  if (!item.buy(p)) return;
                                  setState(() {});
                                  await save();
                                },
                          child: Text(
                            '${item.rank(p) == 0 ? "Mở" : "Nâng"} · $price',
                          ),
                        )
                      else
                        const Text('Tối đa'),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _card(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: GcColors.panel,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: GcColors.panelBorder),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );

  Widget _levels() => Column(
    children: [
      if (widget.levels.isEmpty) const Text('Chưa có dữ liệu Chương 1.'),
      for (var n = 1; n <= widget.levels.length; n++)
        _card(
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(n == 5 ? 'Bài 5 · Tổng tấn công' : 'Bài $n'),
            subtitle: Text(
              p.available(n)
                  ? '${widget.levels[n - 1].waves.length} đợt'
                  : 'Thắng bài ${n - 1} để mở',
            ),
            trailing: p.available(n)
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var k = 0; k < 3; k++)
                        Icon(
                          Icons.star_rounded,
                          color: k < (p.stars[n] ?? 0)
                              ? GcColors.energy
                              : GcColors.panelBorder,
                        ),
                      const Icon(Icons.chevron_right),
                    ],
                  )
                : const Icon(Icons.lock_outline),
            onTap: p.available(n) ? () => select(n) : null,
          ),
        ),
    ],
  );

  Widget _loadout(int n) {
    final scenario = widget.levels[n - 1];
    final open = widget.items.where((u) => u.unlocked(p));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Trinh sát · Bài $n · ${scenario.waves.length} đợt',
                style: const TextStyle(
                  color: GcColors.pulse,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 6),
              Text(scenario.enemies.map((r) => r.label).join(' · ')),
            ],
          ),
        ),
        _heading('Tháp', towers.length, 4),
        for (final u in open.where((u) => u.category == Category.tower))
          _tower(u, open),
        _heading('Kỹ năng chủ động', skills.length, 2),
        Wrap(
          spacing: 10,
          children: [
            for (final u in open.where((u) => u.category == Category.active))
              _chip(Skill.values.byName(u.id), u.label, skills, 2),
          ],
        ),
      ],
    );
  }

  Widget _heading(String title, int count, int cap) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(
      '$title · $count/$cap',
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
    ),
  );
  Widget _chip<T>(T key, String label, Set<T> set, int cap) => FilterChip(
    label: Text(label),
    selected: set.contains(key),
    onSelected: set.length >= cap && !set.contains(key)
        ? null
        : (checked) => setState(() {
            if (checked) {
              set.add(key);
            } else {
              set.remove(key);
            }
          }),
  );

  Widget _tower(Upgrade u, Iterable<Upgrade> open) {
    final t = TowerType.values.byName(u.id);
    final selected = towers.contains(t);
    final options = open.where(
      (i) => i.category == Category.module && i.owner == t && i.rank(p) > 0,
    );
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: GcColors.tower(t),
            title: Text(
              t.label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: GcColors.tower(t),
                fontSize: 16,
              ),
            ),
            subtitle: Text('Cấp ${u.rank(p)} · ${t.cost} điện'),
            value: selected,
            onChanged: !selected && towers.length >= 4
                ? null
                : (v) => setState(() {
                    if (selected) {
                      towers.remove(t);
                      modules.remove(t);
                    } else {
                      towers.add(t);
                    }
                  }),
          ),
          if (selected && options.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final m in options)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: modules[t] == m.id,
                    onSelected: (v) => setState(() {
                      if (v) {
                        modules[t] = m.id;
                      } else {
                        modules.remove(t);
                      }
                    }),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Traces extends CustomPainter {
  const _Traces();
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.width / 2;
    final trace = Paint()
      ..color = GcColors.core.withValues(alpha: .55)
      ..strokeWidth = 1.6;
    canvas.drawLine(
      Offset(center, size.height / 6),
      Offset(center, size.height * 5 / 6),
      trace,
    );
    for (final i in [1, 3, 5]) {
      final y = size.height * i / 6;
      canvas.drawLine(Offset(8, y), Offset(size.width - 8, y), trace);
      canvas.drawCircle(Offset(center, y), 4, trace);
      canvas.drawCircle(
        Offset(center, y),
        2,
        Paint()..color = GcColors.background,
      );
    }
    for (final i in [1, 2]) {
      for (final x in [center - 70, center + 70]) {
        final y = size.height * i / 3;
        for (final d in [-4, 4]) {
          canvas.drawLine(Offset(x + d, y - 50), Offset(x + d, y + 50), trace);
          canvas.drawCircle(Offset(x + d, y), 2.5, trace);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Traces oldDelegate) => false;
}
