import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';
import '../core/progress.dart';
import 'boss_look.dart';
import 'palette.dart';
import 'steel.dart';

/// Số lần quái trâu hơn, viết kiểu Việt: 2,3 rồi 12.
String times(double value) => value < 10
    ? value.toStringAsFixed(1).replaceFirst('.', ',').replaceFirst(',0', '')
    : value.round().toString();

/// Năm bậc đợt thêm và phần thưởng của từng bậc.
class ExtraLadder extends StatelessWidget {
  const ExtraLadder({
    super.key,
    required this.done,
    this.next,
    this.broken,
    this.core,
  });

  /// Số đợt đã qua, đợt sắp đánh và đợt vỡ tường.
  final int done;
  final int? next, broken;

  /// Lõi còn chờ ở bậc ba.
  final BossKind? core;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.2,
    child: Row(
      children: [
        for (var i = 1; i <= Extra.most; i++)
          Expanded(
            child: Semantics(
              label:
                  'Đợt thêm $i, thưởng thêm ${Extra.shares[i]} phần trăm${i <= done ? ', đã qua' : ''}',
              excludeSemantics: true,
              child: _step(i),
            ),
          ),
      ],
    ),
  );

  Widget _step(int i) {
    final color = i == broken
        ? GcColors.enemy
        : i <= done
        ? GcColors.pulse
        : i == next
        ? GcColors.energy
        : GcColors.panelBorder;
    final bright = i <= done || i == next || i == broken;
    Widget line(bool shown, bool lit) => Expanded(
      child: Container(
        height: 4,
        color: !shown
            ? Colors.transparent
            : lit
            ? GcColors.pulse
            : GcColors.panelBorder,
      ),
    );
    return Column(
      children: [
        SizedBox(
          height: 40,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Row(
                children: [
                  line(i > 1, i <= done),
                  line(i < Extra.most, i < done),
                ],
              ),
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                child: Text(
                  '$i',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: bright ? GcColors.ink : GcColors.text,
                  ),
                ),
              ),
              if (core != null && i == Extra.coreAt)
                Align(
                  alignment: const Alignment(.75, -1),
                  child: Icon(Icons.hexagon, size: 18, color: core!.color),
                ),
            ],
          ),
        ),
        FittedBox(
          child: Text(
            '+${Extra.shares[i]}%',
            style: gcNumbers.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: i <= done ? GcColors.text : GcColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

/// Màn chọn sau khi giữ được tường: đánh tiếp hay cất thưởng.
class ExtraOffer extends StatelessWidget {
  const ExtraOffer({
    super.key,
    required this.place,
    required this.stars,
    required this.cleared,
    required this.holding,
    required this.ahead,
    required this.risk,
    required this.harder,
    required this.wall,
    required this.mech,
    this.waiting,
    this.gained,
    this.warning,
    required this.onBank,
    required this.onMore,
  });
  final String place, mech;

  /// Linh kiện thêm đang giữ, sẽ có nếu qua đợt tới và còn lại nếu vỡ tường.
  final int stars, cleared, holding, ahead, risk, wall;
  final double harder;

  /// Lõi còn chờ ở đợt 3 và lõi vừa nhận.
  final BossKind? waiting, gained;
  final Widget? warning;
  final VoidCallback onBank, onMore;

  @override
  Widget build(BuildContext context) {
    final next = cleared + 1;
    return Column(
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    cleared == 0
                        ? 'Đã giữ được tường'
                        : 'Qua đợt thêm $cleared',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 28,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      shadows: [
                        Shadow(color: Color(0xff080b10), offset: Offset(0, 3)),
                      ],
                    ),
                  ),
                  Text(
                    '$place · $stars sao đã chắc chắn',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: GcColors.pulse,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SteelPlate(
                    radius: 14,
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          cleared == 0
                              ? 'Thưởng thêm'
                              : 'Đang giữ +$holding linh kiện',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: cleared == 0
                                ? GcColors.text
                                : GcColors.energy,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ExtraLadder(done: cleared, next: next, core: waiting),
                        if (gained case final kind?)
                          _note('+1 lõi ${kind.label}', kind.color)
                        else if (waiting case final kind?)
                          _note(
                            'Qua đợt thêm ${Extra.coreAt} lần đầu ở chương này: 1 lõi ${kind.label}',
                            kind.color,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SteelPlate(
                    radius: 14,
                    outline: GcColors.energy,
                    colors: const [Color(0xff4a3714), Color(0xff2f240f)],
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Đánh tiếp đợt thêm $next',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: GcColors.energy,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final line in [
                          'Quái trâu gấp ${times(harder)} lần lúc đầu, ra dày hơn.',
                          'Tháp, năng lượng và máu tường giữ nguyên.',
                          'Gọi được $mech ra giữ tường.',
                          risk == 0
                              ? 'Qua thì được +$ahead linh kiện, vỡ tường không mất gì.'
                              : 'Qua thì giữ +$ahead linh kiện, vỡ tường thì còn +$risk.',
                        ])
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 7, right: 8),
                                  child: Icon(
                                    Icons.circle,
                                    size: 7,
                                    color: GcColors.energy,
                                  ),
                                ),
                                Expanded(child: Text(line)),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          'Tường còn $wall%',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: wall < 35 ? GcColors.enemy : GcColors.pulse,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Sao và linh kiện của bài không bao giờ mất.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: GcColors.textMuted),
                  ),
                  ?warning,
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
          child: Row(
            children: [
              _choice('Cất thưởng', onBank, GcColors.steel),
              const SizedBox(width: 8),
              _choice('Đánh tiếp', onMore, GcColors.amber),
            ],
          ),
        ),
      ],
    );
  }

  static Widget _note(String text, Color color) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontWeight: FontWeight.w600, color: color),
    ),
  );

  static Widget _choice(String label, VoidCallback act, List<Color> colors) =>
      Expanded(
        child: SizedBox(
          height: 54,
          child: SteelPlate(
            colors: colors,
            radius: 20,
            child: SizedBox.expand(
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: act,
                child: FittedBox(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Phần đợt thêm ở màn kết quả.
class ExtraSummary extends StatelessWidget {
  const ExtraSummary({
    super.key,
    required this.cleared,
    required this.lost,
    required this.parts,
    required this.best,
    this.core,
  });
  final int cleared, parts, best;
  final bool lost;
  final BossKind? core;

  @override
  Widget build(BuildContext context) => SteelPlate(
    radius: 14,
    outline: lost ? null : GcColors.energy,
    colors: lost
        ? GcColors.steel
        : const [Color(0xff4a3714), Color(0xff2f240f)],
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          lost
              ? 'Dừng ở đợt thêm ${cleared + 1}'
              : 'Cất được $cleared đợt thêm',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: lost ? GcColors.enemy : GcColors.energy,
          ),
        ),
        const SizedBox(height: 6),
        ExtraLadder(done: cleared, broken: lost ? cleared + 1 : null),
        const SizedBox(height: 8),
        _line(
          Icons.memory,
          GcColors.energy,
          '+$parts linh kiện thêm${lost && parts > 0 ? ', còn một phần ba' : ''}',
        ),
        if (core case final kind?)
          _line(Icons.hexagon, kind.color, '+1 lõi ${kind.label}'),
        if (best > 0)
          Text(
            'Kỷ lục ở bài này: $best đợt thêm',
            style: const TextStyle(color: GcColors.pulse),
          ),
      ],
    ),
  );

  static Widget _line(IconData icon, Color color, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
