import 'package:material_ui/material_ui.dart';

import '../core/config.dart' hide Element;
import '../core/evolution.dart';
import '../core/progress.dart';
import '../core/herds.dart';
import 'board_painter.dart' show TowerIcon;
import 'evolution_view.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

/// Lưới ô đều nhau, tự chọn số cột theo bề rộng và cỡ chữ.
class TileGrid extends StatelessWidget {
  const TileGrid({
    super.key,
    required this.children,
    this.least = 104,
    this.most = 4,
    this.gap = 8,
  });
  final List<Widget> children;
  final double least, gap;
  final int most;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final want =
          least * MediaQuery.textScalerOf(context).scale(14).clamp(14, 24) / 14;
      final n = ((box.maxWidth + gap) / (want + gap)).floor().clamp(
        1,
        children.length.clamp(1, most),
      );
      return Column(
        children: [
          for (var i = 0; i < children.length; i += n)
            Padding(
              padding: EdgeInsets.only(bottom: gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + n; j++) ...[
                      if (j > i) SizedBox(width: gap),
                      Expanded(
                        child: j < children.length
                            ? children[j]
                            : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// Chân dung một loài quái, loại sát thương nó sợ và chịu được.
class RobotTile extends StatelessWidget {
  const RobotTile(this.type, {super.key, this.mutations = const []});
  final RobotType type;
  final List<Mutation> mutations;

  @override
  Widget build(BuildContext context) {
    final (weak, tough) = type.affinity;
    return SteelPlate(
      radius: 14,
      padding: const EdgeInsets.fromLTRB(5, 5, 5, 7),
      child: Column(
        children: [
          SizedBox(
            height: 62,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ArtIcon.robot(type, size: 62),
                Align(
                  alignment: Alignment.topRight,
                  child: Column(
                    children: [
                      for (final m in mutations)
                        Icon(m.icon, size: 16, color: GcColors.mutation),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Text(
            type.label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          FittedBox(fit: BoxFit.scaleDown, child: fears(weak)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Chịu ${tough.label}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: GcColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thẻ tháp ở màn chuẩn bị, năm thẻ một hàng. Đang mang thì nền sáng, chưa
/// mang thì nền thép. Giữ ngón tay để xem cấp, đòn chính và đỉnh.
class TowerTile extends StatelessWidget {
  const TowerTile(
    this.type, {
    super.key,
    required this.progress,
    required this.selected,
    required this.onTap,
    this.banned = false,
    this.tall = 42,
  });

  /// Bề cao hình tháp. Đầu game ít tháp thì vẽ to hơn.
  final double tall;
  final TowerType type;
  final Progress progress;
  final bool selected, banned;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return SteelTap(
      onTap: onTap,
      selected: selected,
      tooltip: [
        type.label,
        'Cấp ${p.level(type)}',
        'Đòn ${p.rounds(type)}',
        ?p.apex[type]?.label,
      ].join(' · '),
      radius: 12,
      colors: selected ? GcColors.selected : GcColors.steel,
      outline: selected ? GcColors.core : null,
      padding: const EdgeInsets.fromLTRB(3, 3, 3, 4),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                height: tall,
                width: double.infinity,
                child: FittedBox(
                  child: TowerIcon(
                    type,
                    coating: p.command.paint(type),
                    size: 50,
                    tier: towerTier(p.level(type)),
                    apex: p.apex[type],
                  ),
                ),
              ),
              if (selected || banned)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Icon(
                    selected ? Icons.check_circle : Icons.block,
                    size: 17,
                    color: selected ? GcColors.core : GcColors.enemy,
                  ),
                ),
              Positioned(
                left: 2,
                top: 0,
                child: Text(
                  '${p.level(type)}',
                  semanticsLabel: 'Cấp ${p.level(type)}',
                  style: gcNumbers.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: GcColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(
            height: 26,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 78),
                  child: Text(
                    type.label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  type.element.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: GcColors.tower(type),
                  ),
                ),
                const SizedBox(width: 3),
                if (banned)
                  const Text(
                    'Cấm',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: GcColors.enemy,
                    ),
                  )
                else ...[
                  const Icon(Icons.bolt, size: 13, color: GcColors.energy),
                  Text(
                    '${type.cost}',
                    semanticsLabel: '${type.cost} năng lượng',
                    style: gcNumbers.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Một loài quái trong dải trinh sát: chân dung và thứ nó sợ.
class FoeChip extends StatelessWidget {
  const FoeChip(this.type, {super.key, this.mutations = const []})
    : herd = null;
  const FoeChip.herd(Herd this.herd, {super.key})
    : type = null,
      mutations = const [];
  final RobotType? type;
  final Herd? herd;
  final List<Mutation> mutations;

  @override
  Widget build(BuildContext context) {
    final (label, fear, color) = switch ((type, herd)) {
      (final r?, _) => (
        r.label,
        r.affinity.$1.label,
        GcColors.element(r.affinity.$1),
      ),
      (_, final h?) => (
        h.label,
        h.ranked(fear: true).first.label,
        GcColors.tower(h.ranked(fear: true).first),
      ),
      _ => throw StateError('Thiếu loài quái'),
    };
    return Semantics(
      label: '$label sợ $fear',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 42,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (type case final r?)
                  ArtIcon.robot(r, size: 42)
                else
                  ArtIcon('${herd!.name}_0', size: 42, zoom: 1.25),
                Align(
                  alignment: Alignment.topRight,
                  child: Column(
                    children: [
                      for (final m in mutations)
                        Icon(m.icon, size: 12, color: GcColors.mutation),
                    ],
                  ),
                ),
              ],
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              fear,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Đội đang chọn khắc được loài nào. Chỉ đếm loại sát thương quái sợ.
class SquadCheck extends StatelessWidget {
  const SquadCheck(
    this.enemies,
    this.towers,
    this.fusion, {
    super.key,
    this.cap,
  });

  /// Số tháp mang được, hiện trước phần khắc quái.
  final int? cap;
  final Set<RobotType> enemies;
  final Set<TowerType> towers;
  final Fusion? fusion;

  @override
  Widget build(BuildContext context) {
    final elements = {
      for (final t in towers) t.element,
      if (fusion case final f?) ...[f.base.element, f.other.element],
    };
    final open = enemies.where((r) => !elements.contains(r.affinity.$1));
    final done = enemies.length - open.length;
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (cap case final most?)
          Text(
            'Tháp · ${towers.length}/$most',
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
          ),
        Text(
          'Khắc $done/${enemies.length} loài quái',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: open.isEmpty ? GcColors.pulse : GcColors.energy,
          ),
        ),
        if (open.isNotEmpty)
          Text(
            'Thiếu ${{for (final r in open) r.affinity.$1.label}.join(' · ')}',
            style: const TextStyle(fontSize: 12.5, color: GcColors.textMuted),
          ),
      ],
    );
  }
}

class HerdTile extends StatefulWidget {
  const HerdTile(this.herd, {super.key, this.known = true});
  final Herd herd;
  final bool known;
  @override
  State<HerdTile> createState() => _HerdTileState();
}

class _HerdTileState extends State<HerdTile> {
  bool expanded = false;
  @override
  void didUpdateWidget(HerdTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.herd != widget.herd) expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.herd;
    final icon = ArtIcon('${h.name}_0', size: 62, zoom: 1.25);
    Widget line(bool fear) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        '${fear ? "Sợ" : "Chịu"} ${h.ranked(fear: fear).map((t) => t.label).join(" · ")}',
        style: TextStyle(
          fontSize: 12,
          color: fear ? GcColors.energy : GcColors.textMuted,
        ),
      ),
    );
    return Semantics(
      button: widget.known,
      expanded: expanded,
      child: GestureDetector(
        onTap: widget.known ? () => setState(() => expanded = !expanded) : null,
        child: SteelPlate(
          radius: 14,
          padding: const EdgeInsets.all(7),
          child: Column(
            children: [
              if (widget.known)
                icon
              else
                ColorFiltered(
                  colorFilter: const ColorFilter.mode(
                    Colors.black,
                    BlendMode.srcIn,
                  ),
                  child: icon,
                ),
              Text(
                widget.known ? h.label : 'Chưa gặp',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              if (widget.known) ...[
                line(true),
                line(false),
                if (expanded)
                  Text(
                    '${h.rule}. ${h.tip}.',
                    style: const TextStyle(fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
