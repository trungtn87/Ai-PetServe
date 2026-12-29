part of 'play_screen.dart';

/// Máy chỉ huy đánh lại một bài đã thắng để kiếm linh kiện. Người chơi chỉ
/// xem, đổi tốc độ, tạm dừng hoặc bỏ ván.
class DeputyPlay extends PlayScreen {
  DeputyPlay({
    super.key,
    required super.campaign,
    required super.scenario,
    required super.level,
    required this.plan,
    super.clock,
  }) : super(loadout: plan.kit);

  /// Cách đánh đã thử và thắng, nên trận trên màn cũng thắng y như vậy.
  final BattlePlan plan;

  @override
  State<PlayScreen> createState() => DeputyPlayState();
}

class DeputyPlayState extends PlayScreenState {
  late SiegeCommander _commander;
  DeputyPay? pay;

  @override
  bool get _extendable => false;

  @override
  void initState() {
    super.initState();
    _commander.think();
    game.start();
    _run();
  }

  @override
  Game _create() => Deputy(
    widget.campaign.progress,
    widget.scenario,
    widget.level,
  ).open((widget as DeputyPlay).plan, effects: true);

  @override
  void _reset() {
    super._reset();
    speed = 2;
    _commander = Deputy.command(game, (widget as DeputyPlay).plan);
  }

  /// Nghĩ trước mỗi nhịp, đúng như lúc đánh thử.
  @override
  void _step() {
    _commander.think();
    super._step();
  }

  /// Mệnh lệnh giữa trận cũng do máy chọn, không hỏi người chơi.
  @override
  void _onPhaseChange(Phase before) {
    if (game.phase == Phase.choice) {
      _commander.think();
    } else {
      super._onPhaseChange(before);
    }
  }

  @override
  void _settle() {
    final p = widget.campaign.progress;
    pay = p.finishDeputy(
      level: widget.level,
      killsReward: game.partsFromKills,
      waves: game.durations.length,
      won: game.phase == Phase.won,
      missionGood: game.mission?.good == true,
      now: _now,
    );
    p.tally(_now, {
      Quest.win: game.phase == Phase.won ? 1 : 0,
      Quest.sweep: _felled,
      Quest.deputy: 1,
    });
  }

  @override
  void _touch(Offset point, Size size, {bool hold = false}) {}

  @override
  Widget _back() => const SizedBox(
    width: 38,
    child: SteelPlate(
      radius: 14,
      colors: PlayScreenState._teal,
      child: Center(child: Icon(Icons.smart_toy_rounded, color: Colors.white)),
    ),
  );

  @override
  Widget _controls() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: SizedBox(
      height: 46,
      child: _fit(
        const Text(
          'Máy chỉ huy đang đánh giúp bạn',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    ),
  );

  @override
  Widget _afterBattle() {
    final pay = this.pay!, won = game.phase == Phase.won;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResultHeader(
                  won: won,
                  title: won ? 'Máy đã thắng giúp' : 'Máy thua trận này',
                  still: widget.campaign.progress.reduced,
                  place:
                      'Chương ${chapterOf(widget.level)} · Bài ${stageOf(widget.level)}',
                  badge: const Icon(
                    Icons.smart_toy_rounded,
                    size: 104,
                    color: GcColors.core,
                  ),
                  rewards: [
                    (
                      icon: Icons.memory,
                      text: 'linh kiện',
                      label: pay.full ? '' : 'Một phần ba thưởng',
                      color: GcColors.energy,
                      count: pay.parts,
                    ),
                  ],
                ),
                if (game.objective case final m?)
                  _missionResult(m, won, pay.missionBonus),
                CommandResult(widget.campaign.progress, _xpBefore, _save),
                if (game.bossActs)
                  Text('Chặn được ${game.mother?.blocked ?? 0}/2 đòn lớn'),
                const SizedBox(height: 14),
                const Text(
                  'Trận đánh giúp không tính sao.',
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
                  'Đánh giúp nữa',
                  icon: Icons.replay_rounded,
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
