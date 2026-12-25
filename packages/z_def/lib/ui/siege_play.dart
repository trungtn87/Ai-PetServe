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

extension SetLook on CardSet {
  Color get color => switch (this) {
    CardSet.fire => const Color(0xffff8a4a),
    CardSet.sky => const Color(0xff78beff),
    CardSet.wall => const Color(0xff50dcb4),
    CardSet.supply => GcColors.energy,
  };
  IconData get icon => switch (this) {
    CardSet.fire => Icons.whatshot,
    CardSet.sky => Icons.thunderstorm,
    CardSet.wall => Icons.shield,
    CardSet.supply => Icons.inventory_2,
  };
}

/// Sáu vạch của một bộ thẻ, sáng dần theo số thẻ đã gom. [next] là vạch sẽ
/// thêm nếu chọn thẻ đang xem.
class SetPips extends StatelessWidget {
  const SetPips(this.set, this.have, {super.key, this.next = false});
  final CardSet set;
  final int have;
  final bool next;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${set.label} $have trên ${CardSet.steps.last} thẻ',
    child: Row(
      children: [
        for (var i = 0; i < CardSet.steps.last; i++)
          Expanded(
            child: Container(
              height: 6,
              margin: EdgeInsets.only(
                left: i == 0
                    ? 0
                    : i == CardSet.steps.first
                    ? 7
                    : 2,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                color: i < have
                    ? set.color
                    : next && i == have
                    ? Colors.white
                    : GcColors.edge,
              ),
            ),
          ),
      ],
    ),
  );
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
    SiegeCard.thunder => Icons.thunderstorm,
    SiegeCard.frostfall => Icons.severe_cold,
    SiegeCard.weld => Icons.construction,
    SiegeCard.cheap => Icons.battery_saver,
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
  }) : super(scenario: run.scenario, level: run.level, loadout: run.loadout);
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
  bool _detour = false;

  /// Đang chờ chọn thẻ hoặc chọn đường.
  bool get _asking => run.choosing || run.forking;

  @override
  bool get _extendable => false;

  @override
  void initState() {
    super.initState();
    if (!_asking) _open();
    _run();
  }

  @override
  Game _create() => run.open(widget.campaign.progress, effects: true);

  /// Tranh của cả khu, để sang đợt mới không phải nạp lại.
  @override
  Set<String> _sheets() {
    _zone = run.zone;
    _detour = run.risky;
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
      run.bossKind.sheet,
      // Ngã rẽ có hình của cả hai đường, nạp sẵn từ đợt trùm.
      if (SiegeRun.bossAt(run.wave) || run.forking)
        for (final z in [run.zone + 1, run.zone + 3]) BossKind.at(z).sheet,
      if (run.forking)
        for (final path in [run.safePath, run.riskPath]) ...{
          path.bossKind.sheet,
          _placeOf(path).board,
        },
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
    if (run.zone != _zone || run.risky != _detour) {
      ZArt.focus(this, _sheets());
    }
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
    if (!_asking && !auto && game.phase == Phase.prepare) return;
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
    if (run.forking) {
      _wait -= micros;
      if (_wait <= 0) {
        fork(risk: false);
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
    pay = widget.campaign.progress.finishSiege(
      cleared: run.cleared,
      start: run.start,
      extra: run.extra,
      now: _now,
    );
    paused = false;
    unawaited(_save());
  }

  void choose(SiegeCard card) => setState(() {
    run.pick(card);
    if (run.forking) {
      _wait = _patience;
      ZArt.focus(this, _sheets());
      _keep();
    } else {
      _open();
    }
    _run();
  });

  void fork({required bool risk}) => setState(() {
    run.go(risk: risk);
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

  Zone get _place => _placeOf(run);
  static Zone _placeOf(SiegeRun r) => Zone.of(chapterOf(r.level));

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
      : run.forking && _ending == 0
      ? _covered(_paths())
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
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                fresh
                    ? 'Đã hạ ${game.over ? game.bossKind.label : 'trùm'}'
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
                    ? 'Hết đợt ${run.cleared} · Chọn thẻ rồi chọn đường'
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
              const SizedBox(height: 12),
              ..._countdown('máy chọn giúp'),
              const SizedBox(height: 12),
              _sets(),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _countdown(String what) => [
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
      'Không chọn thì ${(_wait / 1000000).ceil()} giây nữa $what',
      textAlign: TextAlign.center,
    ),
  ];

  /// Bốn bộ thẻ của ván: đã gom mấy thẻ, được gì.
  Widget _sets() => SteelPlate(
    key: const Key('sets'),
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Column(
      children: [
        for (final s in CardSet.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(s.icon, size: 20, color: s.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${s.label} · ${run.have(s)} thẻ',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: run.tier(s) > 0 ? s.color : GcColors.textMuted,
                        ),
                      ),
                      for (final (i, text) in [s.first, s.second].indexed)
                        if (i <= run.tier(s))
                          Text(
                            i < run.tier(s)
                                ? text
                                : 'Đủ ${CardSet.steps[i]}: ${text.substring(0, 1).toLowerCase()}${text.substring(1)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: i < run.tier(s)
                                  ? GcColors.text
                                  : GcColors.textMuted,
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  /// Ngã rẽ sau khi hạ trùm.
  Widget _paths() => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
    child: Column(
      children: [
        const Text(
          'Chọn đường',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            shadows: lifted,
          ),
        ),
        Text(
          'Đợt ${run.wave} tới ${run.wave + SiegeRun.every - 1}',
          style: const TextStyle(
            color: GcColors.energy,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        _path(run.safePath),
        const SizedBox(height: 10),
        _path(run.riskPath),
        const SizedBox(height: 12),
        ..._countdown('đi đường quen'),
      ],
    ),
  );

  Widget _path(SiegeRun path) {
    final risk = path.risky, place = _placeOf(path), prize = run.prize;
    final color = risk ? GcColors.enemy : const Color(0xff78beff);
    final changes = path.mutations.map((m) => m.label);
    return SteelTap(
      key: Key(risk ? 'path-risk' : 'path-safe'),
      onTap: () => fork(risk: risk),
      outline: color,
      radius: 18,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: BossPortrait(path.bossKind, size: 84),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tag(risk ? 'Đường hiểm' : 'Đường quen', color),
                    const SizedBox(height: 2),
                    Text(
                      place.label,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text('Trùm: ${path.bossKind.label}'),
                    Text(
                      [
                        if (path.lanes case final l?) l.label,
                        path.weather.label,
                      ].join(' · '),
                      style: const TextStyle(
                        fontSize: 13,
                        color: GcColors.textMuted,
                      ),
                    ),
                    if (changes.isNotEmpty)
                      Text(
                        'Đột biến: ${changes.join(', ')}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: GcColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (risk) ...[
            const SizedBox(height: 8),
            SteelPlate(
              radius: 12,
              colors: prize.rarity.fill,
              outline: prize.rarity.color,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Icon(prize.icon, color: prize.rarity.color, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nhận ngay: ${prize.label}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${prize.detail} · ${prize.set.label}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Quái trâu hơn 25%, linh kiện của khu gấp rưỡi',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: GcColors.energy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Bộ của thẻ: thêm thẻ này thì tới đâu.
  Widget _setLine(SiegeCard c, {required bool tall}) {
    final s = c.set, n = run.have(s) + 1;
    final hit = CardSet.steps.contains(n);
    return Column(
      crossAxisAlignment: tall
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 8),
        SetPips(s, n - 1, next: true),
        const SizedBox(height: 4),
        Text(
          '${s.label} $n',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: s.color,
          ),
        ),
        if (hit)
          Text(
            'Đủ $n: ${n == CardSet.steps.first ? s.first : s.second}',
            textAlign: tall ? TextAlign.start : TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: GcColors.energy,
            ),
          ),
      ],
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
                    children: [rarity, label, detail, _setLine(c, tall: true)],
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
                Expanded(child: detail),
                _setLine(c, tall: false),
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
                  title: run.cleared < run.start
                      ? 'Vỡ tường ở đợt ${run.start}'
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
                    for (final (i, k) in pay.cores.toSet().indexed)
                      if (i < 4)
                        coreReward(
                          k,
                          count: pay.cores.where((e) => e == k).length,
                        ),
                  ],
                ),
                const SizedBox(height: 12),
                SteelPlate(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        run.start > 1
                            ? 'Vào từ đợt ${run.start} · Đã hạ ${run.kills} quái và ${run.bosses} trùm'
                            : 'Đã hạ ${run.kills} quái và ${run.bosses} trùm',
                      ),
                      if (CardSet.values.any((s) => run.tier(s) > 0)) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final s in CardSet.values)
                              if (run.tier(s) > 0)
                                Tag(
                                  '${s.label} ${run.have(s)}',
                                  s.color,
                                  icon: s.icon,
                                ),
                          ],
                        ),
                      ],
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
