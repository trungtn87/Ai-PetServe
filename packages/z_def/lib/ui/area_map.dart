import '../core/area_bot.dart' show rateSnapshot;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/game.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'area_rank.dart';
import 'area_screen.dart';
import 'area_session.dart';
import 'art.dart';
import 'board_painter.dart';
import 'boss_look.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

class AreaMap extends StatefulWidget {
  const AreaMap({
    super.key,
    required this.campaign,
    this.seed,
    this.clock,
    this.rater,
  });
  final Campaign campaign;
  final int? seed;
  final DateTime Function()? clock;
  final AreaRater? rater;
  @override
  State<AreaMap> createState() => _AreaMapState();
}

class _AreaMapState extends State<AreaMap> {
  late final session = AreaSession(
    widget.campaign,
    seed: widget.seed,
    clock: widget.clock,
    rate: widget.rater ?? rateSnapshot,
  );
  Progress get p => session.p;
  AreaBook get book => p.areas;
  late int selected, visible;
  final _scroll = ScrollController();
  double stride = 90;
  bool playing = false, awaitingMarks = false;
  Zone get zone => Zone.values[(visible - 1) % 5];
  final _areas = <AreaEntry, Area>{};
  Area _area(AreaEntry e) => _areas.putIfAbsent(e, () => e.build(p));

  @override
  void initState() {
    super.initState();
    final old = session.open();
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Đã chốt ván cũ · +${old.parts} linh kiện')),
          );
        }
      });
    }
    selected = book.newest;
    awaitingMarks = book.entries[selected]!.pending != null;
    visible = regionOf(selected);
    session.addListener(_changed);
    _scroll.addListener(_scrolled);
    _jump();
    _focus();
  }

  void _jump() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final base = (regionOf(selected) - 1) * 11;
      final row = areaRows.indexWhere((r) => r.contains(selected - base));
      final target =
          (base ~/ 11 * 5 + row) * stride +
          stride * .65 -
          _scroll.position.viewportDimension / 2;
      _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
    });
  }

  void _scrolled() {
    final v =
        1 +
        ((_scroll.offset + _scroll.position.viewportDimension / 2) /
                (5 * stride))
            .floor()
            .clamp(0, book.region - 1);
    if (v != visible) {
      setState(() => visible = v);
      _focus();
    }
  }

  void _focus() {
    if (playing) return;
    final chosen = book.entries[selected]!;
    _areas.removeWhere(
      (e, _) =>
          book.entries[e.id] != e ||
          (e.region - visible).abs() > 1 && selected != e.id,
    );
    ZArt.focus(this, {
      zone.board,
      for (final e in book.entries.values)
        if ((e.region - visible).abs() <= 1 && e.pending == null)
          if (e.boss)
            BossKind.at(e.region).sheet
          else
            'mob_${Area.leadFor(e.seed).name}',
      for (final t in chosen.kinds)
        if (t.ownSheet || towerTier(p.level(t)) > 0) 'tower_${t.name}',
    });
  }

  void _changed() {
    if (!mounted || playing) return;
    setState(() {});
    if (awaitingMarks && book.entries[selected]!.marks != null) {
      awaitingMarks = false;
      _jump();
    }
    _focus();
  }

  @override
  void dispose() {
    session.dispose();
    _scroll.dispose();
    ZArt.release(this);
    super.dispose();
  }

  void _pick(int id) {
    if (!book.entries.containsKey(id)) return;
    setState(() => selected = id);
    awaitingMarks = book.entries[selected]!.pending != null;
    session.prioritize(id);
    _focus();
  }

  Future<bool> _closeOther() async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: GcColors.panel,
        title: Text(
          'Chốt ván ở khu ${book.current} với ${points(book.score)} điểm?',
          style: const TextStyle(color: GcColors.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Quay lại'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Chốt ván'),
          ),
        ],
      ),
    );
    if (!mounted || answer != true) return false;
    session.finish();
    return true;
  }

  Future<void> _enter(int id) async {
    if (playing) return;
    if (book.current != null && book.current != id && !await _closeOther()) {
      return;
    }
    if (!mounted) return;
    playing = true;
    final run = session.start(id);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AreaScreen(
          progress: p,
          initial: (run, book.entries[id]!.marks!),
          session: session,
          id: id,
        ),
      ),
    );
    if (!mounted) return;
    playing = false;
    _pick(book.newest);
    _jump();
  }

  // Qua mốc đã mở ô kế tiếp nhưng điểm chỉ vào bảng khi chốt ván.
  int? _liveScore(AreaEntry? e) =>
      e != null && e.passed && e.top.isEmpty && book.current == e.id
      ? book.score
      : null;

  void _ranking(AreaEntry e) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: GcColors.background,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: DefaultTextStyle(
          style: Theme.of(context).textTheme.bodyMedium!
              .copyWith(color: GcColors.text, fontSize: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AreaRank(e, playing: _liveScore(e)),
              const SizedBox(height: 8),
              MainButton('Về bản đồ', onTap: () => Navigator.pop(context)),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: GcColors.background,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: DefaultTextStyle(
            style: Theme.of(context).textTheme.bodyMedium!
                .copyWith(color: GcColors.text, fontWeight: FontWeight.w700),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Row(
                    children: [
                      SteelTap(
                        onTap: () => Navigator.pop(context),
                        tooltip: 'Về căn cứ',
                        padding: EdgeInsets.zero,
                        child: const Icon(
                          Icons.chevron_left,
                          color: GcColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _fit('Vùng $visible · ${zone.label}', 17),
                      ),
                      const SizedBox(width: 6),
                      _fit('Đã qua ${book.cleared} khu', 13, GcColors.energy),
                    ],
                  ),
                ),
                if (p.siege.best > 0)
                  _fit(
                    'Kỷ lục kiểu cũ: ${p.siege.best} đợt',
                    12,
                    GcColors.textMuted,
                  ),
                if (session.writeFailed)
                  MainButton('Lưu lỗi · Thử lại', onTap: session.save),
                Expanded(child: _map()),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .49,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(7),
                    child: _preview(book.entries[selected]!),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _map() => LayoutBuilder(
    builder: (_, constraints) {
      final width = constraints.maxWidth * .304;
      stride = width * .84;
      return Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder(
            valueListenable: ZArt.current,
            builder: (_, art, _) {
              final image = art?.picture(zone.board);
              return image == null
                  ? ColoredBox(color: zone.block)
                  : RawImage(image: image, fit: BoxFit.cover);
            },
          ),
          const ColoredBox(color: Color(0x60071423)),
          ListView.builder(
            controller: _scroll,
            reverse: true,
            itemExtent: stride,
            scrollCacheExtent: const ScrollCacheExtent.pixels(0),
            padding: EdgeInsets.symmetric(vertical: stride * .22),
            itemCount: book.region * 5,
            itemBuilder: (_, index) {
              final base = index ~/ 5 * 11;
              return OverflowBox(
                minHeight: stride * 4 / 3,
                maxHeight: stride * 4 / 3,
                child: Row(
                  key: ValueKey('area-row-$index'),
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final n in areaRows[index % 5])
                      SizedBox(
                        width: n == 11 ? width * 2.9 : width,
                        child: _tile(base + n, width),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      );
    },
  );

  Widget _tile(int id, double width) {
    final e = book.entries[id], boss = isBossArea(id), picked = id == selected;
    final live = _liveScore(e);
    final score = live ?? e?.best ?? 0;
    final medal = e?.medalFor(score) ?? 0;
    final label = live != null
        ? 'Đang chơi'
        : e?.passed == true
        ? 'Kỷ lục'
        : 'Qua khu';
    final border = picked
        ? GcColors.core
        : e == null
        ? const Color(0xff435164)
        : boss
        ? GcColors.enemy
        : e.passed
        ? medalColors[medal]
        : GcColors.textMuted;
    final color = e == null
        ? const Color(0xe9161e2a)
        : picked
        ? GcColors.selected.first.withValues(alpha: .95)
        : boss
        ? const Color(0xfa702d34)
        : e.passed
        ? const Color(0xf015453e)
        : const Color(0xf12b3546);
    final ready = e?.marks != null;
    final area = ready ? _area(e!) : null;
    final title = e == null
        ? '?'
        : !ready
        ? session.failed.contains(id)
              ? 'Thử lại'
              : 'Máy đang đánh thử'
        : points(e.passed ? score : e.marks!.pass);
    final kind = BossKind.at(regionOf(id));
    final child = boss
        ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (ready) BossPortrait(kind, size: width * .69),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _fit('Khu $id · ${ready ? kind.label : "Khu trùm"}', 16),
                    _fit(
                      ready ? '$label · $title' : title,
                      15,
                      GcColors.energy,
                    ),
                  ],
                ),
              ),
              if (e?.passed == true) AreaMedal(medal, size: 28),
              if (ready)
                SizedBox(
                  width: width * .38,
                  height: width * .46,
                  child: _Route(area!),
                ),
            ],
          )
        : Stack(
            alignment: Alignment.center,
            children: [
              if (ready)
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.all(width * .13),
                    child: _Route(area!),
                  ),
                ),
              if (e != null)
                Positioned(
                  top: width * .11,
                  left: width * .16,
                  child: _fit('$id', 13),
                ),
              if (ready)
                Positioned(
                  top: width * .21,
                  right: width * .08,
                  child: ArtIcon.robot(area!.lead, size: width * .34),
                ),
              if (e?.passed == true)
                Positioned(
                  top: width * .25,
                  left: width * .08,
                  child: AreaMedal(medal, size: width * .23),
                ),
              if (!ready)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: _fit(title, e == null ? 32 : 12, GcColors.textMuted),
                )
              else
                Positioned(
                  bottom: width * .12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xdd10151b),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Column(
                        children: [
                          if (!e!.passed || live != null)
                            _fit(label, 10, GcColors.textMuted),
                          _fit(
                            title,
                            14,
                            picked ? GcColors.energy : GcColors.text,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
    return Center(
      child: Semantics(
        label: 'Khu $id',
        button: true,
        selected: picked,
        enabled: e != null,
        child: GestureDetector(
          key: ValueKey('area-$id'),
          onTap: e == null ? null : () => _pick(id),
          child: ClipPath(
            clipper: _Shape(boss),
            child: ColoredBox(
              color: border,
              child: Padding(
                padding: EdgeInsets.all(picked ? 3 : 1.6),
                child: ClipPath(
                  clipper: _Shape(boss),
                  child: Container(
                    color: color,
                    width: double.infinity,
                    height: boss ? stride * .86 : stride * 4 / 3,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _preview(AreaEntry e) {
    final a = e.pending == null ? _area(e) : null, m = e.marks;
    final resume = book.current == selected;
    final live = _liveScore(e);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (a == null || m == null) ...[
          if (session.failed.contains(selected))
            MainButton('Thử lại', onTap: () => session.retry(selected))
          else
            const Padding(
              padding: EdgeInsets.all(15),
              child: Center(child: Text('Máy đang đánh thử')),
            ),
        ] else ...[
          SteelPlate(
            outline: GcColors.energy,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _fit('Khu $selected · ${a.map.label}', 17),
                          if (live != null || e.top.isNotEmpty)
                            _fit(
                              '${live == null ? "Kỷ lục" : "Đang chơi"} · ${points(live ?? e.best)}',
                              13,
                              GcColors.energy,
                            ),
                          _fit(
                            'Quái chính · ${a.lead.label} · ${a.weather.label}',
                            13,
                            GcColors.textMuted,
                          ),
                          if (e.boss)
                            _fit(
                              'Trùm · ${BossKind.at(e.region).label}',
                              13,
                              GcColors.enemy,
                            ),
                          if (a.mutations.isNotEmpty)
                            _fit(
                              a.mutations.map((m) => m.label).join(' · '),
                              13,
                              GcColors.mutation,
                            ),
                          Row(
                            children: [
                              for (final t in a.kinds)
                                Flexible(
                                  child: TowerIcon(
                                    t,
                                    coating: p.command.paint(t),
                                    size: 43,
                                    tier: towerTier(p.level(t)),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(width: 52, height: 82, child: _Route(a)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final (i, n) in [m.pass, m.silver, m.gold].indexed)
                      Expanded(
                        child: Row(
                          children: [
                            AreaMedal(i + 1, size: 23),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _fit(
                                    ['Qua khu', 'Bạc', 'Vàng'][i],
                                    11,
                                    GcColors.textMuted,
                                  ),
                                  _fit(points(n), 14),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: SteelTap(
                  onTap: () => _ranking(e),
                  child: Center(child: _fit('Xếp hạng', 14)),
                ),
              ),
              if (!e.passed && !resume)
                Expanded(
                  child: SteelTap(
                    onTap: () => session.change(selected),
                    child: Center(child: _fit('Đổi khu', 14)),
                  ),
                ),
              Expanded(
                child: MainButton(
                  resume ? 'Chơi tiếp' : 'Vào khu',
                  onTap: () => _enter(selected),
                ),
              ),
            ],
          ),
        ],
        if (book.current != null && !resume)
          MainButton(
            'Chơi tiếp · Khu ${book.current}',
            colors: const [GcColors.tealTop, GcColors.tealBottom],
            onTap: () => _enter(book.current!),
          ),
      ],
    );
  }
}

Widget _fit(String text, double size, [Color color = GcColors.text]) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: FontWeight.w800,
          shadows: lifted,
        ),
      ),
    );

class _Shape extends CustomClipper<Path> {
  const _Shape(this.boss);
  final bool boss;
  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    if (boss) {
      return Path()..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(h * .36)),
      );
    }
    return Path()
      ..moveTo(w / 2, 0)
      ..lineTo(w, h / 4)
      ..lineTo(w, h * .75)
      ..lineTo(w / 2, h)
      ..lineTo(0, h * .75)
      ..lineTo(0, h / 4)
      ..close();
  }

  @override
  bool shouldReclip(_Shape old) => boss != old.boss;
}

class _Route extends StatelessWidget {
  const _Route(this.area);
  final Area area;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Paths(area));
}

class _Paths extends CustomPainter {
  const _Paths(this.area);
  final Area area;
  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      GcColors.core,
      GcColors.energy,
      GcColors.slow,
      GcColors.cannon,
    ];
    Offset at(Cell c) => Offset(
      (c.column - .5) * size.width / columns,
      (c.row - .5) * size.height / 13,
    );
    for (final (i, path) in area.paths.indexed) {
      final paint = Paint()
        ..color = colors[i % 4]
        ..strokeWidth = math.max(2, size.width / (area.boss ? 24 : 18))
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final route = Path();
      for (final (j, c) in path.indexed) {
        final pos = at(c);
        if (j == 0 || c.row - path[j - 1].row > 1) {
          route.moveTo(pos.dx, pos.dy);
        } else {
          route.lineTo(pos.dx, pos.dy);
        }
      }
      canvas.drawPath(route, paint);
    }
  }

  @override
  bool shouldRepaint(_Paths old) => old.area != area;
}
