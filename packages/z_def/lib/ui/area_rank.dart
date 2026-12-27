import 'package:material_ui/material_ui.dart';

import '../core/progress.dart';
import 'palette.dart';
import 'steel.dart';

String points(int n) => n.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]}.',
);

const medalColors = [
  GcColors.textMuted,
  Color(0xffd89058),
  Color(0xffccdaec),
  GcColors.energy,
];

class AreaMedal extends StatelessWidget {
  const AreaMedal(this.rank, {super.key, this.size = 22});
  final int rank;
  final double size;
  @override
  Widget build(BuildContext context) => Icon(
    Icons.workspace_premium_rounded,
    size: size,
    color: medalColors[rank],
    semanticLabel: const ['', 'Đồng', 'Bạc', 'Vàng'][rank],
  );
}

class AreaRank extends StatelessWidget {
  const AreaRank(this.entry, {super.key, this.latest, this.playing});
  final AreaEntry entry;
  final AreaPay? latest;
  final int? playing;
  @override
  Widget build(BuildContext context) {
    final marks = entry.marks!;
    final rows = <(String, int, int, bool)>[
      if (playing case final score?)
        ('Đang chơi', score, entry.medalFor(score), true),
      ('Mốc Vàng', marks.gold, 3, false),
      ('Máy tính kỹ · Bạc', marks.silver, 2, false),
      ('Mốc qua khu', marks.pass, 1, false),
      ('Máy xếp cho có', marks.fill, 0, false),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (i, r) in entry.top.indexed) {
      final date = DateTime.fromMillisecondsSinceEpoch(r.day);
      final item = (
        '${i + 1}   Bạn · ${date.day}/${date.month}/${date.year}',
        r.score,
        -1,
        latest?.rank == i,
      );
      final at = rows.indexWhere((row) => row.$2 < r.score);
      rows.insert(at < 0 ? rows.length : at, item);
    }
    if (latest?.rank == -1) {
      rows.add(('Ván này', latest!.result.score, -1, true));
    }
    return SteelPlate(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Xếp hạng khu ${entry.id}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          const SizedBox(height: 5),
          for (final (label, score, medal, selected) in rows)
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xff134d49)
                    : const Color(0x42050e1a),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: selected ? GcColors.core : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  if (medal >= 0) ...[
                    medal == 0
                        ? const Icon(
                            Icons.memory,
                            size: 19,
                            color: GcColors.textMuted,
                          )
                        : AreaMedal(medal, size: 19),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: TextStyle(
                            color: selected
                                ? GcColors.core
                                : medal < 0
                                ? GcColors.text
                                : GcColors.textMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    points(score),
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: selected
                          ? GcColors.core
                          : medal < 0
                          ? GcColors.text
                          : medalColors[medal],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
