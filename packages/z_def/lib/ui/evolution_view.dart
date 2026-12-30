import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/elements.dart';
import '../core/evolution.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';

extension MutationIcon on Mutation {
  IconData get icon => switch (this) {
    Mutation.armor => Icons.security,
    Mutation.shield => Icons.bubble_chart,
    Mutation.resist => Icons.pets,
    Mutation.divide => Icons.call_split,
    Mutation.scatter => Icons.open_in_full,
    Mutation.flank => Icons.turn_slight_right,
  };
}

class MutationInfo extends StatelessWidget {
  const MutationInfo(this.mutation, {super.key, this.reason, this.robots});
  final Mutation mutation;
  final String? reason;
  final Iterable<RobotType>? robots;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 12),
      Row(
        children: [
          Icon(mutation.icon, color: GcColors.mutation),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              mutation.label,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: GcColors.mutation,
              ),
            ),
          ),
        ],
      ),
      if (reason != null)
        Padding(padding: const EdgeInsets.only(top: 10), child: Text(reason!)),
      if (robots != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            robots!.map((r) => r.label).join(' · '),
            style: const TextStyle(color: GcColors.pulse),
          ),
        ),
      const SizedBox(height: 8),
      Text(
        mutation.hint,
        style: const TextStyle(color: GcColors.core, height: 1.5),
      ),
    ],
  );
}

class DiscoveryView extends StatefulWidget {
  const DiscoveryView({
    super.key,
    required this.discovery,
    required this.robots,
    required this.onWorkshop,
    required this.onContinue,
  });
  final Discovery discovery;
  final Set<RobotType> robots;
  final VoidCallback onWorkshop, onContinue;
  @override
  State<DiscoveryView> createState() => _DiscoveryViewState();
}

class _DiscoveryViewState extends State<DiscoveryView> {
  bool details = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.discovery;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          _mutants(d.mutation),
          const SizedBox(height: 14),
          const Text(
            'Quái vừa tiến hóa',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 26,
              shadows: lifted,
            ),
          ),
          const SizedBox(height: 16),
          SteelPlate(
            radius: 18,
            outline: GcColors.mutation.withValues(alpha: .6),
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.level < 5
                      ? 'TỪ BÀI ${d.level + 1}'
                      : 'CHƯƠNG ${chapterOf(d.level + 1)} · BÀI ${stageOf(d.level + 1)}',
                  style: const TextStyle(
                    color: GcColors.textMuted,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                MutationInfo(
                  d.mutation,
                  reason: d.displayReason,
                  robots: widget.robots,
                ),
                if (details) ...[
                  const Divider(height: 28),
                  for (final r in widget.robots)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        '${r.label} · ${r.hp} máu gốc · ${r.speedTenths / 10} ô/giây\n${r.counter}${r.gardenPest ? '\n${r.scout}' : ''}',
                      ),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => setState(() => details = !details),
            icon: Icon(details ? Icons.expand_less : Icons.expand_more),
            label: Text(details ? 'Thu gọn' : 'Xem quái'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: widget.onWorkshop,
            child: const Text('Đến Cây tiến hóa'),
          ),
          const SizedBox(height: 8),
          MainButton('Tiếp tục', onTap: widget.onContinue),
        ],
      ),
    );
  }

  /// Tối đa ba loài vừa đột biến đứng trên quầng tím, dấu đột biến ở góc.
  Widget _mutants(Mutation m) {
    final shown = widget.robots.take(3).toList();
    return SizedBox(
      height: 132,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: [Color(0xaa8a3fd0), Color(0x008a3fd0)],
                stops: [.1, .7],
              ),
            ),
            child: SizedBox(width: 340, height: 132),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final r in shown) ArtIcon.robot(r, size: 88)],
          ),
          Align(
            alignment: shown.isEmpty
                ? Alignment.center
                : Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xff30204f),
                border: Border.all(color: GcColors.mutation, width: 2),
              ),
              child: Icon(m.icon, size: 26, color: GcColors.mutation),
            ),
          ),
        ],
      ),
    );
  }
}
