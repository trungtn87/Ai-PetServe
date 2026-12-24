part of 'play_screen.dart';

extension RarityLook on Rarity {
  Color get color => switch (this) {
    Rarity.common => const Color(0xff7fd0ff),
    Rarity.rare => const Color(0xffc49bff),
    Rarity.epic => GcColors.energy,
  };
  List<Color> get fill => switch (this) {
    Rarity.common => const [Color(0xff2f5f7d), Color(0xff172833)],
    Rarity.rare => const [Color(0xff5b3f8f), Color(0xff241a3a)],
    Rarity.epic => const [Color(0xff8a6410), Color(0xff33240a)],
  };
}

extension SiegeLook on SiegeCard {
  IconData get icon => switch (this) {
    SiegeCard.power => Icons.whatshot,
    SiegeCard.speed => Icons.fast_forward_rounded,
    SiegeCard.mend => Icons.healing,
    SiegeCard.charge => Icons.battery_charging_full,
    SiegeCard.plate => Icons.shield,
    SiegeCard.dynamo => Icons.bolt,
    SiegeCard.scope => Icons.gps_fixed,
    SiegeCard.drill => Icons.arrow_upward_rounded,
    SiegeCard.barrel => Icons.call_split_rounded,
    SiegeCard.meteor => Icons.local_fire_department,
    SiegeCard.reload => Icons.update,
    SiegeCard.bounty => Icons.savings,
    SiegeCard.barrier => Icons.security,
    SiegeCard.hunter => Icons.bug_report,
    SiegeCard.slick => Icons.ac_unit,
    SiegeCard.spikes => Icons.change_history_rounded,
    SiegeCard.master => Icons.keyboard_double_arrow_up_rounded,
    SiegeCard.spare => Icons.favorite,
  };
}

/// Ván Sinh tồn. Dùng lại bàn đấu và các nút của trận thường, thêm máy chỉ
/// huy, lượt chọn thẻ sau mỗi đợt và màn tổng kết.
class SiegePlay extends PlayScreen {
  SiegePlay({
    super.key,
    required super.campaign,
    required this.run,
    super.clock,
  }) : super(
         scenario: run.scenario,
         level: SiegeRun.levelAt(run.wave),
         loadout: run.loadout,
       );
  final SiegeRun run;

  @override
  State<PlayScreen> createState() => SiegePlayState();
}

class SiegePlayState extends PlayScreenState {
  static const _patience = 8000000;

  SiegeRun get run => (widget as SiegePlay).run;
  Siege get _book => widget.campaign.progress.siege;
  SiegeGame get siege => game as SiegeGame;
  bool get auto => _book.auto;
  late SiegeCommander _commander;
  SiegePay? pay;
  int _wait = _patience, _zone = -1;

  @override
  void initState() {
    super.initState();
    if (!run.choosing) _open();
    _run();
  }

  @override
  Game _create() => run.open(widget.campaign.progress, effects: true);

  /// Tranh của cả khu, để sang đợt mới không phải nạp lại.
  @override
  Set<String> _sheets() {
    _zone = run.zone;
    final first = _zone * SiegeRun.every + 1;
    final mobs = {
      for (var w = first; w < first + SiegeRun.every; w++)
        for (final s in run.spawns(w)) s.type,
    };
    if (mobs.contains(RobotType.nest)) mobs.add(RobotType.larva);
    if (mobs.contains(RobotType.larva)) {
      mobs.addAll([RobotType.soldier, RobotType.heavy]);
    }
    return {
      ...sheetsFor(game),
      for (final m in mobs) 'mob_${m.name}',
      BossKind.at(run.zone).sheet,
    };
  }

  @override
  void _reset() {
    super._reset();
    speed = 2;
    _commander = SiegeCommander(siege);
  }

  /// Vào đợt của [run]. Đây cũng là chỗ lưu để lần sau chơi tiếp.
  void _open() {
    game = _create();
    if (run.zone != _zone) ZArt.focus(this, _sheets());
    _fx = BoardFx();
    _units = _intro = _ending = 0;
    _met = false;
    _clear();
    _commander = SiegeCommander(siege);
    if (auto) {
      _commander.think();
      game.start();
    } else if (run.wave > 1) {
      siege.breathe();
    }
    _keep();
  }

  void _keep() {
    _book.run = run.toJson();
    unawaited(_store(upload: false));
  }

  Future<void> _store({required bool upload}) async {
    try {
      await widget.campaign.save(upload: upload);
      if (mounted && _storageError) setState(() => _storageError = false);
    } catch (_) {
      if (mounted) setState(() => _storageError = true);
    }
  }

  @override
  Future<void> _save() => _store(upload: true);

  @override
  bool get _done => pay != null;

  @override
  void _run() {
    paused = false;
    if (_ticker.isActive || _done) return;
    if (!run.choosing && !auto && game.phase == Phase.prepare) return;
    _last = Duration.zero;
    _ticker.start();
  }

  @override
  void advance(int micros) {
    if (paused || _linger(micros) || _done) return;
    if (run.choosing) {
      _wait -= micros;
      if (_wait <= 0) {
        choose(run.suggested);
      } else {
        setState(() {});
      }
      return;
    }
    if (_greet(micros)) return;
    if (auto) {
      final before = game.phase;
      _commander.think();
      if (!game.fighting && !game.over) game.start();
      _onPhaseChange(before);
      if (game.over) {
        setState(() {});
        return;
      }
    }
    super.advance(micros);
  }

  @override
  void _onPhaseChange(Phase before) {
    if (before == game.phase) return;
    if (!auto || game.over) _clear();
    if (!game.over) return;
    _units = 0;
    widget.campaign.progress.tally(_now, {
      Quest.purge: _felled,
      if (game.phase == Phase.won) ...{
        Quest.hold: 1,
        Quest.slay: game.mother != null ? 1 : 0,
      },
    });
    if (game.phase == Phase.won) {
      if (game.mother != null) {
        widget.campaign.progress.felled(game.bossKind);
        _celebrate();
      }
      run.close(siege);
      _wait = _patience;
      _keep();
    } else {
      run.lose(siege);
      _finish();
    }
  }

  void _finish() {
    _ticker.stop();
    pay = widget.campaign.progress.finishSiege(cleared: run.cleared, now: _now);
    paused = false;
    unawaited(_save());
  }

  void choose(SiegeCard card) => setState(() {
    run.pick(card);
    _open();
    _run();
  });

  void _command() => setState(() {
    _book.auto = !auto;
    _commander = SiegeCommander(siege);
    _clear();
    unawaited(_store(upload: false));
    _run();
  });

  @override
  void _touch(Offset point, Size size, {bool hold = false}) {
    if (!auto) super._touch(point, size, hold: hold);
  }

  Zone get _place => Zone.of(chapterOf(game.level));

  @override
  (String, String?) _title() => game.phase == Phase.rest
      ? super._title()
      : (
          'Đợt ${_ending > 0 ? run.cleared : run.wave}',
          game.fighting
              ? (game.mother != null ? game.bossKind.label : _place.label)
              : null,
        );

  @override
  Widget _back() => SizedBox(
    width: 38,
    child: SteelPlate(
      radius: 14,
      colors: auto ? PlayScreenState._teal : GcColors.steel,
      child: IconButton(
        key: const Key('commander'),
        tooltip: auto ? 'Tắt máy chỉ huy' : 'Bật máy chỉ huy',
        padding: EdgeInsets.zero,
        onPressed: _command,
        icon: Icon(
          Icons.smart_toy_rounded,
          color: auto ? Colors.white : GcColors.textMuted,
        ),
      ),
    ),
  );

  @override
  Widget _controls() {
    if (!auto) return super._controls();
    final owned = {for (final c in run.cards) c};
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 46,
        child: owned.isEmpty
            ? _fit(
                const Text(
                  'Máy chỉ huy tự xây và tự đánh. Bạn chỉ cần chọn thẻ.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              )
            : ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: owned.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) => _chip(owned.elementAt(i)),
              ),
      ),
    );
  }

  Widget _chip(SiegeCard c) {
    final n = run.count(c);
    return Tooltip(
      message: '${c.label} · ${c.detail}',
      child: SteelPlate(
        colors: c.rarity.fill,
        outline: c.rarity.color,
        radius: 12,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(c.icon, size: 22, color: c.rarity.color),
              if (n > 1)
                Text(
                  ' ×$n',
                  style: gcNumbers.copyWith(fontWeight: FontWeight.w800),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget _content() => _done
      ? _summary()
      : paused
      ? _covered(_paused())
      : run.choosing && _ending == 0
      ? _covered(_deal())
      : _play();

  @override
  Widget _paused() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'Đang tạm dừng',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => setState(_run),
        child: const Text('Chơi tiếp'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text('Nghỉ, lần sau vào lại từ đợt ${run.wave}'),
      ),
      TextButton(
        onPressed: () => setState(_finish),
        child: const Text('Kết thúc ván, nhận thưởng'),
      ),
    ],
  );

  Widget _deal() {
    final fresh = SiegeRun.bossAt(run.cleared);
    return LayoutBuilder(
      builder: (context, box) {
        // Chữ to hoặc màn hẹp thì xếp thẻ thành hàng dọc cho đủ chỗ đọc.
        final tall =
            box.maxWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.2;
        final offer = run.offer;
        final seconds = (_wait / 1000000).ceil();
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                fresh
                    ? 'Đã hạ ${BossKind.at(SiegeRun.zoneAt(run.cleared)).label}'
                    : 'Hết đợt ${run.cleared}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  shadows: lifted,
                ),
              ),
              Text(
                fresh
                    ? 'Hết đợt ${run.cleared} · Khu tiếp: ${Zone.of(chapterOf(SiegeRun.levelAt(run.wave))).label}'
                    : _book.best > run.cleared
                    ? 'Kỷ lục của bạn: ${_book.best} đợt'
                    : 'Tường thép còn ${(run.wall / 10).ceil()}%',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: GcColors.energy,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Chọn một thẻ',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (tall)
                for (final c in offer)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _offer(c, tall: true),
                  )
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, c) in offer.indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: _offer(c, tall: false)),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              SizedBox(
                width: 180,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: (_wait / _patience).clamp(0, 1),
                    backgroundColor: GcColors.edge,
                    color: GcColors.energy,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Không chọn thì $seconds giây nữa máy chọn giúp',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _offer(SiegeCard c, {required bool tall}) {
    final color = c.rarity.color;
    final owned = run.count(c);
    final rarity = Text(
      owned > 0 ? '${c.rarity.label} · đã có $owned' : c.rarity.label,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
    );
    final label = Text(
      c.label,
      textAlign: tall ? TextAlign.start : TextAlign.center,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    );
    final detail = Text(
      c.detail,
      textAlign: tall ? TextAlign.start : TextAlign.center,
      style: const TextStyle(fontSize: 13),
    );
    final icon = Container(
      width: tall ? 48 : 76,
      height: tall ? 48 : 76,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: .5), color.withValues(alpha: .08)],
        ),
        border: Border.all(color: color, width: 2),
      ),
      child: Icon(c.icon, size: tall ? 28 : 44, color: Colors.white),
    );
    return SteelTap(
      key: Key('siege-${c.name}'),
      onTap: () => choose(c),
      colors: c.rarity.fill,
      outline: color,
      radius: 16,
      padding: EdgeInsets.symmetric(horizontal: tall ? 12 : 8, vertical: 10),
      child: tall
          ? Row(
              children: [
                icon,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [rarity, label, detail],
                  ),
                ),
              ],
            )
          : Column(
              children: [
                _fit(rarity),
                const SizedBox(height: 10),
                icon,
                const SizedBox(height: 10),
                label,
                const SizedBox(height: 6),
                detail,
              ],
            ),
    );
  }

  Widget _summary() {
    final pay = this.pay!;
    final counts = {for (final c in run.cards) c: run.count(c)};
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResultHeader(
                  won: pay.record,
                  title: run.cleared == 0
                      ? 'Vỡ tường ở đợt 1'
                      : 'Qua ${run.cleared} đợt',
                  still: widget.campaign.progress.reduced,
                  place: 'Sinh tồn · Kỷ lục ${_book.best} đợt',
                  badge: const ArtIcon(
                    'queen_0',
                    size: 128,
                    plain: GcColors.mutation,
                  ),
                  rewards: [
                    (
                      icon: Icons.memory,
                      text: 'linh kiện',
                      label: pay.full ? '' : 'Một phần ba thưởng',
                      color: GcColors.energy,
                      count: pay.parts,
                    ),
                    if (pay.record)
                      (
                        icon: Icons.emoji_events_rounded,
                        text: 'Kỷ lục mới',
                        label: '',
                        color: GcColors.core,
                        count: null,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SteelPlate(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Đã hạ ${run.kills} quái và ${run.bosses} trùm'),
                      if (counts.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final e in counts.entries)
                              Tag(
                                e.value > 1
                                    ? '${e.key.label} ×${e.value}'
                                    : e.key.label,
                                e.key.rarity.color,
                                icon: e.key.icon,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Nâng tháp và tường ở căn cứ để trụ lâu hơn.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  dailyAllowance(pay.left),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GcColors.textMuted),
                ),
                if (_storageError)
                  TextButton(
                    onPressed: _save,
                    child: const Text('Không lưu được · Thử lại'),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
          child: Row(
            children: [
              Expanded(
                child: MainButton(
                  'Xong',
                  colors: GcColors.steel,
                  onTap: () => Navigator.pop(context, false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: MainButton(
                  'Chơi lại',
                  icon: Icons.play_arrow_rounded,
                  onTap: () => Navigator.pop(context, true),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
