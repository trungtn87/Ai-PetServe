import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/game.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'art.dart';
import 'board_painter.dart';
import 'palette.dart';
import 'pieces.dart';
import 'play_screen.dart';
import 'steel.dart';
import 'zones.dart';

/// Sảnh của chế độ Sinh tồn: kỷ lục, đội sẽ ra trận và máy chỉ huy.
class SiegeScreen extends StatefulWidget {
  const SiegeScreen({super.key, required this.campaign, this.seed, this.clock});
  final Campaign campaign;

  /// Cố định cho test. Bình thường mỗi ván một seed mới.
  final int? seed;
  final DateTime Function()? clock;

  @override
  State<SiegeScreen> createState() => _SiegeScreenState();
}

class _SiegeScreenState extends State<SiegeScreen> {
  Progress get p => widget.campaign.progress;
  Siege get book => p.siege;
  late SiegeRun? run = SiegeRun.read(book.run);
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _focus();
  }

  Zone get zone => Zone.of(chapterOf(SiegeRun.levelAt(run?.wave ?? 1)));

  void _focus() => ZArt.focus(this, {
    zone.board,
    'mob_queen',
    for (final t in SiegeRun.team(p).towers)
      if (towerTier(p.level(t)) > 0) 'tower_${t.name}',
    if (SiegeRun.team(p).fusion case final f?) 'fusion_${f.name}',
  });

  @override
  void dispose() {
    ZArt.release(this);
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await widget.campaign.save();
      if (mounted) setState(() => _error = false);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _play() async {
    var again = true;
    while (again && mounted) {
      final next =
          run ??
          SiegeRun.fresh(p, widget.seed ?? math.Random().nextInt(0x7fffffff));
      again =
          await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => SiegePlay(
                campaign: widget.campaign,
                run: next,
                clock: widget.clock,
              ),
            ),
          ) ??
          false;
      if (!mounted) return;
      setState(() => run = SiegeRun.read(book.run));
    }
    _focus();
  }

  /// Chốt ván đang dở để bắt đầu ván mới, vẫn nhận thưởng các đợt đã qua.
  void _close() {
    final pay = p.finishSiege(
      cleared: run!.cleared,
      now: (widget.clock ?? DateTime.now)(),
    );
    setState(() => run = null);
    _focus();
    unawaited(_save());
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('+${pay.parts} linh kiện')));
  }

  @override
  Widget build(BuildContext context) {
    final team = run?.loadout ?? SiegeRun.team(p);
    return Theme(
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
                  TopBar(
                    title: 'Sinh tồn',
                    parts: p.parts,
                    onBack: () => Navigator.maybePop(context),
                  ),
                  if (_error)
                    TextButton(
                      onPressed: _save,
                      child: const Text('Không lưu được · Thử lại'),
                    ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                      child: _body(team),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
                    child: _buttons(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(Loadout team) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Showcase(
        board: zone.board,
        frame: 'queen_0',
        glow: const Color(0x99b45aff),
      ),
      const SizedBox(height: 8),
      Text(
        book.best == 0 ? 'Bạn trụ được mấy đợt?' : 'Kỷ lục ${book.best} đợt',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
      ),
      if (run case final r?)
        Text(
          'Ván đang dở: đợt ${r.wave}, tường còn ${(r.wall / 10).ceil()}%',
          textAlign: TextAlign.center,
          style: const TextStyle(color: GcColors.core),
        )
      else
        const Text(
          'Hết mỗi đợt chọn một thẻ. Cứ 5 đợt gặp Nữ chúa rồi sang khu mới. '
          'Thua khi vỡ tường.',
          textAlign: TextAlign.center,
          style: TextStyle(color: GcColors.textMuted),
        ),
      const SizedBox(height: 10),
      SteelPlate(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Đội mạnh nhất của bạn',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in team.towers)
                  Tooltip(
                    message: '${t.label} cấp ${p.level(t)}',
                    child: TowerIcon(
                      t,
                      size: 52,
                      tier: towerTier(p.level(t)),
                      apex: p.apex[t],
                    ),
                  ),
                if (team.fusion case final f?)
                  Tooltip(
                    message: f.label,
                    child: TowerIcon(f.base, size: 52, fusion: f),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      SteelTap(
        key: const Key('siege-auto'),
        selected: book.auto,
        onTap: () {
          setState(() => book.auto = !book.auto);
          unawaited(_save());
        },
        child: Row(
          children: [
            Icon(
              Icons.smart_toy_rounded,
              color: book.auto ? GcColors.core : GcColors.textMuted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.auto ? 'Máy chỉ huy: bật' : 'Máy chỉ huy: tắt',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    book.auto
                        ? 'Tự xây, nâng tháp và dùng kỹ năng'
                        : 'Bạn tự xếp tháp như trận thường',
                    style: const TextStyle(
                      fontSize: 13,
                      color: GcColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              book.auto ? Icons.toggle_on : Icons.toggle_off,
              size: 40,
              color: book.auto ? GcColors.core : GcColors.textMuted,
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Text(
        dailyAllowance(book.left((widget.clock ?? DateTime.now)())),
        textAlign: TextAlign.center,
        style: const TextStyle(color: GcColors.energy),
      ),
    ],
  );

  Widget _buttons() {
    final r = run;
    if (r == null) {
      return MainButton(
        'Vào trận',
        icon: Icons.play_arrow_rounded,
        onTap: _play,
      );
    }
    return Row(
      children: [
        Expanded(
          child: MainButton('Chốt ván', colors: GcColors.steel, onTap: _close),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: MainButton(
            'Chơi tiếp đợt ${r.wave}',
            icon: Icons.play_arrow_rounded,
            onTap: _play,
          ),
        ),
      ],
    );
  }
}
