import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/progress.dart';
import 'boss_look.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

class ChapterChest extends StatelessWidget {
  const ChapterChest(this.p, {super.key, required this.collect});
  final Progress p;
  final VoidCallback collect;

  @override
  Widget build(BuildContext context) {
    final c = p.chapter, stars = p.chapterStars(c), amount = p.chestParts(c);
    final opened = p.chests[c] ?? 0;
    final hint = opened == 2
        ? 'Đã mở đủ'
        : stars == 15
        ? 'Đủ 15 sao, mở ngay'
        : stars < 10
        ? 'Thêm ${10 - stars} sao mở phần một'
        : 'Thêm ${15 - stars} sao mở phần hai';
    return SteelPlate(
      outline: amount > 0 ? GcColors.energy : null,
      padding: const EdgeInsets.fromLTRB(5, 7, 9, 7),
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: opened.toDouble()),
            duration: p.reduced
                ? Duration.zero
                : const Duration(milliseconds: 460),
            builder: (_, value, child) => Transform.scale(
              scale: p.reduced || value == opened
                  ? 1
                  : 1 + .22 * math.sin(math.pi * (opened - value)).abs(),
              child: child,
            ),
            child: Opacity(
              opacity: opened == 2 ? .5 : 1,
              child: const ArtIcon(
                'giftbox',
                size: 61,
                zoom: 1.1,
                plain: GcColors.amberTop,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  child: Text(
                    'Rương Chương $c',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    children: [
                      LinearProgressIndicator(
                        value: stars / 15,
                        minHeight: 13,
                        backgroundColor: GcColors.edge,
                        color: GcColors.energy,
                        semanticsLabel: '$stars trên 15 sao',
                      ),
                      const Align(
                        alignment: Alignment(1 / 3, 0),
                        child: SizedBox(
                          height: 13,
                          width: 3,
                          child: ColoredBox(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hint,
                  style: const TextStyle(
                    fontSize: 13,
                    color: GcColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (opened < 2) ...[
            const SizedBox(width: 8),
            SizedBox(
              width: 73,
              child: MainButton(
                'Mở',
                key: const Key('chest-open'),
                sub: amount == 0 ? null : '+$amount',
                onTap: amount > 0 ? collect : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ChapterIndex extends StatefulWidget {
  const ChapterIndex(this.progress, {super.key, required this.collect});
  final Progress progress;
  final VoidCallback collect;
  @override
  State<ChapterIndex> createState() => _ChapterIndexState();
}

typedef ChapterChoice = ({int chapter, int? level});

class _ChapterIndexState extends State<ChapterIndex> {
  final _scroll = ScrollController();
  Progress get p => widget.progress;
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _choose(int c, [int? n]) =>
      Navigator.pop<ChapterChoice>(context, (chapter: c, level: n));

  @override
  Widget build(BuildContext context) {
    final ready = p.readyChapters.toList(), near = p.closestStage;
    final sum = ready.fold<int>(0, (total, c) => total + p.chestParts(c));
    final counts = p.perfectByZone;
    final small = MediaQuery.sizeOf(context).height < 700;
    return SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: small ? .95 : .82,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: GcColors.textMuted,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              SizedBox(
                height: small ? 45 : 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Center(
                      child: Text(
                        'Mục lục chương',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                        ),
                      ),
                    ),
                    if (p.unlockedChapter > 16)
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton(
                          tooltip: 'Tới Chương 1',
                          icon: const Icon(Icons.vertical_align_bottom_rounded),
                          onPressed: () =>
                              _scroll.jumpTo(_scroll.position.maxScrollExtent),
                        ),
                      ),
                  ],
                ),
              ),
              if (near != null || sum > 0) ...[
                Row(
                  children: [
                    if (near != null)
                      Expanded(
                        child: MainButton(
                          'Bài gần đủ sao nhất',
                          sub:
                              'Chương ${chapterOf(near)} · Bài ${stageOf(near)}',
                          onTap: () => _choose(chapterOf(near), near),
                        ),
                      ),
                    if (near != null && sum > 0) const SizedBox(width: 8),
                    if (sum > 0)
                      Expanded(
                        child: MainButton(
                          'Mở ${ready.length} rương',
                          sub: '+$sum linh kiện',
                          colors: const [GcColors.tealTop, GcColors.tealBottom],
                          onTap: () {
                            Navigator.pop(context);
                            widget.collect();
                          },
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  for (final z in Zone.values)
                    Expanded(
                      child: Column(
                        children: [
                          BossPortrait(
                            BossKind.at(z.index),
                            size: small ? 39 : 53,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: FittedBox(
                              child: Text(
                                z.label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          Text(
                            '${math.min(3, counts[z.index])}/3',
                            style: const TextStyle(
                              color: GcColors.energy,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const Text(
                'Đủ 15 sao ở 1 và 3 chương của khu thì nhận lõi trùm của khu.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: GcColors.textMuted),
              ),
              const SizedBox(height: 9),
              Expanded(
                child: Scrollbar(
                  controller: _scroll,
                  child: GridView.builder(
                    controller: _scroll,
                    key: const Key('chapter-grid'),
                    itemCount: p.unlockedChapter,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisExtent:
                          86 *
                          MediaQuery.textScalerOf(context)
                              .scale(1)
                              .clamp(1, 1.4),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 7,
                    ),
                    itemBuilder: (_, i) => _tile(p.unlockedChapter - i),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(int c) {
    final stars = p.chapterStars(c);
    return SteelTap(
      key: Key('chapter-$c'),
      onTap: () => _choose(c),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      selected: c == p.chapter,
      outline: c == p.chapter
          ? GcColors.core
          : stars == 15
          ? GcColors.energy
          : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$c',
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
          SizedBox(
            height: 18,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                Zone.of(c).label,
                style: const TextStyle(fontSize: 12, color: GcColors.textMuted),
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 17,
                  color: GcColors.energy,
                ),
                Text(
                  '$stars',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (p.readyChest(c))
                  const Icon(
                    Icons.redeem_rounded,
                    size: 17,
                    color: GcColors.pulse,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
