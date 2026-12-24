import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../core/backup.dart';
import '../core/chapters.dart';
import '../core/config.dart';
import '../core/game.dart' show Combo;
import '../core/catalog.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'palette.dart';
import 'art.dart';
import 'board_painter.dart' show TowerIcon;
import 'tree.dart';
import 'zones.dart';
import 'evolution_view.dart';
import '../core/evolution.dart';
import 'play_screen.dart';

enum Facility {
  tree(
    'Cây tiến hóa',
    'Tháp · Đòn chính · Module · Nghiên cứu quái',
    Icons.account_tree_outlined,
    GcColors.pulse,
  ),
  command('Đài chỉ huy', 'Kỹ năng chủ động', Icons.cell_tower, GcColors.cannon),
  power(
    'Trạm năng lượng',
    'Năng lượng và hồi chiêu',
    Icons.bolt,
    GcColors.energy,
  ),
  mechanics(
    'Xưởng máy',
    'Tường thép và bệ tháp',
    Icons.factory_outlined,
    GcColors.core,
  ),
  data(
    'Sổ quan sát',
    'Nhật ký tiến hóa của quái',
    Icons.menu_book_outlined,
    GcColors.mutation,
  );

  const Facility(this.label, this.subtitle, this.icon, this.color);
  final String label, subtitle;
  final IconData icon;
  final Color color;
}

class ZDefHome extends StatefulWidget {
  const ZDefHome({
    super.key,
    required this.storage,
    this.levels,
    this.backup,
    this.chapters,
  });
  final ZDefStorage storage;
  final ZDefBackup? backup;
  final List<Chapter>? chapters;
  final List<Scenario>? levels;

  @override
  State<ZDefHome> createState() => _HomeState();
}

class _HomeState extends State<ZDefHome> {
  late List<Chapter> chapters;
  Future<(Campaign, List<Scenario>)> _open() async {
    final campaign = await Campaign.open(widget.storage);
    final levels =
        widget.levels ??
        await Future.wait([
          for (var i = 1; i <= 5; i++)
            rootBundle
                .loadString('packages/z_def/assets/levels/bai_$i.json')
                .then(Scenario.parse),
        ]);
    chapters =
        widget.chapters ??
        Chapter.parse(
          await rootBundle.loadString('packages/z_def/assets/chapters.json'),
        );
    if (campaign.progress.prepare(chapters, levels.last)) {
      await campaign.save(upload: false);
    }
    campaign.backup = widget.backup;
    return (campaign, levels);
  }

  late var _campaign = _open();

  @override
  void initState() {
    super.initState();
    unawaited(ZArt.open());
  }

  @override
  void dispose() {
    ZArt.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _campaign,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return Base(
          campaign: snapshot.requireData.$1,
          levels: snapshot.requireData.$2,
          items: catalog,
          chapters: chapters,
        );
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Z def')),
        body: Center(
          child: snapshot.hasError
              ? TextButton(
                  onPressed: () => setState(() => _campaign = _open()),
                  child: const Text('Không mở được Z def · Thử lại'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}

class Base extends StatefulWidget {
  const Base({
    super.key,
    required this.campaign,
    required this.levels,
    required this.items,
    required this.chapters,
  });
  final Campaign campaign;
  final List<Scenario> levels;
  final List<Upgrade> items;
  final List<Chapter> chapters;
  @override
  State<Base> createState() => _BaseState();
}

class _BaseState extends State<Base> {
  Progress get p => widget.campaign.progress;
  Facility? facility;
  int? level;
  bool selecting = false, saveError = false;
  bool resetting = false;
  Fusion? fusion;
  int get slotsUsed => towers.length + (fusion == null ? 0 : 1);
  final towers = <TowerType>{};
  final skills = <Skill>{};
  final modules = <TowerType, String>{};
  void settings() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          void update(VoidCallback apply) {
            refresh(apply);
            unawaited(save());
          }

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('Giảm rung và nhấp nháy'),
                  value: p.reduced,
                  onChanged: (v) => update(() => p.reduced = v),
                ),
                SwitchListTile(
                  title: const Text('Hiện số sát thương'),
                  value: p.showDamage && !p.reduced,
                  onChanged: p.reduced
                      ? null
                      : (v) => update(() => p.showDamage = v),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  bool get atBase => facility == null && !selecting;

  ZDefBackup? get backup => widget.campaign.backup;
  Scenario scenario(int n) => n <= 5 ? widget.levels[n - 1] : p.battle(n)!;
  Scenario? next(int n) {
    if (n < widget.levels.length) return scenario(n + 1);
    if (n < 5) return null;
    return p.generated[n + 1] ??
        widget.chapters[(chapterOf(n + 1) - 2) % 10].generate(
          n + 1,
          widget.levels.last,
        );
  }

  @override
  void initState() {
    super.initState();
    if (backup != null) {
      unawaited(backup!.resume());
      if (widget.campaign.empty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) restore(automatic: true);
        });
      }
    }
  }

  @override
  void dispose() {
    unawaited(widget.campaign.leave());
    super.dispose();
  }

  bool checking = false;
  Future<void> restore({bool automatic = false}) async {
    if (checking) return;
    setState(() => checking = true);
    bool confirmed = false;
    try {
      final copy = await backup!.preview();
      if (!mounted || !atBase || (automatic && !widget.campaign.empty)) return;
      if (copy == null) {
        if (!automatic) notice('Chưa có tiến trình trên Drive.');
        return;
      }
      final remote = copy.progress;
      final yes = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: const Text('Lấy tiến trình từ Drive?'),
          content: Text(
            'Chương ${remote.chapter} · Bài ${remote.stage}\n${remote.parts} linh kiện\nNgày lưu ${copy.savedAt.toLocal().toString().substring(0, 16)}\n\nZ def sẽ giữ bản trên thiết bị trong before-restore.json trên Drive trước khi thay thế.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Lấy lại'),
            ),
          ],
        ),
      );
      if (!mounted || yes != true) return;
      confirmed = true;
      setState(() => resetting = true);
      await widget.campaign.restore(copy);
      if (p.prepare(widget.chapters, widget.levels.last)) {
        await widget.campaign.save(upload: false);
      }
      saveError = false;
      if (mounted) notice('Đã lấy tiến trình từ Drive.');
    } catch (e) {
      if (mounted && (!automatic || confirmed)) {
        notice(
          e is DriveChanged
              ? DriveChanged.message
              : 'Chưa lấy được tiến trình từ Drive. Hãy thử lại.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          checking = false;
          if (confirmed) resetting = false;
        });
      }
    }
  }

  void notice(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  void changeChapter(int chapter) {
    setState(() {
      p.chapter = chapter;
      p.prepare(widget.chapters, widget.levels.last);
    });
    unawaited(save(upload: false));
  }

  void back() {
    if (atBase) {
      Navigator.maybePop(context);
      return;
    }
    setState(() {
      if (level != null) {
        level = null;
        return;
      }
      selecting = false;
      facility = null;
    });
  }

  void select(int n) {
    setState(() {
      level = n;
      towers.clear();
      fusion = null;
      modules.clear();
      skills.clear();
      final suggested = suggestion(scenario(n));
      for (final i in widget.items.where((u) => u.unlocked(p))) {
        if (i.category == Category.tower && towers.length < p.towerLimit) {
          final type = TowerType.values.byName(i.id);
          if (suggested != null && !suggested.contains(type)) continue;
          towers.add(type);
          final available = Module.values.where(
            (m) => m.owner == type && p.modules.containsKey(m.name),
          );
          if (available.length == 1) modules[type] = available.single.name;
        }
        if (i.category == Category.active && skills.length < 2) {
          skills.add(Skill.values.byName(i.id));
        }
      }
    });
  }

  Set<TowerType>? suggestion(Scenario s) => s.limit?.suggest(
    p.opened,
    p.towerLimit,
    air: s.enemies.any((r) => r.flies),
  );

  Future<void> play() async {
    final n = level!;
    final loadout = Loadout(
      fusion: fusion,
      towers: towers,
      skills: skills,
      modules: modules,
    );
    if (!p.available(n) ||
        !loadout.allowed(p, widget.items, scenario(n).limit)) {
      return;
    }
    final workshop = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => PlayScreen(
          campaign: widget.campaign,
          scenario: scenario(n),
          level: n,
          next: next(n),
          prepareChapter: () => p.prepare(widget.chapters, widget.levels.last),
          loadout: loadout,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        level = null;
        selecting = false;
        if (workshop == true) facility = Facility.tree;
      });
    }
  }

  Future<void> save({bool upload = true}) async {
    try {
      await widget.campaign.save(upload: upload);
      if (mounted) setState(() => saveError = false);
    } catch (_) {
      if (mounted) setState(() => saveError = true);
    }
  }

  Future<void> confirmReset(BuildContext buttonContext) async {
    final resetNote = backup == null
        ? 'Bạn không thể hoàn tác.'
        : 'Chỉ xóa trên thiết bị. Bản đã lưu trên Drive vẫn còn trong lịch sử theo ngày.';
    final confirmed = await showDialog<bool>(
      context: buttonContext,
      builder: (dialog) => AlertDialog(
        backgroundColor: GcColors.panel,
        scrollable: true,
        title: const Text('Chơi lại Chương 1?'),
        content: Text(
          'Z def sẽ xóa toàn bộ linh kiện, cấp tháp và đòn chính, module, kỹ năng, '
          'nâng cấp bị động, ngọc, thông thạo, công thức ghép, sao, các bài đã thắng, thống kê, kháng tháp và nhật ký tiến hóa của quái.\n\n'
          "$resetNote Dữ liệu khác của PetServe Z vẫn được giữ nguyên.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: GcColors.enemy,
              foregroundColor: GcColors.background,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Xóa và chơi lại'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => resetting = true);
    try {
      await widget.campaign.reset();
      if (!mounted) return;
      setState(() {
        facility = null;
        saveError = false;
        resetting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => resetting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không xóa được tiến trình Z def. Hãy thử lại.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (resetting) {
      return const PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: GcColors.background,
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    final title =
        (facility != null && facility != Facility.data
            ? Facility.tree.label
            : facility?.label) ??
        (level != null
            ? 'Mang theo'
            : selecting
            ? 'Chương ${p.chapter}'
            : 'Z def');
    return PopScope(
      canPop: atBase,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: Theme(
        data: ThemeData(
          brightness: Brightness.dark,
          useMaterial3: true,
          colorSchemeSeed: GcColors.core,
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
        ),
        child: Scaffold(
          backgroundColor: GcColors.background,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 16, 8),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Quay lại',
                            onPressed: back,
                            icon: const Icon(Icons.arrow_back),
                          ),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (atBase)
                            IconButton(
                              tooltip: 'Hiệu ứng trận đấu',
                              icon: const Icon(
                                Icons.settings_outlined,
                                size: 20,
                              ),
                              onPressed: settings,
                            ),
                          const Icon(
                            Icons.memory,
                            color: GcColors.energy,
                            size: 19,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${p.parts}',
                            semanticsLabel: '${p.parts} linh kiện',
                            style: gcNumbers.copyWith(
                              fontWeight: FontWeight.bold,
                              color: GcColors.energy,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (saveError)
                      TextButton(
                        onPressed: save,
                        child: const Text('Không lưu được · Thử lại'),
                      )
                    else if (widget.campaign.corrupt)
                      const Text('Bản lưu hỏng. Đang dùng tiến trình mới.'),
                    Expanded(
                      child: facility != null && facility != Facility.data
                          ? EvolutionTree(
                              progress: p,
                              items: widget.items,
                              start: switch (facility) {
                                Facility.command => Skill.strike.name,
                                Facility.power => Passive.generator.name,
                                Facility.mechanics => Passive.wall.name,
                                _ => null,
                              },
                              onChanged: () {
                                setState(() {});
                                unawaited(save());
                              },
                            )
                          : SingleChildScrollView(
                              key: ValueKey((title, level)),
                              padding: const EdgeInsets.all(16),
                              child: facility != null
                                  ? _archive()
                                  : level != null
                                  ? _loadout(level!)
                                  : selecting
                                  ? _levels()
                                  : _circuit(),
                            ),
                    ),
                    if (level != null && scenario(level!).challenge != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _challenge(
                          scenario(level!).challenge!,
                          warn: true,
                        ),
                      ),
                    if (atBase || level != null)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: GcColors.core,
                              foregroundColor: GcColors.background,
                            ),
                            icon: Icon(
                              atBase
                                  ? Icons.map_outlined
                                  : Icons.play_arrow_rounded,
                            ),
                            label: Text(
                              atBase ? 'Chọn bài' : 'Vào trận',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: atBase
                                ? () => setState(() => selecting = true)
                                : slotsUsed == 0
                                ? null
                                : play,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _circuit() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'CĂN CỨ',
        style: TextStyle(
          color: GcColors.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Text(
            'Chương ${p.chapter}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
          ),
          const Spacer(),
          const Icon(Icons.star_rounded, color: GcColors.energy),
          Text(
            ' ${List.generate(5, (i) => p.stars[p.first + i] ?? 0).fold(0, (a, b) => a + b)} / 15',
            style: gcNumbers,
          ),
        ],
      ),
      const SizedBox(height: 18),
      CustomPaint(
        painter: _Traces(
          widget.items.fold<int>(
            0,
            (sum, u) =>
                sum +
                u.rank(p) -
                (u.category == Category.passive ||
                        u.category == Category.tech ||
                        u.category == Category.module
                    ? 0
                    : 1),
          ),
        ),
        child: Column(
          children: [
            SizedBox(width: double.infinity, child: _tile(Facility.tree)),
            for (var i = 1; i < Facility.values.length; i += 2) ...[
              const SizedBox(height: 32),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _tile(Facility.values[i])),
                    const SizedBox(width: 26),
                    Expanded(child: _tile(Facility.values[i + 1])),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 20),
      const Text(
        'Dùng linh kiện để nâng tháp và giữ tường thép.',
        textAlign: TextAlign.center,
        style: TextStyle(color: GcColors.textMuted),
      ),
      if (backup case final drive?) ...[
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: drive,
          builder: (_, _) => Text(
            drive.status,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: GcColors.textMuted),
          ),
        ),
        TextButton.icon(
          onPressed: checking ? null : restore,
          icon: const Icon(Icons.cloud_download_outlined),
          label: Text(
            checking ? 'Đang kiểm tra Drive…' : 'Lấy tiến trình từ Drive',
          ),
        ),
      ],
    ],
  );

  Widget _tile(Facility f) => Material(
    color: GcColors.panel,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: f.color.withValues(alpha: .5)),
    ),
    child: InkWell(
      onTap: () => setState(() => facility = f),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 7),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: f.color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(f.icon, color: f.color, size: 30),
            ),
            const SizedBox(height: 12),
            Text(
              f.label,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: GcColors.text,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              f.subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: GcColors.textMuted),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _archive() {
    final history = p.evolution.history;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Nghiên cứu quái', Mutation.values.where(p.decoded).length, 6),
        for (final m in Mutation.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${m.label} · ${p.decoded(m) ? "Đã nghiên cứu" : "Đã hạ ${p.samples[m] ?? 0}/${p.needed(m)}"}',
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: ((p.samples[m] ?? 0) / p.needed(m)).clamp(0, 1),
                  color: GcColors.mutation,
                ),
              ],
            ),
          ),
        const Text(
          'Ray trượt cần 60 mẫu Kẻ chạy điên hoặc Đánh sườn. Công nghệ khác cần 100 mẫu cùng đột biến.',
        ),
        _heading('Nhật ký tiến hóa của quái', history.length, 4),
        if (history.isEmpty)
          const Text(
            'Chưa phát hiện đột biến. Thắng bài mới để xem quái thích nghi với cách bạn đánh.',
          ),
        for (final d in history.reversed)
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${d.level > 5 ? 'Chương ${chapterOf(d.level)} · ' : ''}Sau bài ${stageOf(d.level)}  ·  ${d.date.day}/${d.date.month}/${d.date.year}',
                  style: const TextStyle(color: GcColors.textMuted),
                ),
                MutationInfo(d.mutation, reason: d.displayReason),
              ],
            ),
          ),
        const SizedBox(height: 20),
        Builder(
          builder: (context) => OutlinedButton.icon(
            onPressed: () => confirmReset(context),
            icon: const Icon(Icons.restart_alt),
            label: const Text('Chơi lại Chương 1 từ đầu'),
          ),
        ),
      ],
    );
  }

  Widget _card(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: GcColors.panel,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: GcColors.panelBorder),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );

  // Bài đã lưu giữ lịch và luật cũ. Luôn đọc lời dẫn từ bộ chương hiện tại.
  Chapter get _chapter =>
      widget.chapters[(p.chapter - 2) % widget.chapters.length];

  Widget _weather(Weather w) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Icon(w.icon, size: 18, color: GcColors.core),
      const SizedBox(width: 6),
      Text(
        w.label,
        style: const TextStyle(
          color: GcColors.core,
          fontWeight: FontWeight.bold,
        ),
      ),
      if (w != Weather.clear)
        const Text(' · +10% linh kiện', style: TextStyle(fontSize: 12)),
    ],
  );

  Widget _map(BattleMap m) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Icon(mapIcon(m), size: 18, color: GcColors.energy),
      const SizedBox(width: 6),
      Text(
        m.label,
        style: const TextStyle(
          color: GcColors.energy,
          fontWeight: FontWeight.bold,
        ),
      ),
      const Text(' · +10% linh kiện', style: TextStyle(fontSize: 12)),
      if (m is MapLayout && !p.seenMaps.contains(m))
        const Text(
          ' · Bản đồ mới',
          style: TextStyle(fontSize: 12, color: GcColors.pulse),
        ),
    ],
  );

  /// [chapter] là thẻ chung của chương, không kèm bản đồ riêng của một bài.
  Widget _brief(Scenario s, {bool chapter = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Chương ${p.chapter} · ${_chapter.name}',
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: GcColors.core,
        ),
      ),
      const SizedBox(height: 6),
      if (p.chapter >= 12) ...[
        _weather(s.weather),
        Text(s.weather.effect),
        const SizedBox(height: 6),
      ],
      if (chapter && s.lanes != null) ...[
        const Text(
          'Mỗi bài 1–4 một bản đồ nhiều đường riêng · +10% linh kiện',
          style: TextStyle(color: GcColors.energy),
        ),
        const SizedBox(height: 6),
      ] else if (s.map != MapLayout.straight) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MapThumb(s.map, slots: s.lanes?.slots.take(s.fourSlots ? 4 : 6)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [_map(s.map), Text(s.map.intro)],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
      ],
      Text(_chapter.story),
      const SizedBox(height: 8),
      for (final rule in s.rules)
        Text(
          'Luật · ${rule.label}',
          style: const TextStyle(color: GcColors.energy),
        ),
      for (final v in s.variants)
        Text(
          'Biến thể · ${s.variantLabel(v)}',
          style: const TextStyle(color: GcColors.enemy),
        ),
    ],
  );

  Widget _challenge(Challenge c, {bool warn = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Thử thách · ${c.label}',
        style: const TextStyle(
          color: GcColors.energy,
          fontWeight: FontWeight.w600,
        ),
      ),
      if (warn && !c.accepts(towers, fusion))
        const Text(
          'Bộ này chỉ có thể đạt tối đa 2 sao.',
          style: TextStyle(color: GcColors.enemy),
        ),
    ],
  );

  Widget _levels() => Column(
    children: [
      if (p.unlockedChapter > 1)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Chương trước',
              onPressed: p.chapter == 1
                  ? null
                  : () => changeChapter(p.chapter - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('Chương ${p.chapter} / ${p.unlockedChapter}'),
            IconButton(
              tooltip: 'Chương sau',
              onPressed: p.chapter == p.unlockedChapter
                  ? null
                  : () => changeChapter(p.chapter + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      if (p.chapter > 1) _card(_brief(scenario(p.first), chapter: true)),
      for (var n = p.first; n < p.first + widget.levels.length; n++)
        _card(
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Bài ${stageOf(n)} · ${n <= 5 ? scenario(n).name : _chapter.name}',
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.available(n)
                      ? '${scenario(n).waves.length} đợt${scenario(n).boss ? " · Nữ chúa" : ""}${p.evolution.at(n).isEmpty ? "" : " · ${p.evolution.at(n).map((m) => m.label).join(" · ")}"}'
                      : 'Thắng bài ${stageOf(n) - 1} để mở',
                ),
                if (chapterOf(n) >= 12) _weather(scenario(n).weather),
                if (scenario(n).map != MapLayout.straight)
                  _map(scenario(n).map),
                if (scenario(n).challenge case final c?) _challenge(c),
                if (scenario(n).limit case final rule?)
                  if (!scenario(n).has(Variant.ban))
                    Text(
                      rule.label,
                      style: const TextStyle(color: GcColors.energy),
                    ),
                if (scenario(n).variants.isNotEmpty)
                  Text(
                    scenario(n).variants
                        .map(scenario(n).variantLabel)
                        .join(' · '),
                    style: const TextStyle(color: GcColors.enemy),
                  ),
              ],
            ),
            trailing: p.available(n)
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var k = 0; k < 3; k++)
                        Icon(
                          Icons.star_rounded,
                          color: k < (p.stars[n] ?? 0)
                              ? GcColors.energy
                              : GcColors.panelBorder,
                        ),
                      const Icon(Icons.chevron_right),
                    ],
                  )
                : const Icon(Icons.lock_outline),
            onTap: p.available(n) ? () => select(n) : null,
          ),
        ),
      const Text(
        'Cách lấy sao\nThắng được 1 sao. Chương 1–3 cần giữ 50% máu tường để đạt 2 sao, 90% để đạt 3 sao. '
        'Từ Chương 4, giữ ít nhất 60% để đạt 2 sao và hoàn thành thử thách để đạt 3 sao. '
        'Chơi lại vẫn giữ kỷ lục và nhận thêm 30 linh kiện mỗi sao mới.',
        style: TextStyle(color: GcColors.textMuted),
      ),
    ],
  );

  Widget _loadout(int n) {
    final scenario = this.scenario(n);
    final enemies = {
      ...scenario.enemies,
      if (scenario.gardenRules &&
          chapterOf(n) >= 14 &&
          QueenMove.at(n).contains(QueenMove.eggs))
        RobotType.nest,
    };
    if (enemies.contains(RobotType.nest)) enemies.add(RobotType.larva);
    final bossHp = 30 * scenario.robotHp;
    final open = widget.items.where(
      (u) => u.unlocked(p) || u.category == Category.module && u.rank(p) > 0,
    );
    final rule = scenario.limit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.relief[n] case final r?) _card(_rescue(n, r)),
        _card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (n > 5) ...[_brief(scenario), const Divider(height: 24)],
              Text(
                'Trinh sát · Bài ${stageOf(n)} · ${scenario.waves.length} đợt',
                style: const TextStyle(
                  color: GcColors.pulse,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 6),
              if (scenario.challenge case final c?) _challenge(c),
              if (rule != null && !scenario.has(Variant.ban))
                Text(
                  'Giới hạn · ${rule.label}',
                  style: const TextStyle(color: GcColors.energy),
                ),
              for (final t in towers)
                if (p.apex[t] case final a?) Text('${t.label} · ${a.label}'),
              if (scenario.boss) ...[
                const Text(
                  'Đợt cuối · Nữ chúa đột biến',
                  style: TextStyle(
                    color: GcColors.enemy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Cột 4 · $bossHp máu · Gọi ${scenario.production?.label ?? "Chó đột biến, Mắt bay rồi Kẻ chạy điên"}.',
                ),
                const Text(
                  'Dùng Tập trung phá hai túi trứng. Nữ chúa có màng nhầy khi còn 70% máu và lộ bụng dưới 35%.',
                ),
                const Divider(),
              ],
              for (final e in p.resistance.entries)
                Text(
                  'Quái đang kháng ${[...TowerType.values.where((t) => t.name == e.key).map((t) => t.label), ...p.recipes.where((t) => t.name == e.key).map((t) => t.label)].single} −${10 * e.value}%',
                  style: const TextStyle(
                    color: GcColors.enemy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (scenario.boss) ...[
                const Text('Nữ chúa · Không sợ hoặc chịu nguyên tố'),
                for (final move in QueenMove.at(n))
                  Text(
                    move.label,
                    style: const TextStyle(color: GcColors.energy),
                  ),
              ],
              for (final r in enemies) Text('${r.label} · ${r.counter}'),
              for (final r in enemies.where(
                (r) => r.specialist || r.gardenPest,
              ))
                Text(
                  '${r.label} · ${r.scout}',
                  style: const TextStyle(color: GcColors.energy),
                ),
              for (final combo in Combo.available(towers, modules))
                Text(
                  '${combo.label} · ${combo.detail}',
                  style: const TextStyle(color: GcColors.core),
                ),
              if (scenario.direction(0) != null)
                Text(
                  'Hướng mở đợt · ${[for (var i = 0; i < scenario.waves.length; i++) scenario.direction(i)].join(" · ")}',
                ),
              for (final e in MutationPlan(
                scenario,
                p.evolution.at(n),
              ).affected.entries)
                MutationInfo(e.key, robots: e.value),
              if (!p.stars.containsKey(n)) ...[
                const SizedBox(height: 8),
                Text(
                  'Thắng mở ${unlockLabel(n, p)}',
                  style: const TextStyle(color: GcColors.energy),
                ),
              ],
            ],
          ),
        ),
        if (rule != null) ...[
          Text(rule.label, style: const TextStyle(color: GcColors.energy)),
          Text(
            'Gợi ý · ${suggestion(scenario)!.map((t) => t.label).join(" · ")}',
          ),
        ],
        _heading('Tháp', slotsUsed, rule?.cap(p.towerLimit) ?? p.towerLimit),
        if (open.any((u) => u.category == Category.module && u.rank(p) > 0))
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Chọn tối đa 1 module cho mỗi tháp.',
              style: TextStyle(color: GcColors.textMuted),
            ),
          ),
        for (final u in open.where((u) => u.category == Category.tower))
          _tower(u, open),
        for (final f in p.recipes)
          CheckboxListTile(
            value: fusion == f,
            secondary: TowerIcon(f.base, fusion: f),
            title: Text(f.label),
            subtitle: Text('${f.pair} · ${f.cost} năng lượng'),
            onChanged: towers.length >= p.towerLimit || !f.allowed(rule, towers)
                ? null
                : (v) => setState(() => fusion = v == true ? f : null),
          ),
        _heading('Kỹ năng chủ động', skills.length, 2),
        Wrap(
          spacing: 10,
          children: [
            for (final u in open.where((u) => u.category == Category.active))
              _chip(Skill.values.byName(u.id), u.label, skills, 2),
          ],
        ),
      ],
    );
  }

  /// Lối thoát khi thua nhiều lượt: bỏ một luật khó hoặc đổi bản đồ.
  Widget _rescue(int n, Relief r) {
    final full = p.generated[n]!, now = scenario(n);
    void apply(bool done) {
      if (!done) return;
      select(n);
      unawaited(save());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Đã thua ${r.losses} lượt',
          style: const TextStyle(
            color: GcColors.pulse,
            fontWeight: FontWeight.bold,
            fontSize: 17,
          ),
        ),
        if (now.eased.isNotEmpty)
          Text(
            'Đã bỏ · ${[for (final c in now.eased) full.hardships[c]].join(' · ')}',
            style: const TextStyle(color: GcColors.energy),
          ),
        const SizedBox(height: 6),
        if (r.left > 0) ...[
          const Text(
            'Chọn một cách để đi tiếp. Bỏ luật thì bài tối đa 2 sao, thắng rồi chơi lại đủ luật vẫn lấy được 3 sao.',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (now.lanes != null)
                OutlinedButton.icon(
                  onPressed: () => apply(p.redraw(n)),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Đổi bản đồ'),
                ),
              for (final e in now.hardships.entries)
                OutlinedButton(
                  onPressed: () => apply(p.easeRule(n, e.key)),
                  child: Text('Bỏ · ${e.value}'),
                ),
            ],
          ),
        ] else
          Text(
            'Thua thêm ${r.next} lượt để được bỏ một luật khó hoặc đổi bản đồ.',
            style: const TextStyle(color: GcColors.textMuted),
          ),
      ],
    );
  }

  Widget _heading(String title, int count, int cap) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(
      '$title · $count/$cap',
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
    ),
  );
  Widget _chip<T>(T key, String label, Set<T> set, int cap) => FilterChip(
    label: Text(label),
    selected: set.contains(key),
    onSelected: set.length >= cap && !set.contains(key)
        ? null
        : (checked) => setState(() {
            if (checked) {
              set.add(key);
            } else {
              set.remove(key);
            }
          }),
  );

  Widget _tower(Upgrade u, Iterable<Upgrade> open) {
    final t = TowerType.values.byName(u.id);
    final selected = towers.contains(t);
    final rule = scenario(level!).limit;
    final blocked =
        !(fusion?.allowed(rule, {...towers, t}) ??
            rule?.allows({...towers, t}) ??
            true);
    final options = open.where(
      (i) => i.category == Category.module && i.owner == t && i.rank(p) > 0,
    );
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            secondary: TowerIcon(
              t,
              tier: towerTier(p.level(t)),
              apex: p.apex[t],
            ),
            activeColor: GcColors.tower(t),
            title: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  t.label,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: GcColors.tower(t),
                    fontSize: 16,
                  ),
                ),
                Text(
                  t.element.label,
                  style: const TextStyle(color: GcColors.textMuted),
                ),
              ],
            ),
            subtitle: Text(
              'Cấp ${u.rank(p)} · Đòn chính ${p.rounds(t)} · ${t.cost} năng lượng${p.apex[t] == null ? "" : " · ${p.apex[t]!.label}"}${rule?.banned == t ? " · Cấm" : ""}',
            ),
            value: selected,
            onChanged: !selected && (blocked || slotsUsed >= p.towerLimit)
                ? null
                : (v) => setState(() {
                    if (selected) {
                      towers.remove(t);
                      modules.remove(t);
                    } else {
                      towers.add(t);
                    }
                  }),
          ),
          if (selected && options.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final m in options)
                  ChoiceChip(
                    label: Text('${m.label} · ${m.rank(p)}'),
                    selected: modules[t] == m.id,
                    onSelected: (v) => setState(() {
                      if (v) {
                        modules[t] = m.id;
                      } else {
                        modules.remove(t);
                      }
                    }),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Traces extends CustomPainter {
  const _Traces(this.upgrades);
  final int upgrades;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.width / 2;
    final trace = Paint()
      ..color = GcColors.core.withValues(
        alpha: .38 + .6 * upgrades / (upgrades + 10),
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    final dot = Paint()..color = trace.color;
    // Đường điện từ cây tiến hóa tỏa ra các khu của căn cứ.
    for (final dx in [-4.0, 4.0]) {
      canvas.drawLine(
        Offset(center + dx, 40),
        Offset(center + dx, size.height * 5 / 6),
        trace,
      );
    }
    for (var i = 1; i < 6; i += 2) {
      final y = size.height * i / 6;
      for (final side in [-1.0, 1.0]) {
        canvas.drawPath(
          Path()
            ..moveTo(center + side * 4, y - 12)
            ..lineTo(center + side * 16, y)
            ..lineTo(center + side * 120, y),
          trace,
        );
        canvas.drawCircle(Offset(center + side * 4, y - 12), 4, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_Traces oldDelegate) => upgrades != oldDelegate.upgrades;
}

/// Hình thu nhỏ của bản đồ: khối thép, rãnh, đường đi, ô tháp và các cổng.
class MapThumb extends StatelessWidget {
  const MapThumb(this.layout, {this.slots, super.key});
  final BattleMap layout;
  final Iterable<int>? slots;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: layout is LaneMap ? const Size(84, 160) : const Size(42, 84),
    painter: _MapThumbPainter(layout, slots),
  );
}

class _MapThumbPainter extends CustomPainter {
  _MapThumbPainter(this.layout, [this.slots]);
  final BattleMap layout;
  final Iterable<int>? slots;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / columns, h = size.height / wallRow;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)),
      Paint()..color = GcColors.floor,
    );
    for (int row = 1; row < wallRow; row++) {
      if (layout.moatRow(row) && row == 7) {
        canvas.drawRect(
          Rect.fromLTWH(0, (row - 1) * h, size.width, h),
          Paint()..color = const Color(0xff8fd43a),
        );
      }
      for (int c = 1; c <= columns; c++) {
        if (layout.rock(c, row)) {
          canvas.drawRect(
            Rect.fromLTWH((c - 1) * w, (row - 1) * h, w, h).deflate(.5),
            Paint()
              ..color = layout is LaneMap
                  ? GcColors.panelBorder
                  : const Color(0xffc3ced9),
          );
        }
      }
    }
    if (layout case final LaneMap map) {
      for (final (i, lane) in map.lanes.indexed) {
        final shift = (i - (map.lanes.length - 1) / 2) * 1.6;
        final path = Path()..moveTo((lane.first.column - .5) * w + shift, 0);
        for (final c in lane) {
          path.lineTo((c.column - .5) * w + shift, (c.row - .5) * h + shift);
        }
        path.lineTo((lane.last.column - .5) * w + shift, 13 * h);
        canvas.drawPath(
          path,
          Paint()
            ..color = laneColors[i]
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
    for (final g in layout.gates) {
      canvas.drawRect(
        Rect.fromLTWH(
          (g.left - 1) * w + .5,
          13 * h,
          (g.right - g.left + 1) * w - 1,
          h,
        ),
        Paint()..color = GcColors.core,
      );
    }
    for (final s
        in slots ??
            switch (layout) {
              final MapLayout m => m.extraSlots,
              _ => const <int>[],
            }) {
      canvas.drawCircle(
        Offset((slotColumn(s) - .5) * w, (slotRow(s) - .5) * h),
        w * .35,
        Paint()..color = GcColors.energy,
      );
    }
  }

  @override
  bool shouldRepaint(_MapThumbPainter old) => old.layout != layout;
}
