import 'package:material_ui/material_ui.dart';

import '../core/area_book.dart';
import 'palette.dart';

class AreaRanking extends StatelessWidget {
  const AreaRanking(this.entry, {this.latest, super.key});
  final AreaEntry entry;
  final AreaResult? latest;
  @override
  Widget build(BuildContext context) {
    final marks = entry.marks;
    String date(int stamp) {
      final d = DateTime.fromMillisecondsSinceEpoch(stamp);
      return '${d.day}/${d.month}/${d.year}';
    }

    final recent = entry.best.indexWhere((v) => v == latest);
    final rows = <(String, int, bool)>[
      ('Mốc Vàng', marks.gold, false),
      ('Máy tính kỹ · Bạc', marks.silver, false),
      ('Mốc qua khu', marks.pass, false),
      ('Máy xếp cho có', marks.fill, false),
      for (final (i, v) in entry.best.indexed)
        ('Bạn · ${date(v.date)}', v.score, i == recent),
      if (latest != null && recent < 0) ('Ván vừa đánh', latest!.score, true),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Text(
            'Xếp hạng',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ),
        for (final (label, score, lit) in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
            decoration: BoxDecoration(
              color: lit ? GcColors.tealBottom : null,
              border: const Border(bottom: BorderSide(color: GcColors.edge)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    lit ? '★ $label' : label,
                    style: TextStyle(
                      color: lit ? GcColors.energy : GcColors.text,
                    ),
                  ),
                ),
                Text(
                  '$score',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: lit ? GcColors.energy : GcColors.core,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
