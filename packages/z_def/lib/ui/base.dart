import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../core/backup.dart';
import '../core/chapters.dart';
import '../core/config.dart';
import '../core/game.dart'
    show
        CampaignMission,
        MissionKind,
        ZoneMachine,
        Herd,
        scoutWaves,
        BattlePlan,
        Combo,
        Deputy,
        surgeCost;
import '../core/catalog.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'palette.dart';
import 'command_view.dart';
import 'art.dart';
import 'fx_kit.dart';
import 'boss_look.dart';
import 'boss_intro.dart';
import 'campaign_view.dart';
import 'chests_view.dart';
import 'gifts_view.dart';
import 'hub.dart';
import 'mech_screen.dart';
import 'area_map.dart';
import 'pieces.dart';
import 'squad.dart';
import 'steel.dart';
import 'tree.dart';
import 'zones.dart';
import 'evolution_view.dart';
import '../core/evolution.dart';
import 'play_screen.dart';

class ZDefHome extends StatefulWidget {
  const ZDefHome({
    super.key,
    required this.storage,
    this.levels,
    this.backup,
    this.chapters,
    this.clock,
  });
  final ZDefStorage storage;
  final ZDefBackup? backup;
  final List<Chapter>? chapters;
  final List<Scenario>? levels;

  /// Cố định cho test.
  final DateTime Function()? clock;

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
          herds: true,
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
          clock: widget.clock,
        );
      }
      return Scaffold(
        backgroundColor: GcColors.background,
        appBar: AppBar(
          title: const Text('Z def'),
          backgroundColor: GcColors.panel,
          foregroundColor: GcColors.text,
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ArtIcon(
                'core_0',
                size: 144,
                zoom: 1.4,
                plain: GcColors.core,
              ),
              const SizedBox(height: 24),
              if (snapshot.hasError)
                TextButton(
                  onPressed: () => setState(() => _campaign = _open()),
                  child: const Text('Không mở được Z def · Thử lại'),
                ),
              if (!snapshot.hasError)
                const CircularProgressIndicator(color: GcColors.core),
            ],
          ),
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
    this.clock,
  });
  final Campaign campaign;
  final List<Scenario> levels;
  final List<Upgrade> items;
  final List<Chapter> chapters;
  final DateTime Function()? clock;
  @override
  State<Base> createState() => _BaseState();
}

class _BaseState extends State<Base> {
  Progress get p => widget.campaign.progress;
  Facility? facility;
  int? level;
  bool selecting = false, saveError = false;
  int? picked;
  bool resetting = false;
  int get slotsUsed => towers.length;
  final towers = <TowerType>{};
  final skills = <Skill>{};

  /// Đang mở phần đọc kỹ của Chuẩn bị.
  bool _reading = false;

  /// Máy chỉ huy đang đánh thử trong đầu để tìm cách thắng.
  bool planning = false;
  DateTime get now => (widget.clock ?? DateTime.now)();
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
                SwitchListTile(
                  title: const Text('Rung máy khi gặp trùm và khi thắng'),
                  value: p.buzz && !p.reduced,
                  onChanged: p.reduced ? null : (v) => update(() => p.buzz = v),
                ),
                SwitchListTile(
                  title: const Text('Hiện đồng hồ khung hình'),
                  subtitle: const Text('Xem máy vẽ một khung mất bao lâu'),
                  value: FrameMeter.show.value,
                  onChanged: (v) => refresh(() => FrameMeter.show.value = v),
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
    ZArt.release(this);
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
          backgroundColor: GcColors.background,
          titleTextStyle: Theme.of(dialog).textTheme.titleLarge!.copyWith(
            color: GcColors.text,
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
          contentTextStyle: Theme.of(dialog).textTheme.bodyMedium!
              .copyWith(color: GcColors.textMuted, fontSize: 14),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 20,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _saveCard(p, local: true),
              const SizedBox(height: 8),
              _saveCard(remote, local: false),
              const SizedBox(height: 12),
              Text(
                'Ngày lưu ${copy.savedAt.toLocal().toString().substring(0, 16)}',
                style: const TextStyle(color: GcColors.core),
              ),
              const SizedBox(height: 8),
              const Text(
                'Z def sẽ giữ bản trên thiết bị trong before-restore.json trên Drive trước khi thay thế.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: GcColors.energy,
                foregroundColor: GcColors.ink,
              ),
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

  void _collectChests([int? chapter]) {
    final amount = p.openChests(chapter);
    if (amount == 0) return;
    p.buzzSoft();
    setState(() {});
    unawaited(save());
    notice('Đã nhận $amount linh kiện');
  }

  Future<void> _index() async {
    // Một số bản lưu cũ có sao nhưng thiếu bài đã tạo. Dùng cùng
    // mẫu và đội với prepare, không đổi chương người chơi đang xem.
    for (final c in p.readyChapters) {
      final n = c * 5;
      p.generated.putIfAbsent(
        n,
        () => widget.chapters[(c - 2) % widget.chapters.length].generate(
          n,
          widget.levels.last,
          opened: p.opened,
          mainTower: p.mainTower,
          recipes: p.recipes,
        ),
      );
    }
    final choice = await showModalBottomSheet<ChapterChoice>(
      context: context,
      backgroundColor: GcColors.background,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (_) => ChapterIndex(p, collect: _collectChests),
    );
    if (!mounted || choice == null) return;
    if (choice.level case final n?) {
      advance(n);
    } else {
      changeChapter(choice.chapter);
    }
  }

  void changeChapter(int chapter) {
    setState(() {
      picked = null;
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

  /// Bài đầu tiên chưa thắng của chương đang mở, hết thì bài cuối chương.
  int get upcoming {
    final last = p.first + widget.levels.length - 1;
    for (var n = p.first; n <= last; n++) {
      if (p.available(n) && !p.stars.containsKey(n)) return n;
    }
    return last;
  }

  String stageName(int n) => n <= 5 ? scenario(n).name : _chapter.name;

  /// Vào thẳng bước chuẩn bị của bài kế, sang chương mới nếu cần.
  void advance(int n) {
    if (!p.available(n)) return;
    if (chapterOf(n) != p.chapter) changeChapter(chapterOf(n));
    setState(() {
      facility = null;
      selecting = true;
      picked = n;
    });
    select(n);
  }

  void select(int n) {
    setState(() {
      level = n;
      _reading = false;
      towers.clear();
      skills.clear();
      final suggested = suggestion(n, scenario(n));
      for (final i in widget.items.where((u) => u.unlocked(p))) {
        if (i.category == Category.tower && towers.length < p.towerLimit) {
          final type = TowerType.values.byName(i.id);
          if (suggested != null && !suggested.contains(type)) continue;
          towers.add(type);
        }
        if (i.category == Category.active && skills.length < 2) {
          skills.add(Skill.values.byName(i.id));
        }
      }
    });
  }

  Set<TowerType>? suggestion(int n, Scenario s) => s.limit?.suggest(
    p.opened,
    p.towerLimit,
    air: _enemies(n).any((r) => r.flies),
  );

  Future<void> play() async {
    final n = level!;
    final loadout = Loadout(
      towers: towers,
      skills: skills,
      modules: p.defaultsFor(towers),
    );
    if (!p.available(n) ||
        !loadout.allowed(p, widget.items, scenario(n).limit)) {
      return;
    }
    final exit = await Navigator.of(context).push(
      MaterialPageRoute<BattleExit>(
        builder: (_) => PlayScreen(
          campaign: widget.campaign,
          scenario: scenario(n),
          level: n,
          next: next(n),
          prepareChapter: () => p.prepare(widget.chapters, widget.levels.last),
          loadout: loadout,
          clock: widget.clock,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      level = null;
      selecting = false;
      picked = null;
      // Trận đã trả tranh của màn này, lấy lại từ đầu.
      _sheets = null;
      if (exit == BattleExit.workshop) facility = Facility.tree;
    });
    if (exit == BattleExit.next) advance(n + 1);
  }

  /// Các chế độ chơi phụ có màn riêng, xong thì về căn cứ.
  Future<void> _visit(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(() => _sheets = null);
  }

  Future<void> fly() =>
      _visit(MechScreen(campaign: widget.campaign, clock: widget.clock));
  Future<void> hold() =>
      _visit(AreaMap(campaign: widget.campaign, clock: widget.clock));

  /// Máy chỉ huy đánh lại bài [n] đã thắng.
  Future<void> assist(int n) async {
    if (planning || !p.stars.containsKey(n)) return;
    setState(() => planning = true);
    final plan = await _rehearse(Deputy(p, scenario(n), n));
    if (!mounted) return;
    setState(() => planning = false);
    if (plan == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Máy chưa tìm được cách thắng bài này. Hãy chọn bài khác hoặc nâng thêm tháp.',
          ),
        ),
      );
      return;
    }
    var again = true;
    while (again && mounted) {
      again =
          await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => DeputyPlay(
                campaign: widget.campaign,
                scenario: scenario(n),
                level: n,
                plan: plan,
                clock: widget.clock,
              ),
            ),
          ) ??
          false;
    }
    if (mounted) setState(() => _sheets = null);
  }

  /// Mỗi cách đánh thử xong thì nhường một nhịp để màn hình không đứng.
  Future<BattlePlan?> _rehearse(Deputy deputy) async {
    for (final plan in deputy.plans) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
      if (!mounted) return null;
      if (deputy.rehearse(plan) > 0) return plan;
    }
    return null;
  }

  void _playFor(GameMode mode) => switch (mode) {
    GameMode.campaign => setState(() => selecting = true),
    GameMode.mech => unawaited(fly()),
    GameMode.siege => unawaited(hold()),
  };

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
          'nâng cấp bị động, ngọc, thông thạo, công thức ghép, sao, các bài đã thắng, tầng và cấp máy chiến đấu, cấp chỉ huy và sơn tháp, kỷ lục Sinh tồn, quà, huy hiệu, thống kê, kháng tháp và nhật ký tiến hóa của quái.\n\n'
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
        picked = null;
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
            ? 'Chuẩn bị · Bài ${stageOf(level!)}'
            : selecting
            ? 'Chiến dịch'
            : 'Căn cứ');
    _focusArt();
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
          outlinedButtonTheme: steelOutlined,
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: GcColors.energy,
              foregroundColor: GcColors.ink,
              textStyle: Theme.of(context).textTheme.labelLarge!
                  .copyWith(fontWeight: FontWeight.w800),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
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
                    TweenAnimationBuilder<int>(
                      tween: IntTween(end: p.parts),
                      duration: p.reduced
                          ? Duration.zero
                          : selecting && level == null
                          ? const Duration(milliseconds: 650)
                          : const Duration(milliseconds: 380),
                      builder: (_, parts, _) => TopBar(
                        title: title,
                        parts: parts,
                        onBack: back,
                        actions: [
                          if (atBase)
                            SteelTap(
                              tooltip: 'Hiệu ứng trận đấu',
                              onTap: settings,
                              padding: const EdgeInsets.all(8),
                              child: const Icon(Icons.settings, size: 22),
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
                    Expanded(child: _body(title)),
                    ..._bottom(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(String title) {
    if (atBase) {
      return HubView(
        progress: p,
        items: widget.items,
        stars: _chapterStars,
        command: CommandBadge(
          p.command,
          onTap: () => showCommand(context, p, () {
            setState(() {});
            unawaited(save());
          }),
        ),
        onOpen: (f) => setState(() => facility = f),
        footer: backup == null ? null : _drive(backup!),
      );
    }
    if (facility != null && facility != Facility.data) {
      return EvolutionTree(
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
      );
    }
    return SingleChildScrollView(
      key: ValueKey((title, level, p.chapter)),
      padding: facility == null
          ? const EdgeInsets.fromLTRB(10, 8, 10, 4)
          : const EdgeInsets.all(16),
      child: facility != null
          ? _archive()
          : level != null
          ? _loadout(level!)
          : _levels(),
    );
  }

  int get _chapterStars => p.chapterStars(p.chapter);

  /// Nút chính luôn nằm cuối màn, không trôi theo nội dung.
  List<Widget> _bottom() {
    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      child: child,
    );
    if (atBase) {
      final n = upcoming;
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
          child: GiftBar(
            progress: p,
            worth: p.battleWorth(n, scenario(n)),
            now: () => now,
            onChanged: () {
              setState(() {});
              unawaited(save());
            },
            onPlay: _playFor,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: ModeDoor.mech(p.hangar, onTap: fly)),
                const SizedBox(width: 8),
                Expanded(child: ModeDoor.siege(p, onTap: hold)),
              ],
            ),
          ),
        ),
        pad(
          Row(
            children: [
              Expanded(
                child: MainButton(
                  'Đánh tiếp',
                  key: const Key('continue'),
                  sub: 'Bài ${stageOf(n)} · ${stageName(n)}',
                  icon: Icons.play_arrow_rounded,
                  onTap: () => advance(n),
                ),
              ),
              const SizedBox(width: 8),
              SteelTap(
                radius: 18,
                onTap: () => setState(() => selecting = true),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.map_outlined, color: GcColors.core, size: 22),
                    Text(
                      'Chiến dịch',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ];
    }
    if (level case final n?) {
      return [
        if (scenario(n).challenge case final c? when !c.accepts(towers, null))
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Bộ này chỉ có thể đạt tối đa 2 sao.',
              style: TextStyle(color: GcColors.enemy),
            ),
          ),
        pad(
          MainButton(
            'Vào trận',
            icon: Icons.play_arrow_rounded,
            onTap: slotsUsed == 0 ? null : play,
          ),
        ),
      ];
    }
    if (selecting) {
      final n = picked ?? upcoming;
      return [
        pad(
          Row(
            children: [
              if (p.stars.containsKey(n)) ...[
                Expanded(
                  child: MainButton(
                    planning ? 'Đang tính…' : 'Máy đánh giúp',
                    key: const Key('assist'),
                    sub: p.gifts.deputy.left(now) > 0
                        ? 'Còn ${p.gifts.deputy.left(now)} ván thưởng đủ'
                        : 'Nhận một phần ba',
                    colors: const [GcColors.tealTop, GcColors.tealBottom],
                    onTap: planning ? null : () => unawaited(assist(n)),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: MainButton(
                  'Trinh sát',
                  sub: p.stars.containsKey(n) ? 'Tự tay đánh' : null,
                  onTap: p.available(n) && !planning ? () => select(n) : null,
                ),
              ),
            ],
          ),
        ),
      ];
    }
    return const [];
  }

  bool get _showHerdBook =>
      p.herds.isNotEmpty || widget.chapters.any((chapter) => chapter.herds);
  int _bookZone = 0;
  Set<String>? _sheets;

  /// Giữ đúng các tấm tranh màn này cần, màn khác thì trả bộ nhớ.
  void _focusArt() {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final sheets = {
      if (atBase) ...{
        ...HubView.sheets,
        for (final g in HubView.guards(p))
          if (g.tier > 0 || g.type.ownSheet) 'tower_${g.type.name}',
        ...ModeDoor.mechSheets,
        GiftBar.sheet,
      } else if (level case final n?) ...{
        if (scenario(n).leader > 0) Zone.of(chapterOf(n)).chiefFrame,
        if (scenario(n).herdShare > 0)
          for (final h in _herds(n)) 'herd_${h.name}',
        for (final r in _enemies(n)) 'mob_${r.name}',
        if (scenario(n).boss) ...[
          HubView.parts,
          scenario(n).bossKind.atlas(scenario(n).bossKind.isMad(chapterOf(n))),
        ],
        ..._towerSheets,
      } else if (selecting) ...{
        Zone.of(p.chapter).board,
        if (BossKind.queen.isMad(p.chapter)) "mob_mad",
        GiftBar.sheet,
        for (final k in BossKind.values) k.sheet,
        HubView.parts,
        for (final r in _enemies(picked ?? upcoming)) 'mob_${r.name}',
      } else if (facility == Facility.data) ...{
        if (_showHerdBook)
          for (final h in Herd.zones[_bookZone]) 'herd_${h.name}',
      } else if (facility != Facility.data) ...{
        ..._towerSheets,
        if (p.unlockedChapter >= Fusion.chapter) ...[
          for (final f in Fusion.values) 'fusion_${f.name}',
          for (final k in BossKind.values) k.sheet,
        ],
      },
    };
    if (_sheets case final old?
        when old.length == sheets.length && old.containsAll(sheets)) {
      return;
    }
    _sheets = sheets;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _sheets == sheets) ZArt.focus(this, sheets);
    });
  }

  Set<String> get _towerSheets => {
    for (final t in TowerType.values)
      if (p.owns(t) && towerTier(p.level(t)) > 0) 'tower_${t.name}',
    for (final f in p.recipes) 'fusion_${f.name}',
  };

  Iterable<(RobotType, Herd?)> _roster(int n) {
    final s = scenario(n);
    return scoutWaves(
      s,
      n,
      MutationPlan(s, p.evolution.at(n)),
    ).expand((row) => row);
  }

  Set<Herd> _herds(int n) =>
      _roster(n).map((r) => r.$2).whereType<Herd>().toSet();

  Set<RobotType> _enemies(int n) {
    final s = scenario(n);
    final all = {
      if (s.herdShare == 0) ...s.enemies else for (final r in _roster(n)) r.$1,
      if (s.gardenRules &&
          chapterOf(n) >= 14 &&
          QueenMove.at(n).contains(QueenMove.eggs))
        RobotType.nest,
    };
    if (all.contains(RobotType.nest)) all.add(RobotType.larva);
    return all;
  }

  Widget _saveCard(Progress data, {required bool local}) => SteelPlate(
    radius: 12,
    padding: const EdgeInsets.all(12),
    colors: local ? GcColors.steel : GcColors.selected,
    child: Row(
      children: [
        Icon(
          local ? Icons.phone_android : Icons.cloud_download_outlined,
          color: local ? GcColors.textMuted : GcColors.core,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                local ? 'Trên máy' : 'Trên Drive',
                style: const TextStyle(
                  color: GcColors.text,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (local && widget.campaign.empty)
                const Text('Chưa có tiến trình')
              else
                Text(
                  'Chương ${data.chapter} · Bài ${data.stage}\n${data.parts} linh kiện',
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _drive(ZDefBackup drive) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      children: [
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
    ),
  );

  Widget _archive() {
    final history = p.evolution.history;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_showHerdBook) ...[
          _heading('Quái theo khu', p.herds.length, Herd.values.length),
          Row(
            children: [
              IconButton(
                onPressed: () =>
                    setState(() => _bookZone = (_bookZone - 1) % 5),
                icon: const Icon(Icons.chevron_left),
                tooltip: 'Khu trước',
              ),
              Expanded(
                child: Text(
                  Zone.values[_bookZone].label,
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                onPressed: () =>
                    setState(() => _bookZone = (_bookZone + 1) % 5),
                icon: const Icon(Icons.chevron_right),
                tooltip: 'Khu sau',
              ),
            ],
          ),
          TileGrid(
            least: 135,
            children: [
              for (final h in Herd.zones[_bookZone])
                HerdTile(h, known: p.herds.contains(h.name)),
            ],
          ),
        ],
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
        _heading(
          'Trùm đã hạ',
          BossKind.values.where((b) => p.beaten(b) > 0).length,
          BossKind.values.length,
        ),
        for (final b in BossKind.values) _bossCard(b),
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

  Widget _bossCard(BossKind b) {
    final n = p.beaten(b);
    return _card(
      Row(
        children: [
          BossPortrait(b, size: 76, hidden: n == 0),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(n == 0 ? 'Chưa hạ lần nào' : 'Đã hạ $n lần · ${b.tip}'),
                if (p.coresEarned(b) > 0)
                  Text(
                    'Đang có ${p.cores(b)} lõi',
                    style: TextStyle(
                      color: b.color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text(
                  b.home,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: GcColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
      if (chapter && p.chapter >= 12) ...[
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

  Widget _challenge(Challenge c, int n) => Text(
    'Thử thách · ${c.describe(c.boss.isMad(chapterOf(n)))}',
    style: const TextStyle(color: GcColors.energy, fontWeight: FontWeight.w600),
  );

  Widget _levels() {
    final n = picked ?? upcoming;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (p.unlockedChapter > 1)
              SteelTap(
                tooltip: 'Chương trước',
                padding: const EdgeInsets.all(8),
                onTap: p.chapter == 1
                    ? null
                    : () => changeChapter(p.chapter - 1),
                child: const Icon(Icons.chevron_left),
              ),
            Expanded(
              child: InkWell(
                key: const Key('chapter-index'),
                borderRadius: BorderRadius.circular(15),
                onTap: _index,
                child: Column(
                  children: [
                    Text(
                      p.unlockedChapter > 1
                          ? 'Chương ${p.chapter} / ${p.unlockedChapter}'
                          : 'Chương 1',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: GcColors.energy,
                          size: 17,
                        ),
                        Flexible(
                          child: Text(
                            ' $_chapterStars / 15 · ${Zone.of(p.chapter).label}',
                            style: const TextStyle(color: GcColors.textMuted),
                          ),
                        ),
                        const Icon(
                          Icons.apps_rounded,
                          size: 18,
                          color: GcColors.core,
                          semanticLabel: 'Mục lục chương',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (p.unlockedChapter > 1)
              SteelTap(
                tooltip: 'Chương sau',
                padding: const EdgeInsets.all(8),
                onTap: p.chapter == p.unlockedChapter
                    ? null
                    : () => changeChapter(p.chapter + 1),
                child: const Icon(Icons.chevron_right),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: CampaignMap(
            zone: Zone.of(p.chapter),
            picked: n,
            current: p.stars.containsKey(upcoming) ? null : upcoming,
            missions: {
              for (var i = p.first; i < p.first + widget.levels.length; i++)
                i: ?scenario(i).missionFor(i),
            },
            stages: [
              for (var i = p.first; i < p.first + widget.levels.length; i++)
                (
                  level: i,
                  stars: p.stars[i] ?? 0,
                  open: p.available(i),
                  boss: stageOf(i) == 5 ? scenario(i).bossKind : null,
                  extra: p.extras[i] ?? 0,
                ),
            ],
            // Chạm lần hai vào bài đang chọn thì vào thẳng bước chuẩn bị.
            onPick: (i) => i == n && picked != null && p.available(i)
                ? select(i)
                : setState(() => picked = i),
          ),
        ),
        const SizedBox(height: 10),
        if (p.chapter >= 4) ...[
          ChapterChest(p, collect: () => _collectChests(p.chapter)),
          const SizedBox(height: 10),
        ],
        _stageCard(n),
        if (p.chapter > 1) _card(_brief(scenario(p.first), chapter: true)),
        const Text(
          'Cách lấy sao\nThắng được 1 sao. Chương 1–3 cần giữ 50% máu tường để đạt 2 sao, 90% để đạt 3 sao. '
          'Từ Chương 4, giữ ít nhất 60% để đạt 2 sao và hoàn thành thử thách để đạt 3 sao. '
          'Chơi lại vẫn giữ kỷ lục và nhận thêm 30 linh kiện mỗi sao mới. '
          'Từ Chương 4, đủ 10 và 15 sao trong chương để mở hai phần rương.',
          style: TextStyle(color: GcColors.textMuted),
        ),
      ],
    );
  }

  Widget _stageCard(int n) {
    final s = scenario(n);
    final changes = p.evolution.at(n);
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bài ${stageOf(n)} · ${stageName(n)}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StarRow(p.stars[n] ?? 0, size: 20),
            ],
          ),
          if (s.missionFor(n) case final kind?) ...[
            MissionLabel(kind),
            _line(Text(kind.hint)),
          ],
          Text(
            p.available(n)
                ? '${s.waves.length} đợt${s.boss ? " · ${s.bossKind.title(s.bossKind.isMad(chapterOf(n)))}" : ""}${changes.isEmpty ? "" : " · ${changes.map((m) => m.label).join(" · ")}"}'
                : 'Thắng bài ${stageOf(n) - 1} để mở',
            style: const TextStyle(color: GcColors.textMuted),
          ),
          if (p.stars.containsKey(n) && Extra.open(n))
            Text(
              p.extras[n] == null
                  ? 'Thắng lại thì được đánh tiếp tối đa ${Extra.most} đợt thêm'
                  : 'Đợt thêm nhiều nhất: ${p.extras[n]}/${Extra.most}',
              style: const TextStyle(color: GcColors.pulse),
            ),
          const SizedBox(height: 6),
          Wrap(
            children: [
              for (final r in _enemies(n))
                Tooltip(message: r.label, child: ArtIcon.robot(r, size: 50)),
            ],
          ),
          if (chapterOf(n) >= 12) _weather(s.weather),
          if (s.map != MapLayout.straight) _map(s.map),
          if (s.challenge case final c?) _challenge(c, n),
          if (s.limit case final rule?)
            if (!s.has(Variant.ban))
              Text(rule.label, style: const TextStyle(color: GcColors.energy)),
          if (s.variants.isNotEmpty)
            Text(
              s.variants.map(s.variantLabel).join(' · '),
              style: const TextStyle(color: GcColors.enemy),
            ),
        ],
      ),
    );
  }

  /// Chuẩn bị gọn trong một màn: tóm tắt bài, đội tháp, kỹ năng rồi tới quái.
  /// Mọi lời dài nằm trong "Xem kỹ".
  Widget _loadout(int n) {
    final scenario = this.scenario(n);
    final enemies = _enemies(n);
    final herds = scenario.herdShare == 0 ? <Herd>{} : _herds(n);
    final open = widget.items.where((u) => u.unlocked(p));
    final rule = scenario.limit;
    final plan = MutationPlan(scenario, p.evolution.at(n)).affected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.relief[n] case final r?) _card(_rescue(n, r)),
        _summary(n, scenario),
        const SizedBox(height: 7),
        SquadCheck(
          enemies,
          towers,
          null,
          cap: rule?.cap(p.towerLimit) ?? p.towerLimit,
        ),
        const SizedBox(height: 5),
        TileGrid(
          least: 62,
          most: 5,
          gap: 6,
          children: [
            for (final u in open.where((u) => u.category == Category.tower))
              _tower(TowerType.values.byName(u.id)),
          ],
        ),
        if (open.any((u) => u.category == Category.active)) ...[
          Row(
            children: [
              for (final (i, u)
                  in open
                      .where((u) => u.category == Category.active)
                      .indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: _skill(Skill.values.byName(u.id), u.label)),
              ],
            ],
          ),
          const SizedBox(height: 6),
        ],
        if (chapterOf(n) >= 6) ...[
          DoctrineRow(p.command, towers.length, () {
            setState(() {});
            unawaited(save());
          }),
          const SizedBox(height: 6),
        ],
        _foes(enemies, herds, plan),
        const SizedBox(height: 5),
        if (scenario.boss) _bossLine(n, scenario),
        if (scenario.leader > 0) _leaderLine(n),
        if (_reading) _details(n, scenario, enemies, herds, plan),
      ],
    );
  }

  /// Hình bản đồ và những điều phải biết trước khi chọn đội, mỗi điều một dòng.
  Widget _summary(int n, Scenario s) => Row(
    children: [
      if (s.map != MapLayout.straight) ...[
        SteelPlate(
          radius: 12,
          padding: const EdgeInsets.all(4),
          child: SizedBox(
            height: 82,
            child: FittedBox(
              child: MapThumb(
                s.map,
                mission: s.missionFor(n),
                level: n,
                slots: s.lanes?.slots.take(s.fourSlots ? 4 : 6),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
      ],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Trinh sát · Bài ${stageOf(n)} · ${s.waves.length} đợt',
              style: const TextStyle(
                color: GcColors.pulse,
                fontWeight: FontWeight.bold,
                fontSize: 15.5,
              ),
            ),
            if (s.missionFor(n) case final kind?) ...[
              MissionLabel(kind),
              _line(Text(kind.hint)),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 3,
              children: [
                if (s.map != MapLayout.straight)
                  Tag(
                    s.map is MapLayout && !p.seenMaps.contains(s.map)
                        ? '${s.map.label} · Bản đồ mới'
                        : s.map.label,
                    GcColors.energy,
                    icon: mapIcon(s.map),
                  ),
                if (chapterOf(n) >= 12)
                  Tag(s.weather.label, GcColors.core, icon: s.weather.icon),
                if (s.map != MapLayout.straight ||
                    chapterOf(n) >= 12 && s.weather != Weather.clear)
                  Tag(
                    '+${s.map != MapLayout.straight && chapterOf(n) >= 12 && s.weather != Weather.clear ? 21 : 10}%',
                    GcColors.pulse,
                    icon: Icons.memory,
                  ),
              ],
            ),
            if (s.challenge case final c?) _line(_challenge(c, n)),
            if (s.limit case final rule?)
              _line(
                Text(
                  'Giới hạn · ${rule.label}',
                  style: const TextStyle(color: GcColors.energy),
                ),
              ),
            for (final e in p.resistance.entries)
              _line(
                Text(
                  'Quái đang kháng ${[...TowerType.values.where((t) => t.name == e.key).map((t) => t.label), ...p.recipes.where((t) => t.name == e.key).map((t) => t.label)].single} −${10 * e.value}%',
                  style: const TextStyle(
                    color: GcColors.enemy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            // Chỉ mở bài hay chương kế thì khỏi nhắc.
            if (unlockLabel(n, p) case final prize
                when !p.stars.containsKey(n) &&
                    !prize.startsWith(RegExp(r'Bài|Chương')))
              _line(
                Text(
                  'Thắng mở $prize',
                  style: const TextStyle(color: GcColors.energy),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  /// Câu dài thì thu lại cho vừa một dòng, không đẩy đội tháp xuống dưới.
  Widget _line(Widget text) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: FittedBox(fit: BoxFit.scaleDown, child: text),
  );

  Widget _foes(
    Set<RobotType> enemies,
    Set<Herd> herds,
    Map<Mutation, Set<RobotType>> plan,
  ) => SteelTap(
    key: const Key('scout-more'),
    padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
    onTap: () => setState(() => _reading = !_reading),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(width: 4),
            const Expanded(
              child: Text(
                'Quái và thứ chúng sợ',
                style: TextStyle(fontSize: 12.5, color: GcColors.textMuted),
              ),
            ),
            Text(
              _reading ? 'Thu gọn' : 'Xem kỹ',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: GcColors.core,
              ),
            ),
            Icon(
              _reading ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: GcColors.core,
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, box) {
            final count = enemies.length + herds.length;
            // Tối đa mười con một hàng, nhiều hơn thì chia đều hai hàng.
            final row = count <= 9 ? count : (count / 2).ceil();
            final wide = (box.maxWidth / row).clamp(0.0, 60.0);
            return Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final r in enemies)
                  Container(
                    width: wide,
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FoeChip(
                      r,
                      mutations: [
                        for (final e in plan.entries)
                          if (e.value.contains(r)) e.key,
                      ],
                    ),
                  ),
                for (final h in herds)
                  Container(
                    width: wide,
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FoeChip.herd(h),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );

  Widget _skill(Skill s, String label) {
    final on = skills.contains(s);
    return SteelTap(
      key: ValueKey('skill-${s.name}'),
      selected: on,
      radius: 12,
      colors: on ? GcColors.selected : GcColors.steel,
      outline: on ? GcColors.core : null,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      onTap: !on && skills.length >= 2
          ? null
          : () => setState(() => on ? skills.remove(s) : skills.add(s)),
      child: Center(
        heightFactor: 1,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              Icon(
                switch (s) {
                  Skill.strike => Icons.rocket_launch,
                  Skill.repair => Icons.build,
                  Skill.emp => Icons.electric_bolt,
                },
                size: 18,
                color: on ? GcColors.core : GcColors.textMuted,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _threat(Widget icon, String title, Color color, String tip) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: SteelPlate(
      radius: 14,
      outline: color.withValues(alpha: .5),
      padding: const EdgeInsets.fromLTRB(6, 3, 10, 3),
      child: Row(
        children: [
          SizedBox.square(dimension: 44, child: FittedBox(child: icon)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _line(
                  Text(
                    title,
                    style: TextStyle(color: color, fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  tip,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.2,
                    color: GcColors.energy,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _bossLine(int n, Scenario s) {
    final mad = s.bossKind.isMad(chapterOf(n));
    final queen = !mad && s.bossKind == BossKind.queen;
    return _threat(
      queen
          ? const ArtIcon('queen_face', size: 60)
          : BossPortrait(s.bossKind, mad: mad, size: 60),
      'Đợt cuối · ${queen ? "Nữ chúa đột biến" : s.bossKind.title(mad)} · ${s.bossKind.parts(s.actHealth).body} máu',
      mad ? s.bossKind.tone(true) : GcColors.enemy,
      queen
          ? QueenMove.at(n).map((m) => m.label).join(' · ')
          : s.bossKind.advice(mad),
    );
  }

  Widget _leaderLine(int n) => _threat(
    ArtIcon(Zone.of(chapterOf(n)).chiefFrame, size: 60, zoom: 1.3),
    'Giữa đợt cuối · ${Zone.of(chapterOf(n)).chief}',
    GcColors.enemy,
    'Để dành ${surgeCost.round()} năng lượng cho Siêu tháp',
  );

  String _brood(Scenario s) => s.bossKind == BossKind.queen
      ? s.production?.label ?? 'Chó đột biến, Mắt bay rồi Kẻ chạy điên'
      : s.bossKind.brood(air: towers.contains(TowerType.antiAir)).label;

  Widget _boss(int n, Scenario s) {
    final mad = s.bossKind.isMad(chapterOf(n));
    return _card(
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mad && s.bossKind == BossKind.queen)
            const ArtIcon('queen_face', size: 84)
          else
            BossPortrait(s.bossKind, mad: mad, size: 84),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Đợt cuối · ${!mad && s.bossKind == BossKind.queen ? "Nữ chúa đột biến" : s.bossKind.title(mad)}',
                  style: TextStyle(
                    color: mad ? s.bossKind.tone(true) : GcColors.enemy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Cột 4 · ${s.bossKind.parts(s.actHealth).body} máu · Gọi ${_brood(s)}.',
                ),
                Text(
                  'Ba hồi · Đầu hồi 2 và 3 trùm nạp đòn lớn 7 giây, bắn mất ${s.bossKind.blockPercent(mad)}% máu là chặn được',
                ),
                if (mad || s.bossKind != BossKind.queen)
                  Text(
                    s.bossKind.advice(mad),
                    style: const TextStyle(color: GcColors.energy),
                  )
                else
                  for (final move in QueenMove.at(n))
                    Text(
                      move.label,
                      style: const TextStyle(color: GcColors.energy),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Quái đầu đàn giữa đợt cuối.
  Widget _leader(int n, Scenario s) => _card(
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ArtIcon(Zone.of(chapterOf(n)).chiefFrame, size: 76, zoom: 1.3),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Giữa đợt cuối · ${Zone.of(chapterOf(n)).chief}',
                style: const TextStyle(
                  color: GcColors.enemy,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Gã khổng lồ to gấp đôi, ${s.leaderHealth} máu, phá tường nhanh gấp ba.',
              ),
              Text(
                'Để dành ${surgeCost.round()} năng lượng cho Siêu tháp',
                style: const TextStyle(color: GcColors.energy),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// Phần đọc kỹ của trinh sát, chạm vào dải quái mới mở.
  Widget _details(
    int n,
    Scenario s,
    Set<RobotType> enemies,
    Set<Herd> herds,
    Map<Mutation, Set<RobotType>> plan,
  ) => _card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (s.missionFor(n) case final kind?) ...[
          MissionLabel(kind),
          Text(kind.hint),
          const SizedBox(height: 8),
        ],
        if (s.map != MapLayout.straight) ...[
          _map(s.map),
          Text(s.map.intro),
          const SizedBox(height: 8),
        ],
        if (chapterOf(n) >= 12) ...[
          _weather(s.weather),
          Text(s.weather.effect),
          const SizedBox(height: 8),
        ],
        if (s.limit != null)
          Text('Gợi ý · ${suggestion(n, s)!.map((t) => t.label).join(" · ")}'),
        if (ZoneMachine.at(chapterOf(n)) case final machine?)
          Text(
            machine.hint,
            style: TextStyle(color: machine.color, fontWeight: FontWeight.w600),
          ),
        for (final combo in Combo.available(towers, {
          for (final m in [Module.fire, Module.ion])
            if ((p.modules[m.name] ?? 0) > 0) m.owner: m.name,
        }))
          Text(switch (combo) {
            Combo.burn =>
              'Đại bác + Súng liên thanh · ${combo.detail} (khi gắn Đạn cháy)',
            Combo.ion =>
              'Cột điện + Tia laser · ${combo.detail} (khi gắn Laser phá màng)',
            _ => '${combo.label} · ${combo.detail}',
          }, style: const TextStyle(color: GcColors.core)),
        if (chapterOf(n) >= 6 && p.command.doctrines.isNotEmpty)
          DoctrineTrades(p.command, towers.length),
        const SizedBox(height: 8),
        if (s.boss) _boss(n, s),
        if (s.leader > 0) _leader(n, s),
        TileGrid(
          least: 80,
          children: [
            for (final r in enemies)
              RobotTile(
                r,
                mutations: [
                  for (final e in plan.entries)
                    if (e.value.contains(r)) e.key,
                ],
              ),
          ],
        ),
        if (herds.isNotEmpty)
          TileGrid(least: 135, children: [for (final h in herds) HerdTile(h)]),
        const Divider(height: 24),
        if (n > 5) ...[_brief(s), const Divider(height: 24)],
        if (s.boss) ...[
          Text(
            s.bossKind.isMad(chapterOf(n))
                ? 'Phá hai cụm máy ở hai bên trước. Mỗi cụm vỡ làm trùm choáng và mất 6% máu.'
                : s.bossKind.guide,
          ),
          Text(
            'Đòn lớn · ${s.bossKind.attack(s.bossKind.isMad(chapterOf(n)))}',
          ),
          Text(
            '${s.bossKind.title(s.bossKind.isMad(chapterOf(n)))} · Không sợ hoặc chịu nguyên tố',
          ),
          const SizedBox(height: 8),
        ],
        for (final r in enemies) Text('${r.label} · ${r.counter}'),
        for (final r in enemies.where((r) => r.specialist || r.gardenPest))
          Text(
            '${r.label} · ${r.scout}',
            style: const TextStyle(color: GcColors.energy),
          ),
        if (s.direction(0) != null)
          Text(
            'Hướng mở đợt · ${[for (var i = 0; i < s.waves.length; i++) s.direction(i)].join(" · ")}',
          ),
        for (final e in plan.entries) MutationInfo(e.key, robots: e.value),
      ],
    ),
  );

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
            'Đã bỏ · ${[for (final c in now.eased) c == 'mission' ? full.missionFor(n)?.label : full.hardships[c]].join(' · ')}',
            style: const TextStyle(color: GcColors.energy),
          ),
        const SizedBox(height: 6),
        if (r.losses >= Relief.every && now.missionFor(n) != null) ...[
          const Text('Bỏ việc không tốn lượt bỏ luật. Bài tối đa 2 sao.'),
          OutlinedButton(
            onPressed: () => apply(p.easeMission(n)),
            child: const Text('Về bài giữ tường'),
          ),
        ],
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

  Widget _tower(TowerType t) {
    final selected = towers.contains(t);
    final rule = scenario(level!).limit;
    final blocked = !(rule?.allows({...towers, t}) ?? true);
    return TowerTile(
      t,
      key: ValueKey('pick-${t.name}'),
      progress: p,
      selected: selected,
      banned: rule?.banned == t,
      tall: p.opened.length > 5 ? 42 : 66,
      onTap: !selected && (blocked || slotsUsed >= p.towerLimit)
          ? null
          : () => setState(() {
              if (selected) {
                towers.remove(t);
              } else {
                towers.add(t);
              }
            }),
    );
  }
}

/// Hình thu nhỏ của bản đồ: khối thép, rãnh, đường đi, ô tháp và các cổng.
class MapThumb extends StatelessWidget {
  const MapThumb(
    this.layout, {
    this.slots,
    this.mission,
    this.level = 0,
    super.key,
  });
  final BattleMap layout;
  final MissionKind? mission;
  final int level;
  final Iterable<int>? slots;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: layout is LaneMap ? const Size(84, 160) : const Size(42, 84),
    painter: _MapThumbPainter(layout, mission, level, slots),
  );
}

class _MapThumbPainter extends CustomPainter {
  _MapThumbPainter(this.layout, this.mission, this.level, this.slots);
  final BattleMap layout;
  final MissionKind? mission;
  final int level;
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
        final selected = i == level % map.lanes.length;
        final truck = selected && mission == MissionKind.truck;
        final shift = (i - (map.lanes.length - 1) / 2) * 1.6;
        final path = Path()..moveTo((lane.first.column - .5) * w + shift, 0);
        for (final c in lane) {
          path.lineTo((c.column - .5) * w + shift, (c.row - .5) * h + shift);
        }
        path.lineTo((lane.last.column - .5) * w + shift, 13 * h);
        canvas.drawPath(
          path,
          Paint()
            ..color = truck ? GcColors.core : laneColors[i]
            ..style = PaintingStyle.stroke
            ..strokeWidth = truck ? 4 : 1.8
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
    if (layout case final LaneMap map when mission == MissionKind.drill) {
      final c = map.lanes[level % map.lanes.length].lastWhere(
        (c) => c.row == 8,
      );
      final p = Offset((c.column - .5) * w, 7.5 * h);
      canvas.drawCircle(p, 7, Paint()..color = GcColors.edge);
      canvas.drawCircle(p, 5, Paint()..color = GcColors.core);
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
  bool shouldRepaint(_MapThumbPainter old) =>
      old.layout != layout || old.mission != mission || old.level != level;
}
