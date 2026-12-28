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
  const TileGrid({super.key, required this.children, this.least = 104});
  final List<Widget> children;
  final double least;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 8.0;
      final want =
          least * MediaQuery.textScalerOf(context).scale(14).clamp(14, 24) / 14;
      final n = ((box.maxWidth + gap) / (want + gap)).floor().clamp(
        1,
        children.length.clamp(1, 4),
      );
      return Column(
        children: [
          for (var i = 0; i < children.length; i += n)
            Padding(
              padding: const EdgeInsets.only(bottom: gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + n; j++) ...[
                      if (j > i) const SizedBox(width: gap),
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

/// Thẻ tháp ở màn chuẩn bị. Đang mang thì nền sáng, chưa mang thì nền thép.
class TowerTile extends StatelessWidget {
  const TowerTile(
    this.type, {
    super.key,
    required this.progress,
    required this.selected,
    required this.onTap,
    this.fusion,
    this.banned = false,
  });
  final TowerType type;
  final Fusion? fusion;
  final Progress progress;
  final bool selected, banned;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final detail = fusion != null
        ? fusion!.pair
        : 'Cấp ${p.level(type)} · Đòn ${p.rounds(type)}';
    return SteelTap(
      onTap: onTap,
      selected: selected,
      radius: 14,
      colors: selected ? GcColors.selected : GcColors.steel,
      outline: selected ? GcColors.core : null,
      padding: const EdgeInsets.fromLTRB(5, 5, 5, 7),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              TowerIcon(
                type,
                coating: p.command.paint(type),
                size: 74,
                tier: fusion == null ? towerTier(p.level(type)) : 0,
                fusion: fusion,
                apex: fusion == null ? p.apex[type] : null,
              ),
              Positioned(
                right: 0,
                top: 0,
                child: Icon(
                  selected
                      ? Icons.check_circle
                      : banned
                      ? Icons.block
                      : Icons.add_circle_outline,
                  size: 20,
                  color: selected
                      ? GcColors.core
                      : banned
                      ? GcColors.enemy
                      : GcColors.textMuted,
                ),
              ),
            ],
          ),
          Text(
            fusion?.label ?? type.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: GcColors.text,
            ),
          ),
          if (fusion == null)
            Text(
              type.element.label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: GcColors.tower(type),
              ),
            ),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: GcColors.textMuted),
          ),
          if (fusion == null && p.apex[type] != null)
            Text(
              p.apex[type]!.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: GcColors.energy,
              ),
            ),
          const SizedBox(height: 2),
          if (banned)
            const Text(
              'Cấm',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: GcColors.enemy,
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.bolt, size: 15, color: GcColors.energy),
                Text(
                  '${fusion?.cost ?? type.cost}',
                  semanticsLabel: '${fusion?.cost ?? type.cost} năng lượng',
                  style: gcNumbers.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: GcColors.text,
                  ),
                ),
              ],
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
    this.progress,
  });
  final Progress? progress;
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
    return SteelPlate(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Đội này khắc $done trên ${enemies.length} loài quái',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: open.isEmpty ? GcColors.pulse : GcColors.energy,
            ),
          ),
          if (open.isNotEmpty)
            Text(
              'Còn thiếu ${{for (final r in open) r.affinity.$1.label}.join(' · ')}',
              style: const TextStyle(fontSize: 12.5, color: GcColors.textMuted),
            ),
          if (progress case final p? when towers.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                for (final type in towers)
                  Expanded(
                    child: Tooltip(
                      message: '${type.label} · ${type.cost} năng lượng',
                      child: Column(
                        children: [
                          SizedBox(
                            height: 44,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: TowerIcon(
                                type,
                                size: 46,
                                coating: p.command.paint(type),
                                tier: towerTier(p.level(type)),
                                apex: p.apex[type],
                              ),
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.bolt,
                                  size: 14,
                                  color: GcColors.energy,
                                ),
                                Text(
                                  '${type.cost}',
                                  style: gcNumbers.copyWith(
                                    color: GcColors.energy,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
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
