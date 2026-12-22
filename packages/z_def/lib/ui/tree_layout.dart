part of 'tree.dart';

const _span = 360.0;

class _Node {
  _Node(
    this.branch,
    double x,
    double y,
    this.name,
    this.icon,
    this.color, {
    this.tower,
    this.item,
    this.apex,
  }) : point = Offset(branch * _span + x, y);
  final int branch;
  final Offset point;
  final String name;
  final IconData icon;
  final Color color;
  final TowerType? tower;
  final Upgrade? item;
  final Apex? apex;
  String get key => item != null
      ? '${item!.category.name}-${item!.id}'
      : apex?.name ?? 'refine-${tower?.name ?? "wall"}';
  String get title => tower == null || item?.category == Category.tower
      ? name
      : '${tower!.label} · $name';

  List<String> needs(Progress p) {
    if (item case final u?) return u.needs(p);
    if (apex != null) return p.apexNeeds(tower!);
    return p.canRefine(tower)
        ? []
        : [tower == null ? 'Tường dày cấp 5' : 'Chọn hướng tiến hóa'];
  }

  int? cost(Progress p) {
    if (item case final u?) return u.price(p);
    if (apex != null) return p.apex[tower] == apex ? null : p.apexPrice(tower!);
    return refinePrice(p.refinement(tower));
  }

  bool ready(Progress p) =>
      needs(p).isEmpty && cost(p) != null && p.parts >= cost(p)!;
  bool filled(Progress p) {
    if (item case final u?) {
      return u.rank(p) >
          (const [
                Category.tower,
                Category.ammo,
                Category.active,
              ].contains(u.category)
              ? 1
              : 0);
    }
    return apex != null ? p.apex[tower] == apex : p.refinement(tower) > 0;
  }

  bool buy(Progress p) {
    if (item case final u?) return u.buy(p);
    if (apex case final a?) return p.choose(a);
    return p.refine(tower);
  }

  String status(Progress p) {
    if (needs(p).isNotEmpty && !filled(p)) return 'Khóa';
    if (item case final u?) return '${u.rank(p)} / ${u.cap}';
    if (apex != null) return filled(p) ? 'Đã chọn' : 'Đỉnh';
    return 'Bậc ${p.refinement(tower)}';
  }

  String _value(Upgrade u, int n) {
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
          TowerType.beam => '${100 + 10 * (n - 1)}% tốc độ tích',
          _ =>
            '${t.period - (n - 1) * (t == TowerType.cannon || t == TowerType.mortar ? 3 : 1)} nhịp/phát',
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
          Passive.wall => '+${10 * n}% máu tường',
          Passive.battery => '+${25 * n} điện',
          Passive.generator => '+${n * .5} điện/giây',
          Passive.recovery => 'Giảm ${5 * n}% hồi chiêu',
          Passive.turret => '+$n ô đặt tháp',
        };
      case Category.active:
        return switch (Skill.values.byName(u.id)) {
          Skill.strike => '${70 + n * 10} sát thương · ${n == 5 ? 2 : 1} hàng',
          Skill.repair => 'Hồi ${10 + 5 * n}% máu tường',
          Skill.emp => 'Phá khiên, dừng ${1 + n * .5} giây',
        };
      case Category.tech:
        return switch (Mutation.values.byName(u.id)) {
          Mutation.armor => 'Bỏ qua $n giáp',
          Mutation.shield => '+${40 * n} khiên mỗi đợt',
          Mutation.resist => '+${10 * n}% chậm lên robot miễn chậm',
          Mutation.divide => '${15 * n}% chặn chia đôi',
          Mutation.scatter => '+${10 * n}% bán kính nổ',
          Mutation.flank =>
            '+$n lượt dời${n == 3 ? ", dời giữa đợt 10 điện" : ""}',
        };
    }
  }

  String effect(Progress p) {
    if (apex case final a?) {
      final old = p.apex[tower];
      if (old == a) return a.effect;
      final before = old == null ? 'Chưa chọn' : '${old.label} · ${old.effect}';
      return 'Hiện tại · $before\nSau · ${a.effect}';
    }
    if (item case final u?) {
      final n = u.rank(p);
      final prefix = u.category == Category.module && n > 0 && !u.unlocked(p)
          ? 'Vẫn dùng được module đã mua. '
          : '';
      final before = '${prefix}Cấp $n · ${_value(u, n)}';
      return n == u.cap
          ? before
          : '$before\nCấp ${n + 1} · ${_value(u, n + 1)}';
    }
    final n = p.refinement(tower);
    String bonus(int r) {
      if (tower == null) return '+${r * 2}% máu tường';
      if (tower == TowerType.ice) {
        final extra = math.max(0, r - 15);
        return 'Chậm ${60 + math.min(r, 15)}%${extra > 0 ? " · giữ thêm ${(extra / 10).toStringAsFixed(1)} giây" : ""}';
      }
      return '+${r * 3}% sát thương';
    }

    return 'Bậc $n · ${bonus(n)}\nBậc ${n + 1} · ${bonus(n + 1)}';
  }
}

class _Layout {
  final nodes = <_Node>[];
  final titles = <String>[];
  final edges = <(_Node?, _Node)>[];
  double get width => _span * titles.length;
  _Layout(List<Upgrade> items) {
    for (final group in TowerGroup.values) {
      for (final t in group.members) {
        final i = titles.length;
        titles.add('${group.label} · ${t.label}');
        final color = GcColors.tower(t);
        final branch = items.where((u) => u.tower == t);
        final body = _Node(
          i,
          180,
          101,
          t.label,
          switch (t) {
            TowerType.gun => Icons.gps_fixed,
            TowerType.antiAir => Icons.flight,
            TowerType.cannon => Icons.adjust,
            TowerType.mortar => Icons.rocket_launch_outlined,
            TowerType.ice => Icons.ac_unit,
            TowerType.beam => Icons.flare,
            TowerType.coil => Icons.bolt,
          },
          color,
          tower: t,
          item: branch.singleWhere((u) => u.category == Category.tower),
        );
        final ammo = _Node(
          i,
          180,
          253,
          'Đạn chính',
          Icons.grain,
          color,
          tower: t,
          item: branch.singleWhere((u) => u.category == Category.ammo),
        );
        nodes.addAll([body, ammo]);
        edges.addAll([(null, body), (body, ammo)]);
        for (final (j, u)
            in branch.where((u) => u.category == Category.module).indexed) {
          final m = _Node(
            i,
            j == 0 ? 64 : 296,
            253,
            u.label,
            j == 0 ? Icons.extension_outlined : Icons.memory,
            color,
            tower: t,
            item: u,
          );
          nodes.add(m);
          edges.add((body, m));
        }
        final refine = _Node(
          i,
          180,
          573,
          'Tinh luyện',
          Icons.all_inclusive,
          color,
          tower: t,
        );
        for (final (j, a) in Apex.of(t).indexed) {
          final peak = _Node(
            i,
            j == 0 ? 102 : 258,
            413,
            a.label,
            j == 0 ? Icons.auto_awesome : Icons.hub_outlined,
            color,
            tower: t,
            apex: a,
          );
          nodes.add(peak);
          edges.addAll([(ammo, peak), (peak, refine)]);
        }
        nodes.add(refine);
      }
    }
    for (final (category, title, color, icons) in [
      (
        Category.passive,
        'Căn cứ',
        GcColors.core,
        [
          Icons.shield_outlined,
          Icons.bolt,
          Icons.battery_charging_full,
          Icons.add_box_outlined,
          Icons.timer_outlined,
        ],
      ),
      (
        Category.active,
        'Kỹ năng',
        GcColors.cannon,
        [Icons.flight_takeoff, Icons.build_outlined, Icons.radar],
      ),
      (
        Category.tech,
        'Giải mã',
        GcColors.mutation,
        [
          Icons.gps_fixed,
          Icons.shield,
          Icons.ac_unit,
          Icons.disabled_by_default_outlined,
          Icons.grain,
          Icons.swap_horiz,
        ],
      ),
    ]) {
      final i = titles.length;
      titles.add(title);
      for (final (j, u) in items.where((u) => u.category == category).indexed) {
        final n = _Node(
          i,
          j.isEven ? 92 : 268,
          122 + (j ~/ 2) * 176.0,
          u.label,
          icons[j],
          color,
          item: u,
        );
        nodes.add(n);
        edges.add((null, n));
        if (u.id == 'wall') {
          final wall = _Node(
            i,
            92,
            628,
            'Tường tinh luyện',
            Icons.all_inclusive,
            color,
          );
          nodes.add(wall);
          edges.add((n, wall));
        }
      }
    }
  }
}

class _Circuit extends CustomPainter {
  _Circuit(this.graph, this.progress, this.selected, this.pulse)
    : super(repaint: pulse);
  final _Layout graph;
  final Progress progress;
  final _Node? selected;
  final Animation<double> pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final clip = canvas.getLocalClipBounds().inflate(50);
    for (int i = 0; i < graph.titles.length; i++) {
      final x = i * _span;
      if (x > clip.right || x + _span < clip.left) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 5, 0, _span - 10, 686),
          const Radius.circular(26),
        ),
        paint..color = GcColors.grid,
      );
    }
    for (final (from, to) in graph.edges) {
      final b = to.point;
      if (b.dx < clip.left - 180 || b.dx > clip.right + 180) continue;
      final a = from?.point ?? Offset((to.branch + .5) * _span, 46);
      final path = Path()..moveTo(a.dx, a.dy);
      if (to.branch >= 7) {
        final trunk = from == null ? a.dx : to.branch * _span + 16;
        path
          ..lineTo(trunk, a.dy)
          ..lineTo(trunk, b.dy)
          ..lineTo(b.dx, b.dy);
      } else {
        final bend = (a.dy + b.dy) * .5;
        path
          ..lineTo(a.dx, bend - 10)
          ..cubicTo(a.dx, bend + 18, b.dx, bend - 12, b.dx, bend + 24)
          ..lineTo(b.dx, b.dy);
      }
      final lit =
          to.needs(progress).isEmpty &&
          (from?.apex == null || from!.filled(progress));
      canvas.drawPath(
        path,
        paint
          ..color = lit
              ? to.color.withValues(alpha: .75)
              : GcColors.panelBorder,
      );
    }
    for (final n in graph.nodes) {
      final at = n.point;
      if (!clip.contains(at)) continue;
      final locked = n.needs(progress).isNotEmpty, filled = n.filled(progress);
      final color = locked && !filled ? GcColors.textMuted : n.color;
      paint.style = PaintingStyle.fill;
      if (!locked && !filled) {
        canvas.drawCircle(
          at,
          31 + 3 * pulse.value,
          paint..color = color.withValues(alpha: .10 + .13 * pulse.value),
        );
      }
      canvas.drawCircle(at, 26, paint..color = filled ? color : GcColors.panel);
      paint.style = PaintingStyle.stroke;
      canvas.drawCircle(at, 26, paint..color = color);
      if (n == selected) {
        canvas.drawCircle(at, 31, paint..color = GcColors.text);
      }
      if (n.ready(progress)) {
        final dot = at + const Offset(19, -19);
        paint.style = PaintingStyle.fill;
        canvas.drawCircle(dot, 8, paint..color = GcColors.background);
        canvas.drawCircle(dot, 5.5, paint..color = GcColors.energy);
      }
    }
  }

  @override
  bool shouldRepaint(_Circuit oldDelegate) => true;
}
