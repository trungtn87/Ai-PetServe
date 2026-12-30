import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/command.dart';
import '../core/config.dart';
import '../core/progress.dart';
import 'art.dart';
import 'board_painter.dart' show TowerIcon;
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

const _active = GcColors.selected;
const _title = TextStyle(
  fontSize: 16,
  fontWeight: FontWeight.w800,
  color: GcColors.text,
);
const _small = TextStyle(
  fontSize: 12,
  color: GcColors.textMuted,
  fontWeight: FontWeight.w600,
);

Future<void> showCommand(
  BuildContext context,
  Progress p,
  VoidCallback save,
) async {
  final release = ZArt.supplement({
    for (final t in p.opened)
      if (t.ownSheet || towerTier(p.level(t)) > 0) 'tower_${t.name}',
  });
  try {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CommandView(progress: p, onChanged: save),
      ),
    );
  } finally {
    release();
  }
}

class CommandBadge extends StatelessWidget {
  const CommandBadge(this.command, {super.key, this.onTap});
  final CommandProgress command;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final side = onTap == null ? 60.0 : 46.0;
    final circle = Container(
      width: side,
      height: side,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: GcColors.amber,
        ),
        border: Border.all(color: Colors.white, width: 2.5),
      ),
      child: FittedBox(
        child: Text(
          '${command.level}',
          style: gcNumbers.copyWith(
            color: GcColors.ink,
            fontSize: side * .48,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
    if (onTap == null) return circle;
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: 'Chỉ huy cấp ${command.level}',
        child: InkWell(
          key: const Key('command'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Stack(
            children: [
              SizedBox(
                height: 44,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.military_tech,
                        color: GcColors.energy,
                        size: 26,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Chỉ huy ${command.level}',
                        style: const TextStyle(
                          color: GcColors.core,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 15),
                    ],
                  ),
                ),
              ),
              if (command.unseen)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class CommandView extends StatefulWidget {
  const CommandView({
    super.key,
    required this.progress,
    required this.onChanged,
  });
  final Progress progress;
  final VoidCallback onChanged;
  @override
  State<CommandView> createState() => _CommandViewState();
}

class _CommandViewState extends State<CommandView> {
  Progress get p => widget.progress;
  CommandProgress get command => p.command;
  bool painting = false;
  late TowerType tower = p.opened.first;
  late final bool migrated;
  @override
  void initState() {
    super.initState();
    migrated = command.backfilled;
    if (migrated || command.unseen) {
      command.backfilled = command.unseen = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged();
      });
    }
  }

  void changed() {
    setState(() {});
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final value = commandLevel(command.xp), next = rewardAt(value.level + 1);
    return Scaffold(
      backgroundColor: GcColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                TopBar(
                  title: 'Chỉ huy',
                  parts: p.parts,
                  onBack: () => Navigator.pop(context),
                ),
                Expanded(
                  child: ListView(
                    key: ValueKey(painting),
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
                    children: [
                      SteelPlate(
                        padding: const EdgeInsets.all(11),
                        child: Row(
                          children: [
                            CommandBadge(command),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Chỉ huy cấp ${value.level}',
                                    style: _title.copyWith(fontSize: 18),
                                  ),
                                  const SizedBox(height: 7),
                                  _bar(value),
                                  const SizedBox(height: 5),
                                  Text(
                                    '${value.within}/${value.required}${next == null ? "" : " · Cấp ${value.level + 1} mở $next"}',
                                    style: _small,
                                  ),
                                  if (migrated)
                                    const Text(
                                      'Đã tính từ tiến trình cũ',
                                      style: TextStyle(
                                        color: GcColors.core,
                                        fontSize: 13,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final isPaint in [false, true]) ...[
                            if (isPaint) const SizedBox(width: 10),
                            Expanded(
                              child: SteelTap(
                                selected: painting == isPaint,
                                outline: painting == isPaint
                                    ? GcColors.core
                                    : null,
                                colors: painting == isPaint
                                    ? _active
                                    : GcColors.steel,
                                onTap: () => setState(() => painting = isPaint),
                                child: Center(
                                  child: FittedBox(
                                    child: Text(
                                      isPaint ? 'Sơn tháp' : 'Học thuyết',
                                      style: _title,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (painting)
                        ...paints()
                      else
                        _DoctrineList(command, changed),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> paints() {
    final current = command.paint(tower);
    final unlocked = TowerPaint.values
        .where((c) => c.level <= command.level)
        .length;
    TowerIcon icon(TowerType t, TowerPaint? paint, double size) =>
        TowerIcon(t, tier: towerTier(p.level(t)), coating: paint, size: size);
    return [
      const Text('Chọn tháp', style: _title),
      const SizedBox(height: 6),
      SizedBox(
        height: 66,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final t in p.opened)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SteelTap(
                  tooltip: t.label,
                  selected: tower == t,
                  outline: tower == t ? GcColors.energy : null,
                  onTap: () => setState(() => tower = t),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: icon(t, command.paint(t), 60),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Text('Sơn của ${tower.label} · Mở $unlocked/14', style: _title),
      const SizedBox(height: 8),
      LayoutBuilder(
        builder: (context, box) {
          final cols =
              box.maxWidth < 335 &&
                  MediaQuery.textScalerOf(context).scale(12) > 14
              ? 2
              : 3;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final color in <TowerPaint?>[null, ...TowerPaint.values])
                SizedBox(
                  width: (box.maxWidth - 8 * (cols - 1)) / cols,
                  child: SteelTap(
                    onTap: color != null && color.level > command.level
                        ? null
                        : () {
                            command.applyPaint(tower, color);
                            changed();
                          },
                    selected: color == current,
                    outline: color == current ? GcColors.energy : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        icon(tower, color, 54),
                        FittedBox(
                          child: Text(
                            color?.label ?? 'Màu gốc',
                            style: _title.copyWith(fontSize: 14),
                          ),
                        ),
                        FittedBox(
                          child: Text(
                            color == current
                                ? 'Đang dùng'
                                : color == null || color.level <= command.level
                                ? 'Đã mở'
                                : 'Cấp ${color.level}',
                            style: _small.copyWith(
                              color: color == current ? GcColors.energy : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ];
  }
}

Widget _bar(CommandLevel value) => LinearProgressIndicator(
  minHeight: 10,
  borderRadius: BorderRadius.circular(6),
  color: GcColors.core,
  backgroundColor: GcColors.edge,
  value: value.within / value.required,
);

class _DoctrineList extends StatelessWidget {
  const _DoctrineList(this.command, this.changed, {this.team});
  final CommandProgress command;
  final VoidCallback changed;
  final int? team;
  @override
  Widget build(BuildContext context) {
    final selected = command.doctrines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Đang mang ${selected.length}/${command.slots}',
              style: _title,
            ),
            Text(
              selected.length == command.slots
                  ? 'Chạm để bỏ trước khi đổi'
                  : 'Chiến dịch từ Chương 6',
              style: _small,
            ),
          ],
        ),
        for (final d in Doctrine.values) tile(d, selected.contains(d)),
      ],
    );
  }

  Widget tile(Doctrine d, bool chosen) {
    final locked = d.level > command.level;
    final (icon, color) = switch (d) {
      Doctrine.slayer => (Icons.gps_fixed, GcColors.enemy),
      Doctrine.range => (Icons.arrow_upward, GcColors.slow),
      Doctrine.mechanic => (Icons.build, GcColors.energy),
      Doctrine.elite => (Icons.filter_4, GcColors.core),
      Doctrine.focus => (Icons.keyboard_double_arrow_up, GcColors.amberTop),
      Doctrine.capital => (Icons.bolt, GcColors.pulse),
      Doctrine.burst => (Icons.flash_on, GcColors.mutation),
      Doctrine.counter => (Icons.shield, GcColors.cannon),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SteelTap(
        key: ValueKey('doctrine-${d.name}'),
        selected: chosen,
        outline: chosen ? color : null,
        onTap: locked
            ? null
            : () {
                if (command.toggle(d)) changed();
              },
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(locked ? Icons.lock : icon, color: color, size: 22),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.label, style: _title),
                  _trade(d, team),
                ],
              ),
            ),
            if (chosen)
              const Icon(Icons.check_circle, color: GcColors.core)
            else if (locked)
              Text('Cấp ${d.level}', style: _small),
          ],
        ),
      ),
    );
  }
}

Widget _trade(Doctrine d, int? team) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(d.gain, style: _small.copyWith(color: GcColors.pulse)),
    Text(d.loss, style: _small.copyWith(color: GcColors.enemy)),
    if (d == Doctrine.elite && team != null)
      Text(
        'Đội $team loại · ${team <= 4 ? "Được +11%" : "Mất 6%"}',
        style: _small.copyWith(color: GcColors.energy),
      ),
  ],
);

class DoctrineRow extends StatelessWidget {
  const DoctrineRow(this.command, this.team, this.changed, {super.key});
  final CommandProgress command;
  final int team;
  final VoidCallback changed;
  @override
  Widget build(BuildContext context) => SteelTap(
    key: const Key('doctrine-picker'),
    onTap: () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GcColors.background,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .88,
          child: StatefulBuilder(
            builder: (context, refresh) => Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('Học thuyết', style: _title)),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Xong'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      child: _DoctrineList(command, () {
                        refresh(() {});
                        changed();
                      }, team: team),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    child: Row(
      children: [
        const Icon(Icons.military_tech, size: 22, color: GcColors.energy),
        const SizedBox(width: 8),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                const Text('Học thuyết', style: _title),
                const SizedBox(width: 8),
                Text(
                  command.doctrines.isEmpty
                      ? 'Chưa mang · Chạm để chọn'
                      : command.doctrines.map((d) => d.label).join(' · '),
                  style: _small.copyWith(
                    color: command.doctrines.isEmpty
                        ? GcColors.textMuted
                        : GcColors.pulse,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        const Icon(Icons.edit, size: 18),
      ],
    ),
  );
}

/// Được và mất của các học thuyết đang mang, cho phần xem kỹ.
class DoctrineTrades extends StatelessWidget {
  const DoctrineTrades(this.command, this.team, {super.key});
  final CommandProgress command;
  final int team;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final d in command.doctrines) ...[
        Text(d.label, style: _title),
        _trade(d, team),
      ],
    ],
  );
}

class CommandResult extends StatelessWidget {
  const CommandResult(this.progress, this.before, this.save, {super.key});
  final Progress progress;
  final int before;
  final Future<void> Function() save;
  @override
  Widget build(BuildContext context) {
    final xp = progress.command.xp,
        start = commandLevel(before).level,
        end = commandLevel(xp).level;
    final gifts = [
      for (var level = start + 1; level <= end && level <= 24; level++)
        ?rewardAt(level),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SteelTap(
        key: const Key('command-result'),
        onTap: () => showCommand(context, progress, () => unawaited(save())),
        child: TweenAnimationBuilder<double>(
          duration: progress.reduced
              ? Duration.zero
              : const Duration(milliseconds: 900),
          tween: Tween(
            begin: progress.reduced ? xp.toDouble() : before.toDouble(),
            end: xp.toDouble(),
          ),
          builder: (context, now, _) {
            final value = commandLevel(now.round());
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Chỉ huy cấp ${value.level} · +${xp - before}',
                  style: _title,
                ),
                const SizedBox(height: 6),
                _bar(value),
                if (gifts.isNotEmpty && value.level == end)
                  Text(
                    'Đã mở · ${gifts.join(" · ")}',
                    style: _small.copyWith(color: GcColors.energy),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
