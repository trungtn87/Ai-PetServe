import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/progress.dart';
import 'boss_intro.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';

/// Hàng quà ở căn cứ: kho linh kiện, việc hôm nay và huy hiệu.
class GiftBar extends StatefulWidget {
  const GiftBar({
    super.key,
    required this.progress,
    required this.worth,
    required this.now,
    required this.onChanged,
    required this.onPlay,
  });
  final Progress progress;

  /// Linh kiện một trận thắng ở bài đang chơi.
  final int worth;
  final DateTime Function() now;

  /// Vừa nhận quà hoặc xem huy hiệu mới, cần lưu lại.
  final VoidCallback onChanged;
  final ValueChanged<GameMode> onPlay;

  static const sheet = 'gifts';

  @override
  State<GiftBar> createState() => _GiftBarState();
}

class _GiftBarState extends State<GiftBar> with SingleTickerProviderStateMixin {
  // Kho đầy dần theo đồng hồ nên mỗi phút vẽ lại một lần.
  late final _clock = Timer.periodic(
    const Duration(minutes: 1),
    (_) => setState(() {}),
  );
  late final _rise = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  int _gained = 0;

  Progress get p => widget.progress;
  DateTime get _now => widget.now();

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    _rise.dispose();
    super.dispose();
  }

  void _collect() {
    final n = p.emptyDepot(_now, widget.worth);
    if (n == 0) return;
    setState(() => _gained = n);
    p.buzzSoft();
    if (!p.reduced) _rise.forward(from: 0);
    widget.onChanged();
  }

  String _wait(DateTime now) {
    if (p.gifts.depot.since == null) return 'Đánh trận đầu để mở';
    final minutes = (p.gifts.depot.left(now).inSeconds / 60).ceil();
    final h = minutes ~/ 60, m = minutes % 60;
    return 'Đầy sau ${[if (h > 0) '$h giờ', if (m > 0) '$m phút'].join(' ')}';
  }

  Future<void> _open(Widget sheet) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GcColors.background,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (_) => sheet,
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final now = _now;
    final parts = p.depotParts(now, widget.worth), fill = p.depotFill(now);
    final boxes = p.boxesReady(now), met = p.questsMet(now);
    final medals = p.medals;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 6,
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.passthrough,
              children: [
                _Tile(
                  key: const Key('depot'),
                  frame: 'crate',
                  title: 'Kho linh kiện',
                  sub: fill >= 1
                      ? 'Đầy rồi · nhận +$parts'
                      : parts > 0
                      ? 'Nhận +$parts'
                      : _wait(now),
                  tooltip: fill >= 1 ? null : _wait(now),
                  fill: fill,
                  lit: fill >= 1,
                  onTap: _collect,
                ),
                Positioned(
                  left: 8,
                  top: -6,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _rise,
                      builder: (_, _) => _rise.isAnimating
                          ? Transform.translate(
                              offset: Offset(0, -34 * _rise.value),
                              child: Opacity(
                                opacity: (2 - 2 * _rise.value).clamp(0, 1),
                                child: Text(
                                  '+$_gained',
                                  style: gcNumbers.copyWith(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: GcColors.energy,
                                    shadows: lifted,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: _Tile(
              key: const Key('quests'),
              frame: 'giftbox',
              title: 'Việc hôm nay',
              sub: boxes > 0 ? 'Mở hộp quà' : '$met/3 việc xong',
              fill: met / 3,
              lit: boxes > 0,
              onTap: () => _open(
                QuestSheet(
                  progress: p,
                  worth: widget.worth,
                  now: widget.now,
                  onChanged: widget.onChanged,
                  onPlay: widget.onPlay,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 50,
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.passthrough,
              children: [
                SteelTap(
                  key: const Key('medals'),
                  tooltip: 'Huy hiệu',
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  onTap: () {
                    if (p.gifts.seen != medals) {
                      p.gifts.seen = medals;
                      widget.onChanged();
                    }
                    _open(MedalSheet(progress: p));
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const ArtIcon(
                        'medal3',
                        size: 26,
                        zoom: 1.05,
                        plain: GcColors.energy,
                      ),
                      FittedBox(
                        child: Text(
                          '$medals/24',
                          style: gcNumbers.copyWith(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
                if (medals > p.gifts.seen)
                  Positioned(
                    right: -5,
                    top: -9,
                    child: CountBadge(
                      medals - p.gifts.seen,
                      label: 'huy hiệu mới',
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

/// Ô quà: hình bên trái, tên và thanh đầy bên phải.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.frame,
    required this.title,
    required this.sub,
    required this.fill,
    required this.lit,
    required this.onTap,
    this.tooltip,
  });
  final String frame, title, sub;
  final double fill;
  final bool lit;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => SteelTap(
    onTap: onTap,
    tooltip: tooltip,
    radius: 14,
    outline: lit ? GcColors.energy : null,
    padding: const EdgeInsets.fromLTRB(5, 3, 8, 4),
    child: Row(
      children: [
        ArtIcon(frame, size: 38, zoom: 1.05, plain: GcColors.amberTop),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  sub,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: lit ? GcColors.energy : GcColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              GiftMeter(fill, color: lit ? GcColors.energy : GcColors.core),
            ],
          ),
        ),
      ],
    ),
  );
}

class GiftMeter extends StatelessWidget {
  const GiftMeter(this.value, {super.key, this.color = GcColors.core});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: LinearProgressIndicator(
      minHeight: 5,
      value: value.clamp(0, 1),
      color: color,
      backgroundColor: GcColors.edge,
    ),
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .86,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// Ba việc của hôm nay và hộp quà.
class QuestSheet extends StatefulWidget {
  const QuestSheet({
    super.key,
    required this.progress,
    required this.worth,
    required this.now,
    required this.onChanged,
    required this.onPlay,
  });
  final Progress progress;
  final int worth;
  final DateTime Function() now;
  final VoidCallback onChanged;
  final ValueChanged<GameMode> onPlay;

  @override
  State<QuestSheet> createState() => _QuestSheetState();
}

class _QuestSheetState extends State<QuestSheet> {
  Progress get p => widget.progress;
  int _got = 0;

  void _openBox() {
    final n = p.openBoxes(widget.now(), widget.worth);
    if (n == 0) return;
    setState(() => _got = n);
    p.buzzSoft();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now(), ready = p.boxesReady(now);
    final opened = ready == 0 && p.questsMet(now) == 3;
    return _Sheet(
      title: 'Việc hôm nay',
      children: [
        // Có hộp chờ mở thì đưa lên trước, màn nhỏ khỏi phải cuộn.
        if (ready > 0) ...[..._box(ready, opened), const SizedBox(height: 14)],
        for (final q in p.quests(now)) ...[
          _quest(q, p.questCount(q, now)),
          const SizedBox(height: 8),
        ],
        if (ready == 0) ..._box(ready, opened),
      ],
    );
  }

  List<Widget> _box(int ready, bool opened) => [
    Center(
      child: Opacity(
        opacity: opened ? .45 : 1,
        child: const ArtIcon(
          'giftbox',
          size: 96,
          zoom: 1.05,
          plain: GcColors.amberTop,
        ),
      ),
    ),
    const SizedBox(height: 6),
    if (ready > 0)
      MainButton(
        'Mở hộp quà · +${ready * widget.worth}',
        key: const Key('open-box'),
        sub: ready > 1 ? 'Có $ready hộp đang chờ' : null,
        icon: Icons.redeem_rounded,
        onTap: _openBox,
      )
    else
      Text(
        opened
            ? '${_got > 0 ? 'Đã nhận $_got linh kiện. ' : ''}Mai có việc mới.'
            : 'Xong cả ba việc thì có hộp quà ${widget.worth} linh kiện. '
                  'Nghỉ ngày nào cũng không mất gì.',
        textAlign: TextAlign.center,
        style: TextStyle(color: opened ? GcColors.energy : GcColors.textMuted),
      ),
  ];

  Widget _quest(Quest q, int n) {
    final met = n >= q.goal;
    return SteelPlate(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            color: met ? GcColors.pulse : GcColors.textMuted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  q.mode.label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: GcColors.textMuted,
                  ),
                ),
                Text(
                  q.label,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: GiftMeter(
                        n / q.goal,
                        color: met ? GcColors.pulse : GcColors.core,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$n/${q.goal}',
                      style: gcNumbers.copyWith(fontSize: 12.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (!met) ...[
            const SizedBox(width: 8),
            SteelTap(
              key: Key('play-${q.mode.name}'),
              colors: GcColors.amber,
              onTap: () {
                Navigator.pop(context);
                widget.onPlay(q.mode);
              },
              child: const Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  'Chơi',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: GcColors.ink,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Bảng 24 huy hiệu, mỗi hàng ba bậc đồng, bạc, vàng.
class MedalSheet extends StatelessWidget {
  const MedalSheet({super.key, required this.progress});
  final Progress progress;

  @override
  Widget build(BuildContext context) => _Sheet(
    title: 'Huy hiệu · ${progress.medals}/24',
    children: [
      for (final m in Medal.values) ...[_row(m), const SizedBox(height: 8)],
    ],
  );

  Widget _medal(int tier) {
    const colors = [Color(0xffcd895c), Color(0xffc4d8eb), GcColors.energy];
    final color = colors[tier - 1];
    final icon = ArtIcon('medal$tier', size: 36, zoom: 1.05, plain: color);
    return tier == 3
        ? icon
        : ColorFiltered(
            colorFilter: ColorFilter.mode(color, BlendMode.color),
            child: icon,
          );
  }

  Widget _row(Medal m) {
    final value = m.value(progress), tier = m.tier(progress);
    final goal = tier < 3 ? m.goals[tier] : m.goals.last;
    return SteelPlate(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      outline: tier == 3 ? GcColors.energy : null,
      child: Row(
        children: [
          Semantics(
            label: 'Đạt $tier trên 3 bậc',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 1; i <= 3; i++)
                  Opacity(opacity: i <= tier ? 1 : .16, child: _medal(i)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.label,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  tier == 3 ? '$value ${m.unit}' : '$value/$goal ${m.unit}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: GcColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                GiftMeter(
                  value / goal,
                  color: tier == 3 ? GcColors.energy : GcColors.core,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
