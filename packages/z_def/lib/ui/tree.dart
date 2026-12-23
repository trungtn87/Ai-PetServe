import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/catalog.dart';
import '../core/evolution.dart';
import '../core/config.dart';
import '../core/progress.dart';
import 'palette.dart';
import 'board_painter.dart' show TowerIcon;

part 'tree_layout.dart';

class EvolutionTree extends StatefulWidget {
  const EvolutionTree({
    super.key,
    required this.progress,
    required this.items,
    required this.onChanged,
    this.start,
  });
  final Progress progress;
  final List<Upgrade> items;
  final VoidCallback onChanged;
  final String? start;

  @override
  State<EvolutionTree> createState() => _TreeState();
}

class _TreeState extends State<EvolutionTree>
    with SingleTickerProviderStateMixin {
  final transform = TransformationController();
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  Progress get p => widget.progress;
  late final graph = _Layout(widget.items);
  _Node? selected;
  late _Node focus;
  Size viewport = Size.zero;

  @override
  void initState() {
    super.initState();
    final available = graph.nodes.where((n) => n.ready(p));
    final first = available.isEmpty
        ? graph.nodes.first
        : available.reduce((a, b) => a.point.dy <= b.point.dy ? a : b);
    focus =
        graph.nodes
            .where((n) => n.item?.id == widget.start && widget.start != null)
            .firstOrNull ??
        first;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate();
  }

  void _animate() {
    if (p.reduced || MediaQuery.disableAnimationsOf(context)) {
      pulse.stop();
      pulse.value = .5;
    } else if (!pulse.isAnimating) {
      pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    transform.dispose();
    pulse.dispose();
    super.dispose();
  }

  void center(_Node node, {bool reset = false}) {
    focus = node;
    final zoom = reset ? 1.0 : transform.value.getMaxScaleOnAxis();
    final x = viewport.width >= _span * zoom
        ? (node.branch + .5) * _span
        : node.point.dx;
    final y = math.min(node.point.dy * zoom + 6, viewport.height - 105);
    transform.value = Matrix4.identity()
      ..translateByDouble(
        viewport.width / 2 - x * zoom,
        y - node.point.dy * zoom,
        0,
        1,
      )
      ..scaleByDouble(zoom, zoom, 1, 1);
  }

  void change() {
    setState(() {});
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(
              child: PopupMenuButton<int>(
                tooltip: 'Đến nhánh',
                initialValue: focus.branch,
                onSelected: (i) => setState(() {
                  selected = null;
                  center(
                    graph.nodes.firstWhere((n) => n.branch == i),
                    reset: true,
                  );
                }),
                itemBuilder: (_) => [
                  for (final (i, title) in graph.titles.indexed)
                    PopupMenuItem(value: i, child: Text(title)),
                ],
                child: Container(
                  height: 48,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.park_outlined,
                        size: 19,
                        color: GcColors.pulse,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          graph.titles[focus.branch],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const Icon(Icons.expand_more),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Giảm hiệu ứng',
              child: Row(
                children: [
                  const Text(
                    'Giảm hiệu ứng',
                    style: TextStyle(fontSize: 11, color: GcColors.textMuted),
                  ),
                  Switch(
                    value: p.reduced,
                    onChanged: (value) {
                      p.reduced = value;
                      _animate();
                      change();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) {
            if (viewport != box.biggest) {
              viewport = box.biggest;
              center(focus);
            }
            return InteractiveViewer(
              transformationController: transform,
              constrained: false,
              minScale: .45,
              maxScale: 2.5,
              boundaryMargin: const EdgeInsets.all(1200),
              onInteractionEnd: (_) {
                final middle = transform.toScene(viewport.center(Offset.zero));
                final closest = graph.nodes.reduce(
                  (a, b) =>
                      (a.point - middle).distanceSquared <
                          (b.point - middle).distanceSquared
                      ? a
                      : b,
                );
                if (closest.branch != focus.branch) {
                  setState(() => focus = closest);
                }
              },
              child: CustomPaint(
                painter: _Circuit(graph, p, selected, pulse),
                child: SizedBox(
                  width: graph.width,
                  height: 700,
                  child: Stack(
                    children: [
                      for (final (i, title) in graph.titles.indexed)
                        Positioned(
                          left: i * _span,
                          top: 10,
                          width: _span,
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: graph.nodes
                                  .firstWhere((n) => n.branch == i)
                                  .color,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .4,
                              fontSize: 17,
                            ),
                          ),
                        ),
                      for (final node in graph.nodes) _button(node),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      if (selected case final n?)
        _card(n)
      else
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Kéo để di chuyển · Chụm để thu nhỏ · Chạm nút để nâng',
            textAlign: TextAlign.center,
            style: TextStyle(color: GcColors.textMuted, fontSize: 12),
          ),
        ),
    ],
  );

  Widget _button(_Node n) {
    final locked = n.needs(p).isNotEmpty;
    final color = locked ? GcColors.textMuted : n.color;
    final width = n.branch < 7 ? 110.0 : 160.0;
    return Positioned(
      left: n.point.dx - width / 2,
      top: n.point.dy - 32,
      width: width,
      child: Semantics(
        button: true,
        selected: selected == n,
        label: n.ready(p) ? 'Có thể nâng' : '',
        child: GestureDetector(
          key: ValueKey('tree-${n.key}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() {
            selected = n;
            center(n);
          }),
          child: Column(
            children: [
              SizedBox(
                height: 64,
                child: n.item?.category == Category.tower
                    ? TowerIcon(n.tower!, size: 39)
                    : Icon(
                        n.icon,
                        color: n.filled(p) ? GcColors.background : color,
                        size: 26,
                      ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                color: GcColors.background,
                child: Column(
                  children: [
                    Text(
                      n.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: locked ? color : GcColors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (n.item?.category == Category.tower)
                      Text(
                        n.tower!.element.label,
                        style: TextStyle(color: color, fontSize: 12),
                      ),
                    Text(
                      n.status(p),
                      style: TextStyle(color: color, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(_Node n) {
    final price = n.cost(p);
    final needs = n.needs(p);
    final current = n.apex == null ? null : p.apex[n.tower];
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .37,
      ),
      decoration: BoxDecoration(
        color: GcColors.panel,
        border: Border(top: BorderSide(color: n.color)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    n.title,
                    style: TextStyle(
                      color: n.color,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => setState(() => selected = null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (n.tower case final t?)
              Text(
                'Nguyên tố · ${t.element.label}',
                style: TextStyle(color: n.color),
              ),
            Text(n.effect(p)),
            if (needs.isNotEmpty)
              Text(
                'Cần ${needs.join(" · ")}',
                style: const TextStyle(color: GcColors.energy),
              ),
            if (price != null && p.parts < price)
              Text(
                'Thiếu ${price - p.parts} hạt giống',
                style: const TextStyle(color: GcColors.energy),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: n.ready(p)
                  ? () {
                      if (n.buy(p)) change();
                    }
                  : null,
              child: Text(
                price == null
                    ? (current == null ? 'Tối đa' : 'Đã chọn')
                    : '${current == null ? "Nâng" : "Đổi hướng"} · $price',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
