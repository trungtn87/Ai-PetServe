import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/area_bot.dart';
import '../core/config.dart';
import '../core/game.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'area_ranking.dart';
import 'area_screen.dart';
import 'art.dart';
import 'base.dart' show MapThumb;
import 'board_painter.dart';
import 'boss_look.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

class AreaMapScreen extends StatefulWidget {
  const AreaMapScreen({super.key, required this.campaign, this.clock});
  final Campaign campaign;
  final DateTime Function()? clock;
  @override
  State<AreaMapScreen> createState() => _AreaMapState();
}

class _AreaMapState extends State<AreaMapScreen> {
  Progress get p => widget.campaign.progress;
  AreaBook get book => p.areas;
  DateTime get now => (widget.clock ?? DateTime.now)();
  final random = Random();
  final pending = <int>{}, failed = <int>{};
  final cache = <int, AreaEntry>{};
  bool busy = false, playing = false, saveError = false;
  static const extent = 552.0;
  late final scroll = ScrollController(
    initialScrollOffset: (book.region - 1) * extent,
  );
  late int visible = book.region;
  Zone get zone => Zone.values[(visible - 1) % Zone.values.length];
  Set<int> unlocked = {};

  @override
  void initState() {
    super.initState();
    final old = p.settleLegacy(now);
    if (old != null) {
      unawaited(_save());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Đã chốt ván cũ · +${old.parts} linh kiện')),
          );
        }
      });
    }
    scroll.addListener(() {
      final r = (scroll.offset / extent).round().clamp(0, book.region - 1) + 1;
      if (r != visible && !playing) {
        setState(() => visible = r);
        _focus();
      }
    });
    _refresh();
  }

  @override
  void dispose() {
    ZArt.release(this);
    scroll.dispose();
    super.dispose();
  }

  void _focus([Area? area]) {
    ZArt.focus(this, {
      zone.board,
      if (unlocked.contains(visible * 11)) BossKind.at(visible).sheet,
      for (final id in unlocked)
        if (District.region(id) == visible)
          if (book.entries[id] case final e?) 'mob_${_preview(e).lead.name}',
      if (area != null)
        for (final t in area.kinds)
          if (t.ownSheet || towerTier(p.level(t)) > 0) 'tower_${t.name}',
    });
  }

  // Hình thu nhỏ dùng cùng hạt giống và túi đã chốt.
  Area _preview(AreaEntry e) => Area.fromSnapshot(
    e.marks.seed,
    p,
    region: District.region(e.id),
    boss: District.boss(e.id),
    weapons: e.weapons,
    strength: e.strength,
  );
  Future<bool> _save() async {
    try {
      await widget.campaign.save();
      if (mounted && saveError) setState(() => saveError = false);
      return true;
    } catch (_) {
      if (mounted) setState(() => saveError = true);
      return false;
    }
  }

  void _refresh() {
    unlocked = book.open;
    for (final id in unlocked) {
      if (book.entries.containsKey(id)) continue;
      final ready = cache.remove(id);
      if (ready != null) {
        book.replace(ready);
        unawaited(_save());
      } else if (!failed.contains(id)) {
        pending.add(id);
      }
    }
    _focus();
    unawaited(_calculate());
  }

  // Mỗi lần chỉ một isolate. Khu giáp bên chưa mở chỉ nằm trong bộ nhớ.
  Future<void> _calculate() async {
    if (busy) return;
    busy = true;
    while (mounted && pending.isNotEmpty) {
      final id = pending.first;
      pending.remove(id);
      if (cache.containsKey(id) || book.entries.containsKey(id)) continue;
      final snapshot = Progress.decode(
        p.encode(includeLevels: false),
        battleCopy: true,
      );
      try {
        final marks = await rateInBackground(
          random.nextInt(0x7fffffff),
          snapshot,
          region: District.region(id),
          boss: District.boss(id),
        );
        if (!mounted) return;
        final entry = AreaEntry.measured(id, marks, snapshot);
        if (book.open.contains(id)) {
          setState(() => book.replace(entry));
          if (!playing) _focus();
          await _save();
        } else {
          cache[id] = entry;
        }
      } catch (_) {
        if (mounted) setState(() => failed.add(id));
      }
    }
    busy = false;
  }

  Future<bool> _closeOther(int? id) async {
    final old = book.active;
    if (old == null || old == id) return true;
    final run = book.resume(p, effects: false);
    final score = run.score.total.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Chốt ván ở khu $old với $score điểm?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Chốt ván'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return false;
    p.finishArea(old, run..stop(), now);
    setState(_refresh);
    return _save();
  }

  Future<void> _enter(AreaEntry e) async {
    if (playing) return;
    playing = true;
    if (!await _closeOther(e.id) || !mounted) {
      playing = false;
      return;
    }
    final run = book.active == e.id
        ? book.resume(p)
        : AreaRun(e.build(p), effects: true);
    book.save(e.id, run);
    if (!await _save() || !mounted) {
      playing = false;
      return;
    }
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    pending.addAll(District.neighbors(e.id));
    if (District.boss(e.id)) pending.addAll([e.id + 1, e.id + 2]);
    unawaited(_calculate());
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AreaScreen(
          progress: p,
          campaign: widget.campaign,
          id: e.id,
          clock: widget.clock,
          initial: (run, e.marks),
        ),
      ),
    );
    if (!mounted) return;
    playing = false;
    final next =
        book.region > visible &&
        District.boss(e.id) &&
        District.region(e.id) == visible;
    setState(_refresh);
    if (next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) {
          scroll.jumpTo((book.region - 1) * extent);
        }
      });
    }
  }

  Future<void> _details(AreaEntry entry) async {
    final id = entry.id, area = _preview(entry), m = entry.marks;
    _focus(area);
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: GcColors.panel,
      builder: (ctx) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .90,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Khu $id · ${area.map.label}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                      tooltip: 'Đóng',
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 60,
                            height: 100,
                            child: FittedBox(child: MapThumb(area.map)),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (area.boss)
                                  Text(
                                    '${area.bossKind.label} · Mỗi 6 đợt',
                                    style: const TextStyle(
                                      color: GcColors.energy,
                                    ),
                                  ),
                                Text('Quái chính · ${area.lead.label}'),
                                Text(area.weather.label),
                                for (final mutation in area.mutations)
                                  Text(
                                    mutation.label,
                                    style: const TextStyle(
                                      color: GcColors.mutation,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (final t in area.kinds)
                            Tooltip(
                              message: t.label,
                              child: TowerIcon(
                                t,
                                tier: towerTier(p.level(t)),
                                size: 42,
                              ),
                            ),
                        ],
                      ),
                      Text(
                        area.kinds.map((t) => t.label).join(' · '),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      SteelPlate(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            for (final (label, value, color) in [
                              ('Qua', m.pass, GcColors.core),
                              ('Bạc', m.silver, GcColors.text),
                              ('Vàng', m.gold, GcColors.energy),
                            ])
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '$label\n$value',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: color,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      AreaRanking(entry),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (!entry.passed) ...[
                      SteelTap(
                        onTap: () => Navigator.pop(ctx, 'change'),
                        child: const Text('Đổi khu'),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: MainButton(
                        book.active == id ? 'Đánh tiếp' : 'Vào khu',
                        onTap: () => Navigator.pop(ctx, 'play'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    _focus();
    if (action == 'play') {
      await _enter(entry);
    }
    if (action == 'change' && !entry.passed) {
      if (book.active == id && !await _closeOther(null)) return;
      if (!mounted || entry.passed) return;
      setState(() {
        book.entries.remove(id);
        cache.remove(id);
        _refresh();
      });
      await _save();
    }
  }

  Widget _tile(int id) {
    final boss = District.boss(id), open = unlocked.contains(id);
    final entry = open ? book.entries[id] : null;
    final active = book.active == id;
    final color = active
        ? GcColors.energy
        : entry?.passed == true
        ? GcColors.pulse
        : open
        ? GcColors.core
        : GcColors.panelBorder;
    Widget line(String t, {Color? tint, double size = 13}) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        t,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: size,
          color: tint ?? GcColors.text,
        ),
      ),
    );
    Widget child;
    if (!open) {
      child = Center(child: line('?', size: 28, tint: GcColors.textMuted));
    } else if (entry == null) {
      child = Center(
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: line(failed.contains(id) ? 'Thử lại' : 'Máy đang đánh thử'),
        ),
      );
    } else {
      final a = _preview(entry), m = entry.marks;
      final score = entry.best.firstOrNull?.score;
      final medal = score == null
          ? ''
          : score >= m.gold
          ? 'Vàng'
          : score >= m.silver
          ? 'Bạc'
          : entry.passed
          ? 'Đồng'
          : '';
      final art = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 26,
            height: 36,
            child: FittedBox(child: MapThumb(a.map)),
          ),
          const SizedBox(width: 5),
          ArtIcon.robot(a.lead, size: 32),
        ],
      );
      final text = line(
        score == null ? 'Qua ${m.pass}' : '$medal $score',
        tint: score != null && score >= m.gold ? GcColors.energy : color,
      );
      final title = line(active ? 'Đang dở' : 'Khu $id', size: 12);
      child = boss
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                BossPortrait(a.bossKind, size: 54),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [title, line(a.bossKind.label, size: 16), text],
                  ),
                ),
                art,
              ],
            )
          : Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [title, art, text],
                  ),
                ),
              ),
            );
    }
    final shape = _CellShape(boss);
    return ClipPath(
      clipper: shape,
      child: Material(
        color: color,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: ClipPath(
            clipper: shape,
            child: Material(
              color: !open
                  ? const Color(0xff202c3a)
                  : entry?.passed == true
                  ? const Color(0xff233f38)
                  : const Color(0xff1c3643),
              child: InkWell(
                key: Key('area-$id'),
                onTap: entry != null
                    ? () => _details(entry)
                    : failed.contains(id)
                    ? () => setState(() {
                        failed.remove(id);
                        _refresh();
                      })
                    : null,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _region(int region) {
    final base = (region - 1) * 11;
    return LayoutBuilder(
      builder: (_, bounds) {
        final w = bounds.maxWidth / 3;
        return Stack(
          children: [
            Positioned(
              top: 6,
              left: 20,
              right: 20,
              height: 82,
              child: _tile(base + 11),
            ),
            for (var y = 0; y < 4; y++)
              for (final (x, n) in District.rows[y].indexed)
                Positioned(
                  bottom: 45 + y * 89,
                  left: (x + (y.isEven ? .5 : 0)) * w + 2,
                  width: w - 4,
                  height: 115,
                  child: _tile(base + n),
                ),
            Positioned(
              bottom: 7,
              left: 0,
              right: 0,
              child: Center(
                child: Text(
                  'Vùng $region · ${Zone.values[(region - 1) % 5].label}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: GcColors.core,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: ThemeData(
      brightness: Brightness.dark,
      colorSchemeSeed: GcColors.core,
      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
    ),
    child: Scaffold(
      backgroundColor: GcColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 490),
            child: Column(
              children: [
                Row(
                  children: [
                    BackButton(onPressed: () => Navigator.pop(context)),
                    const Expanded(
                      child: Text(
                        'Sinh tồn',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 21,
                        ),
                      ),
                    ),
                    Text(
                      'Đã qua ${book.cleared} khu  ',
                      style: const TextStyle(color: GcColors.core),
                    ),
                  ],
                ),
                if (saveError)
                  TextButton(
                    onPressed: _save,
                    child: const Text('Chưa lưu được · Thử lại'),
                  ),
                if (book.active case final id?)
                  MainButton(
                    'Đánh tiếp khu $id',
                    onTap: () => _enter(book.entries[id]!),
                  ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ValueListenableBuilder(
                        valueListenable: ZArt.current,
                        builder: (_, art, _) {
                          final image = art?.picture(zone.board);
                          return image == null
                              ? const SizedBox()
                              : Opacity(
                                  opacity: .29,
                                  child: RawImage(
                                    image: image,
                                    fit: BoxFit.cover,
                                  ),
                                );
                        },
                      ),
                      ListView.builder(
                        reverse: true,
                        controller: scroll,
                        itemExtent: extent,
                        itemCount: book.region,
                        itemBuilder: (_, i) => _region(i + 1),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(
                    children: [
                      FittedBox(
                        child: Text(
                          dailyAllowance(p.siege.left(now)),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Text(
                        'Kỷ lục kiểu cũ: ${p.siege.best} đợt',
                        style: const TextStyle(
                          fontSize: 12,
                          color: GcColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _CellShape extends CustomClipper<Path> {
  const _CellShape(this.boss);
  final bool boss;
  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    if (boss) {
      return Path()..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20)),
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
  bool shouldReclip(_CellShape oldClipper) => oldClipper.boss != boss;
}
