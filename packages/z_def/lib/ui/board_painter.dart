import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/command.dart';
import '../core/evolution.dart';
import '../core/game.dart';
import '../core/pilot.dart' show Rig;
import '../core/progress.dart';
import 'art.dart';
import 'board_fx.dart';
import 'boss_look.dart';
import 'evolution_view.dart';
import 'fx_kit.dart';
import 'mech_painter.dart' show RigLook;
import 'palette.dart';
import 'zones.dart';

part 'board_effects.dart';
part 'board_mech.dart';
part 'board_core.dart';
part 'board_machine.dart';
part 'board_acts.dart';
part 'board_boss.dart';
part 'board_lean.dart';
part 'board_turret.dart';
part 'board_yard.dart';
part 'board_missions.dart';
part 'board_shots.dart';

/// Tất cả tọa độ chạm và vẽ dùng chung hình chữ nhật 7 × 14. Tranh sàn và
/// quái được tràn ra ngoài hình này, nơi đặt bảng tự cắt mép.
class BoardPainter extends CustomPainter {
  BoardPainter(
    this.game,
    this.selected,
    this.preview,
    this.textStyle, {
    this.fusion,
    this.fx,
    this.rangePreview,
    this.dragging,
    this.hover,
    this.finger,
  }) : super(
         repaint: fx == null
             ? ZArt.current
             : Listenable.merge([ZArt.current, fx.pace]),
       );

  final Fusion? fusion;
  final Game game;
  final int? selected;
  final TowerType preview;
  final TextStyle textStyle;
  final BoardFx? fx;
  final Tower? dragging, hover, rangePreview;
  final Offset? finger;
  late double _width, _height;

  // Tấm sàn vẽ cho khung 412 × 748, lưới bắt đầu ở (24, 54), ô 52 × 49,6.
  static const sheet = Size(412, 748);
  static const grid = Rect.fromLTWH(24, 54, 52.0 * columns, 49.6 * wallRow);

  ZArt? get _art => ZArt.current.value;
  late final zone = Zone.forGame(game);
  late final _tinted = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = zone.tint.a == 0
        ? null
        : ColorFilter.mode(zone.tint, BlendMode.srcATop);

  // Nhịp cho hiệu ứng nền; đứng yên khi Owner bật giảm nhấp nháy.
  int get _calm => game.progress.reduced ? 0 : game.tick;

  // Nhịp của các vụ nổ, chạy tiếp một lúc sau khi trận ngã ngũ.
  double get _now => _time + (fx?.after ?? 0);

  double get _part => fx?.pace.value ?? 1;

  // Thời điểm đang vẽ, chậm hơn luật chưa tới một nhịp.
  double get _time => game.tick - 1 + _part;

  /// Chỗ đang vẽ của [who], nằm giữa nhịp trước và nhịp này.
  Offset _glide(Object who, Offset now, double w, double h) {
    final from = _part == 1 ? null : fx?.was[who];
    if (from == null) return now;
    final before = Offset(from.dx * w, from.dy * h);
    // Nhảy quá một ô là chui đất, bị ném hoặc sang đường khác.
    if ((before - now).distanceSquared > w * w) return now;
    return Offset.lerp(before, now, _part)!;
  }

  late FxKit _kit;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / columns, h = size.height / wallRow;
    _width = w;
    _height = h;
    final cell = math.min(w, h);
    _kit = FxKit(_art, cell);
    Offset center(int c, int r) => Offset((c - .5) * w, (r - .5) * h);
    _floor(canvas, size, w, h);
    _map(canvas, w, h, cell);
    if (game is AreaGame) {
      canvas.drawLine(
        Offset(0, 7 * h),
        Offset(size.width, 7 * h),
        Paint()
          ..color = GcColors.energy
          ..strokeWidth = 2,
      );
    }
    _splats(canvas, w, h, cell);
    _zones(canvas, w, h, cell);
    _lamps(canvas, w, h, cell);
    if (game.machine case final machine?) _machine(canvas, machine, w, h);
    final slot = selected;
    if (slot != null) {
      final tower =
          rangePreview ??
          game.at(slot) ??
          game.preview(slot, preview, fusion: fusion);
      _range(canvas, size, tower, w, h);
    }
    _fires(canvas, w, h, cell);
    _jars(canvas, w, h, cell);
    // Ô tháp cạnh rãnh nằm trên sàn nên quái đi đè lên được.
    for (final c in game.positions) {
      if (slotRow(c) == wallRow - 1 || slotRow(c) == wallRow) continue;
      final p = center(slotColumn(c), slotRow(c));
      _art?.draw(
        canvas,
        'pad_0',
        p - Offset(0, cell * .12),
        cell * 1.5,
        paint: _tinted,
      );
      if (game.at(c) == null && c != slot) _empty(canvas, p, cell);
    }

    final robots = [...game.robots]..sort((a, b) => a.y.compareTo(b.y));
    final boss = game.bossActs ? game.mother : null;
    // Trùm to nên vẽ trước, để thấy và chạm được quái nhỏ quanh nó.
    final giant = game.mother?.core;
    if (giant != null && robots.remove(giant)) robots.insert(0, giant);
    final spots = {for (final r in robots) r.id: _movingCenter(r, size)};
    _mechFire(canvas, w, h, cell);
    for (final r in robots) {
      if (r.prone) continue;
      if (r.herd != null) _herdGround(canvas, spots, r, cell);
      if (!r.airborne) _shadow(canvas, spots[r.id]!, r, cell);
    }
    _bodies(canvas, w, h, cell);
    _fallenBody(canvas, size, cell);
    for (final r in robots) {
      if (r.role == null) _robot(canvas, cell, spots[r.id]!, r);
    }
    if (game.machine case final m? when m.kind == ZoneMachine.press) {
      _pressPlate(canvas, m, w, h);
    }
    _dogs(canvas, w, h, cell);
    final crowd = game.machine != null && robots.length >= 80
        ? _CrowdEffects()
        : null;
    for (final r in robots) {
      if (r.role == null) _status(canvas, cell, spots[r.id]!, r, crowd);
    }
    crowd?.paint(canvas, cell);
    if (slot != null) {
      final focus = game.at(slot)?.focus;
      final p = focus == null ? null : spots[focus];
      if (p != null) _aim(canvas, p, cell);
    }
    _breach(canvas, w, h, cell);
    _deaths(canvas, size, w, h, cell);
    _fallenBlast(canvas, size, cell);

    for (final e in game.shots) {
      _attack(
        canvas,
        cell,
        e,
        center(slotColumn(e.from), slotRow(e.from)) + _nozzle(e.from, cell),
        Offset((e.x - .5) * w, e.y.clamp(.35, _reach) * h),
      );
    }
    _clouds(canvas, w, h, cell);
    _strike(canvas, size, w, h, cell);
    _weather(canvas, size, cell);

    if (boss != null &&
        !game.progress.reduced &&
        game.tick - boss.attackAt < 15) {
      canvas.save();
      canvas.translate(3 * math.sin(game.tick * 2), 0);
      _gates(canvas, size, w, h);
      canvas.restore();
    } else {
      _gates(canvas, size, w, h);
    }
    final core = center(4, wallRow);
    if (_art?.draw(
          canvas,
          'core_${_calm ~/ 5 % 6}',
          core - Offset(0, cell * .2),
          cell * 1.4,
        ) !=
        true) {
      canvas.drawPath(
        _polygon(core, cell * .41, 6, math.pi / 2),
        Paint()..color = GcColors.core,
      );
      _text(canvas, 'Z', core, cell * .44, GcColors.background, bold: true);
    }
    for (final c in game.positions) {
      final p = center(slotColumn(c), slotRow(c));
      final t = game.at(c);
      if (t != null) {
        _placed(canvas, p, cell, t);
        if (t.webUntil > game.tick) {
          final thread = Path();
          for (int i = 0; i < 8; i++) {
            final a = math.pi * i / 4;
            thread
              ..moveTo(p.dx, p.dy)
              ..relativeLineTo(
                math.cos(a) * cell * .56,
                math.sin(a) * cell * .56,
              );
          }
          for (final d in [.24, .42]) {
            thread.addOval(Rect.fromCircle(center: p, radius: cell * d));
          }
          canvas.drawPath(
            thread,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4
              ..color = const Color(0xd5eaf7ff),
          );
        }
        if (c == slot) _corners(canvas, p, w, h, GcColors.energy);
        continue;
      }
      if (c == slot) {
        _tower(
          canvas,
          p,
          cell,
          game.preview(c, preview, fusion: fusion),
          ghost: true,
        );
        _corners(canvas, p, w, h, GcColors.text);
      } else if (slotRow(c) >= wallRow - 1) {
        _empty(canvas, p, cell);
      }
    }
    if (game.towers.any((t) => t.type == TowerType.ice && t.module != null)) {
      for (final r in robots) {
        final m = r.slowed ? r.chilling?.module : null;
        if (m == null || r.chilling!.type != TowerType.ice) continue;
        canvas.drawCircle(
          spots[r.id]! - Offset(0, cell * .5),
          cell * .065,
          Paint()..color = Color(m.color).withValues(alpha: .8),
        );
      }
    }
    _coreFlashes(canvas, w, h, cell);
    _mech(canvas, w, h, cell);
    // Vẽ dấu sau đạn và hiệu ứng để không bị che ở ×2.
    final icons = <IconData, TextPainter>{};
    for (final r in robots) {
      if (r.mutation case final m?) {
        _mutation(canvas, spots[r.id]!, cell, m, icons);
      }
    }
    for (final icon in icons.values) {
      icon.dispose();
    }
    _bossMoves(canvas, w, h, cell);
    _numbers(canvas, size, cell);
    _skill(canvas, size, cell);
    _combo(canvas, size);
    if (game.mission case final m?) _missionArt(canvas, m, size, cell);
    if (chapterOf(game.level) >= 12 &&
        !(game is AreaGame && (game as AreaGame).run.area.region == 1)) {
      final weather = game.scenario.weather;
      _badge(canvas, size, weather.icon, weather.label, right: true);
    }
    if (game.layout case final m when m != MapLayout.straight) {
      _badge(canvas, size, mapIcon(m), m.label);
    }
    if (boss != null) {
      _acts(canvas, size, boss, _movingCenter(boss.core, size), cell);
    }
    if (game.mission case final m?) _missionBar(canvas, m, size);
    if (dragging case final add?) {
      if (game is! AreaGame) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = const Color(0x95041320),
        );
      }
      for (final keep in game.towers) {
        if (!game.canFuse(keep, add)) continue;
        final p = center(keep.column, slotRow(keep.slot));
        final color = keep == hover ? GcColors.energy : const Color(0xff68fff0);
        _glow(canvas, p, cell * .85, color, keep == hover ? 1 : .5);
        _placed(canvas, p, cell, keep);
        _corners(canvas, p, w, h, color);
      }
      final p = finger! - Offset(0, cell * 1.32);
      _glow(canvas, p, cell, GcColors.energy, .7);
      _tower(canvas, p, cell * 1.18, add);
    }
  }

  // Quái dừng sát mép trên của tường thép, không đứng đè lên tường.
  static const _reach = 12.3;

  static Offset robotCenter(Robot r, Size size, [int? tick]) {
    final spread = r.type == RobotType.swarm ? ((r.id % 3) - 1) * .21 : 0;
    // Quái rẽ quanh khối thép trượt sang cột mới trong nửa giây.
    final age = tick == null ? hz : tick - r.shiftTick;
    final column = age >= 0 && age < hz ~/ 2
        ? r.shiftFrom + (r.column - r.shiftFrom) * age / (hz ~/ 2)
        : r.x;
    // Quái cùng đường đi so le để không chồng khít lên nhau.
    final sway = r.path == null || r.type == RobotType.swarm
        ? 0.0
        : ((r.id * 7) % 5 - 2) * .05;
    // Quái đầu đàn rộng hơn đường đi nên né vào trong hai mép bàn.
    final spot = column + spread + sway;
    return Offset(
      ((r.leader ? spot.clamp(1.8, columns - .8) : spot) - .5) *
          size.width /
          columns,
      r.y.clamp(r is BossPart ? .9 : .35, r is BossPart ? 12.0 : _reach) *
          size.height /
          wallRow,
    );
  }

  void _floor(Canvas canvas, Size size, double w, double h) {
    final art = _art;
    var board = art?.picture(zone.board);
    // Sàn của khu hỏng thì dùng sàn nhà máy.
    if (art != null && board == null && art.failed(zone.board)) {
      board = art.picture(Zone.factory.board);
    }
    if (board != null) {
      final kx = size.width / grid.width, ky = size.height / grid.height;
      canvas.drawImageRect(
        board,
        Offset.zero & Size(board.width.toDouble(), board.height.toDouble()),
        Rect.fromLTWH(
          -grid.left * kx,
          -grid.top * ky,
          sheet.width * kx,
          sheet.height * ky,
        ),
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0x5107162a),
      );
      return;
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = GcColors.floor);
    final line = Paint()
      ..color = GcColors.deck
      ..strokeWidth = 1.5;
    for (var c = 0; c <= columns; c++) {
      canvas.drawLine(Offset(c * w, 0), Offset(c * w, size.height), line);
    }
    for (var r = 0; r <= wallRow; r++) {
      canvas.drawLine(Offset(0, r * h), Offset(size.width, r * h), line);
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 13 * h, size.width, h),
      Paint()..color = GcColors.deck,
    );
  }

  void _range(Canvas canvas, Size size, Tower tower, double w, double h) {
    final color = GcColors.tower(tower.type);
    if (game case final AreaGame g) {
      for (final c in g.coverage(tower)) {
        final rect = Rect.fromLTWH((c.column - 1) * w, (c.row - 1) * h, w, h);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(4)),
          Paint()..color = GcColors.core.withValues(alpha: .5),
        );
      }
    }
    final area = Rect.fromLTRB(
      math.max(0, (tower.left - 1) * w),
      (tower.top - 1) * h,
      math.min(size.width, tower.right * w),
      tower.bottom * h,
    );
    final shape = RRect.fromRectAndRadius(
      area.deflate(1.5),
      const Radius.circular(8),
    );
    canvas.drawRRect(shape, Paint()..color = color.withValues(alpha: .16));
    canvas.drawRRect(
      shape,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  void _shadow(Canvas canvas, Offset c, Robot r, double cell) {
    if (r.submerged || _art == null) return;
    if (r is BossPart && !r.core && r.kind != BossKind.queen) return;
    final k = r is BossPart
        ? (r.core ? 2.5 : .8)
        : switch (r.type) {
            RobotType.heavy => r.leader ? 2.3 : 1.25,
            RobotType.swarm => .42,
            RobotType.runner || RobotType.larva => .62,
            _ => .85,
          };
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(cell * .05, cell * .26 * k),
        width: cell * k,
        height: cell * .42 * k,
      ),
      Paint()..color = const Color(0x55080c14),
    );
  }

  // Bề rộng ô vẽ của từng loài, tính theo ô bàn cờ.
  static double _span(Robot r) => r is BossPart
      ? (r.kind != BossKind.queen
            ? (r.core ? 5.25 : 1.2)
            : r.core
            ? 5.0
            : 1.45)
      : switch (r.type) {
          // Quái đầu đàn to gấp đôi.
          RobotType.heavy => r.leader ? 4.06 : 2.03,
          RobotType.soldier => 1.54,
          RobotType.runner => 1.3,
          RobotType.swarm => .82,
          RobotType.engineer => 1.4,
          RobotType.larva => 1.2,
          RobotType.flying || RobotType.moth => 1.5,
          RobotType.breaker || RobotType.shielder => 1.55,
          RobotType.worm => 1.6,
          RobotType.digger || RobotType.nest => 1.45,
        };

  String _skin(Robot r) => switch (r.herd) {
    Herd.crab when r.iceBlock == 0 => 'crabx',
    Herd.chain when r.secondLink => 'chainb',
    final h? => h.name,
    null => r.type.name,
  };

  void _herdGround(
    Canvas canvas,
    Map<int, Offset> spots,
    Robot r,
    double cell,
  ) {
    final c = spots[r.id]!;
    if (r.herd == Herd.bomb) {
      canvas.drawCircle(
        c,
        cell * (game.progress.reduced ? .55 : .6 + .05 * math.sin(_calm * .22)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xbaff743c),
      );
    }
    if (r.herd == Herd.slug && !game.progress.reduced) {
      canvas.drawOval(
        Rect.fromCenter(
          center: c - Offset(0, cell * .62),
          width: cell * .62,
          height: cell * 1.85,
        ),
        Paint()..color = const Color(0x559bff62),
      );
    }
    if (r.partner case final other? when r.secondLink) {
      final b = spots[other.id];
      if (b != null) {
        final chain = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = cell * .085
          ..color = const Color(0xff503323);
        canvas.drawLine(c, b, chain);
        canvas.drawLine(
          c,
          b,
          chain
            ..strokeWidth = cell * .045
            ..color = const Color(0xffffcf73),
        );
      }
    }
  }

  String _frame(Robot r) {
    if (r is BossPart) {
      return '${r.submerged ? 'digsub' : 'pod'}_${(_calm + r.id * 3) ~/ 5 % 8}';
    }
    final name = r.leader
        ? zone.chiefFrame
        : r.submerged
        ? 'digsub'
        : r.type == RobotType.worm && !r.head
        ? 'wormb'
        : _skin(r);
    // Bước chân đi theo quãng đường nên quái chậm thì chân cũng chậm.
    final still = r.frozen > 0 || r.bound > 0;
    final phase = still
        ? r.id
        : r.airborne || r.type == RobotType.nest || r.y >= _reach
        ? game.tick ~/ 3 + r.id
        : (r.y * 14).floor() + r.id;
    return '${name}_${phase % 8}';
  }

  // Một nhịp đánh: lấy đà, chồm tới, bật lại, rồi nghỉ.
  static const _swing = 24;
  static int? _swingFrame(int t) => switch (t) {
    < 5 => 0,
    < 10 => 1,
    < 14 => 2,
    < 18 => 3,
    _ => null,
  };

  bool _atWall(Robot r) =>
      r is! BossPart && !r.airborne && !r.submerged && r.y >= _reach;

  /// Khung động tác riêng, null khi quái chỉ đang đi.
  String? _action(Robot r) {
    final fx = this.fx;
    int? step(int? at, int length) {
      final age = at == null ? -1 : game.tick - at;
      return age < 0 || age >= length ? null : age * 4 ~/ length;
    }

    if (r is BossPart) return null;
    if (r.type == RobotType.digger) {
      final up = step(fx?.emerged[r.id], BoardFx.digTicks);
      if (up != null) return 'digger_e$up';
      final down = step(fx?.dived[r.id], BoardFx.digTicks);
      if (down != null) return 'digger_e${3 - down}';
      return null;
    }
    if (r.frozen > 0 || r.bound > 0) return null;
    if (r.type == RobotType.engineer && r.supportClock < 10) {
      return 'engineer_a${r.supportClock * 4 ~/ 10}';
    }
    if (!_atWall(r)) return null;
    final i = _swingFrame((game.tick + r.id * 7) % _swing);
    if (i == null) return null;
    return '${r.leader ? zone.chiefFrame : _skin(r)}_a$i';
  }

  void _robot(Canvas canvas, double cell, Offset c, Robot r) {
    final lift = r.airborne ? cell * .2 : 0.0;
    if (r.airborne) {
      canvas.drawOval(
        Rect.fromCenter(
          center: c + Offset(cell * .05, cell * .42),
          width: cell * .55,
          height: cell * .22,
        ),
        Paint()..color = const Color(0x55080c14),
      );
    }
    if (r.leader) {
      final pulse = game.progress.reduced
          ? .5
          : .5 + .5 * math.sin(_calm * .18);
      _glow(
        canvas,
        c + Offset(0, cell * .5),
        cell * 1.5,
        GcColors.enemy,
        .35 + .3 * pulse,
      );
    }
    if (r.shield > 0 && !(r is BossPart && r.submerged)) {
      _film(canvas, c - Offset(0, lift), cell * _span(r) / 1.5);
    }
    final hit = r.flashUntil > game.tick;
    // Trùm ăn đòn liên tục nên chỉ hắt sáng nhẹ, để còn thấy mặt và vết nứt.
    final core = r is BossPart && r.core;
    final tint = hit
        ? Color(core ? 0x2effffff : 0xa6ffffff)
        : r.frozen > 0
        ? Color(core ? 0x6695e8ff : 0x9995e8ff)
        : r.slowed
        ? const Color(0x5c7fdcff)
        : r.burnTicks > 0
        ? const Color(0x33ff6a1c)
        : null;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (tint != null) {
      paint.colorFilter = ColorFilter.mode(tint, BlendMode.srcATop);
    }
    // Ló dần ra khỏi cổng thay vì hiện đột ngột.
    if (r.y < .5 && !r.submerged) {
      paint.color = Color.fromRGBO(0, 0, 0, (.35 + r.y * 1.3).clamp(0, 1));
    }
    if (r.hiddenGhost) paint.color = const Color(0x59ffffff);
    if (r.prone) {
      final at = c + Offset(0, cell * .2);
      if (_art?.draw(
            canvas,
            'shroom_0',
            at,
            cell * _span(r) * .48,
            paint: paint,
          ) !=
          true) {
        _plainRobot(canvas, at, cell * .48, r, tint);
      }
      return;
    }
    final bump = hit && !game.progress.reduced ? .95 : 1.0;
    // Chân quái đầu đàn đứng đúng ô, thân cao lên phía trên.
    var p = c - Offset(0, r.leader ? cell * .45 : lift);
    if (r.type == RobotType.breaker && r.y > 8.5 && r.y < _reach) {
      _dust(canvas, p, cell, r);
    }
    final art = _art;
    if (r is BossPart &&
        !r.submerged &&
        (r.core || r.kind != BossKind.queen || game.mad)) {
      if (r.core) _boss(canvas, p, cell, r, paint, tint);
      return;
    }
    final tilt = _tilt(r);
    if (tilt != 0) {
      final foot = c + Offset(0, cell * .35);
      canvas
        ..save()
        ..translate(foot.dx, foot.dy)
        ..rotate(tilt)
        ..translate(-foot.dx, -foot.dy);
    }
    final action = _action(r);
    final hatch = switch (fx?.hatched[r.id]) {
      final at? when game.tick - at < BoardFx.hatchTicks =>
        (game.tick - at) / BoardFx.hatchTicks,
      _ => null,
    };
    final width =
        cell * _span(r) * bump * (hatch == null ? 1 : .6 + .4 * hatch);
    final acted =
        action != null &&
        art?.draw(canvas, action, p, width, paint: paint) == true;
    if (!acted) {
      // Loài không có tranh đánh riêng thì chồm nhẹ vào tường.
      if (_atWall(r) && r.frozen == 0 && r.bound == 0) {
        final i = _swingFrame((game.tick + r.id * 7) % _swing);
        p += Offset(0, cell * const [-.04, -.1, .14, .06][i ?? 0]);
      }
      if ((hatch == null || hatch > .4) &&
          art?.draw(canvas, _frame(r), p, width, paint: paint) != true) {
        _plainRobot(canvas, p, cell, r, tint);
      }
    }
    if (tilt != 0) canvas.restore();
    if (hatch != null) {
      art?.draw(canvas, 'hatch_h${(hatch * 4).floor()}', p, cell * 1.5);
    }
    if (!acted && r.type == RobotType.engineer && r is! BossPart) {
      final t = game.progress.reduced ? .6 : (game.tick % 40) / 40;
      canvas.drawOval(
        Rect.fromCenter(
          center: c + Offset(0, cell * .1),
          width: cell * (.6 + t * 1.2),
          height: cell * (.4 + t * .8),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = GcColors.core.withValues(alpha: (1 - t) * .8),
      );
    }
    if (r.type == RobotType.moth && r.pollenAt + hz > game.tick) {
      for (var i = 0; i < 6; i++) {
        final d = Offset.fromDirection(i * 1.05, cell * (.35 + .05 * (i % 3)));
        _glow(canvas, p + d, cell * .16, GcColors.mutation, .8);
      }
    }
  }

  /// Màng nhầy là vòng quanh chân và vành mảnh sau lưng, vẽ trước con quái để
  /// không che nó. Trận đông thì màng vẫn thấy mà quái không chìm trong khối.
  void _film(Canvas canvas, Offset p, double size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = GcColors.pulse;
    canvas.drawOval(
      Rect.fromCenter(
        center: p + Offset(0, size * .38),
        width: size * .95,
        height: size * .36,
      ),
      line,
    );
    canvas.drawArc(
      Rect.fromCenter(center: p, width: size, height: size * 1.1),
      -2.9,
      2.66,
      false,
      line
        ..strokeWidth = 1.5
        ..color = GcColors.pulse.withValues(alpha: .55),
    );
  }

  /// Bụi sau lưng quái húc tường khi nó lao nước rút.
  void _dust(Canvas canvas, Offset c, double cell, Robot r) {
    if (game.progress.reduced || r.frozen > 0 || r.bound > 0) return;
    for (var i = 0; i < 4; i++) {
      final t = ((game.tick + i * 5 + r.id * 3) % 20) / 20;
      canvas.drawOval(
        Rect.fromCenter(
          center:
              c +
              Offset(
                (i.isEven ? -1 : 1) * cell * (.18 + .1 * (i ~/ 2)),
                -cell * (.3 + .75 * t),
              ),
          width: cell * (.16 + .3 * t),
          height: cell * (.1 + .18 * t),
        ),
        Paint()
          ..color = const Color(0xffcfc6b4).withValues(alpha: (1 - t) * .55),
      );
    }
  }

  /// Hình thay thế khi thiếu tranh: khối tròn màu loài, có mắt.
  void _plainRobot(Canvas canvas, Offset c, double cell, Robot r, Color? tint) {
    final radius = cell * _span(r) * .22;
    final color = r is BossPart
        ? (r.core ? const Color(0xffb0386e) : const Color(0xfff0b050))
        : GcColors.robot(r.type);
    canvas.drawCircle(c, radius + 2, Paint()..color = GcColors.edge);
    canvas.drawCircle(
      c,
      radius,
      Paint()..color = r.submerged ? GcColors.deck : color,
    );
    if (tint != null) canvas.drawCircle(c, radius, Paint()..color = tint);
    for (final d in [-1.0, 1.0]) {
      canvas.drawCircle(
        c + Offset(d * radius * .4, radius * .2),
        radius * .2,
        Paint()..color = GcColors.edge,
      );
    }
  }

  void _status(
    Canvas canvas,
    double cell,
    Offset c,
    Robot r,
    _CrowdEffects? crowd,
  ) {
    if (r.prone) return;
    if (r.herd == Herd.crab && r.iceBlock > 0) {
      canvas.drawRect(
        Rect.fromLTWH(
          c.dx - cell * .35,
          c.dy - cell * .64,
          cell * .7 * r.iceBlock / (800 * r.maxHp),
          cell * .06,
        ),
        Paint()..color = const Color(0xff79eaff),
      );
    }
    final boss = r is BossPart;
    if (boss && r.submerged) return;
    final k = _span(r) / 1.5;
    final p = c - Offset(0, r.airborne ? cell * .2 : 0);
    if (r.frozen > 0) {
      for (final (i, d) in const [
        Offset(-.3, .22),
        Offset(.02, .32),
        Offset(.32, .2),
      ].indexed) {
        final base = p + d * cell * k;
        final tall = cell * (i == 1 ? .34 : .26) * k;
        final ice = crowd?.ice ?? Path();
        ice
          ..moveTo(base.dx - tall * .35, base.dy)
          ..lineTo(base.dx, base.dy - tall)
          ..lineTo(base.dx + tall * .35, base.dy)
          ..lineTo(base.dx, base.dy + tall * .2)
          ..close();
        if (crowd == null) {
          canvas.drawPath(ice, Paint()..color = const Color(0xd9dff8ff));
        }
      }
    } else if (r.slowed) {
      // Thân đã nhuộm xanh nên một bông tuyết là đủ.
      _flake(canvas, p + Offset(-.3, .22) * cell * k, cell * .11);
    }
    if (r.burnTicks > 0) {
      for (final (i, x) in const [-.2, .12].indexed) {
        final sway = math.sin(_calm * .5 + i * 2) * .03;
        _flame(canvas, p + Offset(x + sway, .3) * cell * k, cell * .3);
      }
    }
    // Quái bị chó máy giữ đã có con chó bên cạnh, không quấn cáp.
    if (r.bound > 0 && !game.dogs.any((d) => d.held.contains(r))) {
      if (crowd == null) {
        _wrap(canvas, p, cell * k);
      } else {
        crowd.wrap(p, cell * k);
      }
    }
    if (r.markTicks > 0) {
      _marked(
        canvas,
        p,
        cell * (.42 * k + .14),
        r.marker!.sight > r.mark ? .5 : 1,
      );
    }
    for (var i = 0; i < r.poison.length; i++) {
      final dot =
          p + Offset((i - (r.poison.length - 1) / 2) * .13, .46 * k) * cell;
      canvas.drawCircle(dot, .07 * cell, Paint()..color = GcColors.edge);
      canvas.drawCircle(
        dot,
        .05 * cell,
        Paint()..color = const Color(0xffc060ff),
      );
    }
    if (r.leader) {
      // Tên và thanh máu riêng, không trôi khỏi mép trên và hai bên bàn.
      final width = cell * 2.4;
      final spot = Offset(
        p.dx.clamp(width / 2 + 6, cell * columns - width / 2 - 6),
        math.max(p.dy - cell * 1.75, cell * 1.65),
      );
      _bar(canvas, spot, width, 9, r.hp / r.maxHp, GcColors.enemy);
      _text(
        canvas,
        zone.chief,
        spot - Offset(0, cell * .36),
        cell * .42,
        GcColors.energy,
        bold: true,
        outline: true,
      );
      return;
    }
    if (boss && r.core && game.bossActs) return;
    if (boss || r.hp < r.maxHp && _showsHealth(r)) {
      final width = cell * (boss ? (r.core ? 1.7 : .8) : .5 + .16 * k);
      final top = p.dy - cell * (boss && r.core ? 1.6 : .62 * k + .04);
      _bar(
        canvas,
        Offset(p.dx, top),
        width,
        boss && r.core ? 7 : 5,
        r.hp / r.maxHp,
        boss ? GcColors.enemy : null,
      );
    }
  }

  void _bar(
    Canvas canvas,
    Offset c,
    double width,
    double height,
    double ratio, [
    Color? color,
  ]) {
    final back = Rect.fromCenter(center: c, width: width, height: height);
    final round = Radius.circular(height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(back.inflate(1.5), round),
      Paint()..color = GcColors.edge,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          back.left,
          back.top,
          math.max(height, width * ratio.clamp(0, 1)),
          height,
        ),
        round,
      ),
      Paint()
        ..color =
            color ??
            (ratio > .5 ? const Color(0xff7be04a) : const Color(0xffffb02e)),
    );
  }

  void _aim(Canvas canvas, Offset p, double cell) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = GcColors.energy;
    canvas.drawCircle(p, cell * .5, paint);
    for (var i = 0; i < 4; i++) {
      final d = Offset.fromDirection(i * math.pi / 2);
      canvas.drawLine(p + d * cell * .42, p + d * cell * .62, paint);
    }
  }

  void _mutation(
    Canvas canvas,
    Offset robot,
    double cell,
    Mutation m,
    Map<IconData, TextPainter> icons,
  ) {
    final center = robot + Offset(cell * .34, cell * .16);
    canvas.drawCircle(
      center,
      cell * .19,
      Paint()..color = const Color(0xff7623cc),
    );
    canvas.drawCircle(
      center,
      cell * .19,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = GcColors.mutation,
    );
    final glyph = icons[m.icon] ??= TextPainter(
      text: TextSpan(
        text: String.fromCharCode(m.icon.codePoint),
        style: TextStyle(
          fontFamily: m.icon.fontFamily,
          fontSize: cell * .28,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(canvas, center - Offset(glyph.width / 2, glyph.height / 2));
  }

  void _empty(Canvas canvas, Offset p, double cell) {
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: p - Offset(0, cell * .04),
        width: cell * .7,
        height: cell * .64,
      ),
      Radius.circular(cell * .16),
    );
    canvas.drawRRect(box, Paint()..color = const Color(0x73101720));
    final dash = Paint()
      ..color = const Color(0xd9ffffff)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final metric in (Path()..addRRect(box)).computeMetrics()) {
      const pieces = 14;
      for (var i = 0; i < pieces; i++) {
        final from = metric.length * i / pieces;
        canvas.drawPath(
          metric.extractPath(from, from + metric.length / pieces * .55),
          dash,
        );
      }
    }
    final plus = Paint()
      ..color = Colors.white
      ..strokeWidth = cell * .075
      ..strokeCap = StrokeCap.round;
    final c = box.center;
    for (final d in [Offset(cell * .13, 0), Offset(0, cell * .13)]) {
      canvas.drawLine(c - d, c + d, plus);
    }
  }

  void _corners(Canvas canvas, Offset p, double w, double h, Color color) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = color;
    for (final sx in [-1.0, 1.0]) {
      for (final sy in [-1.0, 1.0]) {
        final corner = p + Offset(sx * (w / 2 - 2), sy * (h / 2 - 2));
        canvas.drawPath(
          Path()
            ..moveTo(corner.dx - sx * w * .22, corner.dy)
            ..lineTo(corner.dx, corner.dy)
            ..lineTo(corner.dx, corner.dy - sy * h * .22),
          paint,
        );
      }
    }
  }

  void _placed(Canvas canvas, Offset p, double cell, Tower t) {
    final age = game.tick - t.firedAt;
    final recoil = game.progress.reduced ? 0.0 : math.max(0.0, 1 - age / 4);
    if (t.surged) _halo(canvas, p, cell);
    if (t.absorbed case final other?) {
      final color = GcColors.tower(other);
      if (t.fusion == null) {
        canvas.drawCircle(
          p - Offset(0, cell * .12),
          cell * .53,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = color,
        );
      }
      final fade = 1 - (game.tick - t.mergedAt) / hz;
      if (fade > 0 && !game.progress.reduced) {
        final from = Offset(
          (slotColumn(t.mergedFrom) - .5) * _width,
          (slotRow(t.mergedFrom) - .5) * _height,
        );
        canvas.drawLine(
          from,
          p,
          Paint()
            ..color = color.withValues(alpha: fade)
            ..strokeWidth = 6 * fade
            ..strokeCap = StrokeCap.round,
        );
        _glow(canvas, p, cell * 1.3, color, fade);
      }
    }
    if (t.core case final core?) _coreRing(canvas, p, cell, core);
    if (game.canSurge(t)) _offer(canvas, p, cell);
    _tower(
      canvas,
      p + Offset(0, cell * (.03 * recoil - (t.surged ? .14 : 0))),
      cell * (t.surged ? 1.4 : 1),
      t,
      ghost: t.offline > 0,
      firing: age >= 0 && age < 6,
      yaw: _yaw(t.slot),
      kick: recoil,
      lean: _bend(t.slot),
      flip: fx?.right.contains(t.slot) ?? false,
      press: 1 - .13 * recoil,
    );
    if (recoil > 0 &&
        t.type != TowerType.swamp &&
        t.type != TowerType.jar &&
        t.type != TowerType.kennel) {
      _glow(
        canvas,
        p +
            (_yaw(t.slot) == null
                ? Offset(_bend(t.slot) * cell * .75, -cell * .78)
                : _nozzle(t.slot, cell)),
        cell * .38,
        Color.lerp(GcColors.tower(t.type), Colors.white, .5)!,
        recoil,
      );
    }
    if (t.venom > 0) {
      canvas.drawOval(
        Rect.fromCenter(center: p, width: cell, height: cell * .8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = GcColors.mutation,
      );
    }
    for (var i = 0; i < t.battleLevel; i++) {
      final x = (i - (t.battleLevel - 1) / 2) * cell * .2;
      final tip = p + Offset(x, cell * .3);
      final chevron = Path()
        ..moveTo(tip.dx - cell * .08, tip.dy + cell * .08)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(tip.dx + cell * .08, tip.dy + cell * .08);
      for (final (width, color) in [
        (cell * .12, GcColors.edge),
        (cell * .06, GcColors.energy),
      ]) {
        canvas.drawPath(
          chevron,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = width
            ..color = color,
        );
      }
    }
    if (t.comboUntil > game.tick) {
      final badge = p - Offset(cell * .34, cell * .4);
      canvas.drawCircle(badge, cell * .19, Paint()..color = GcColors.edge);
      for (final sign in [-1, 1]) {
        canvas.drawCircle(
          badge + Offset(sign * cell * .055, 0),
          cell * .083,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = GcColors.core,
        );
      }
    }
    if (t.core case final core?) _coreMark(canvas, p, cell, core);
    if (t.module case final m?) {
      final dot = p + Offset(cell * .36, -cell * .3);
      canvas.drawCircle(dot, cell * .11, Paint()..color = GcColors.edge);
      canvas.drawCircle(dot, cell * .08, Paint()..color = Color(m.color));
    }
    if (t.boost > 0 || t.cooldown > 0) {
      final active = t.boost > 0;
      canvas.drawArc(
        Rect.fromCenter(
          center: p + Offset(0, cell * .04),
          width: cell * .98,
          height: cell * .84,
        ),
        -math.pi / 2,
        2 *
            math.pi *
            (active ? t.boost / (6 * hz) : 1 - t.cooldown / (20 * hz)),
        false,
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..color = active ? GcColors.energy : GcColors.textMuted,
      );
    }
    if (t.offline > 0) {
      _text(
        canvas,
        '${(t.offline / hz).ceil()}',
        p - Offset(0, cell * .1),
        cell * .46,
        GcColors.text,
        bold: true,
      );
    }
  }

  /// Hào quang của Siêu tháp.
  void _halo(Canvas canvas, Offset p, double cell) {
    final turn = game.progress.reduced ? 0.0 : _calm * .04;
    final c = p - Offset(0, cell * .2);
    _glow(canvas, c, cell * 1.15, GcColors.energy, .75);
    final ray = Paint()..color = GcColors.energy.withValues(alpha: .4);
    for (var i = 0; i < 8; i++) {
      final a = turn + i * math.pi / 4;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy)
          ..lineTo(
            c.dx + math.cos(a - .12) * cell * 1.05,
            c.dy + math.sin(a - .12) * cell * 1.05,
          )
          ..lineTo(
            c.dx + math.cos(a + .12) * cell * 1.05,
            c.dy + math.sin(a + .12) * cell * 1.05,
          )
          ..close(),
        ray,
      );
    }
  }

  /// Mũi tên vàng trên tháp có thể lên Siêu tháp ngay lúc này.
  void _offer(Canvas canvas, Offset p, double cell) {
    final bob = game.progress.reduced ? 0.0 : math.sin(_calm * .25) * .07;
    final tip = p - Offset(0, cell * (1.12 + bob));
    final arrow = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(tip.dx + cell * .22, tip.dy + cell * .24)
      ..lineTo(tip.dx + cell * .09, tip.dy + cell * .24)
      ..lineTo(tip.dx + cell * .09, tip.dy + cell * .42)
      ..lineTo(tip.dx - cell * .09, tip.dy + cell * .42)
      ..lineTo(tip.dx - cell * .09, tip.dy + cell * .24)
      ..lineTo(tip.dx - cell * .22, tip.dy + cell * .24)
      ..close();
    canvas.drawPath(
      arrow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = cell * .08
        ..color = GcColors.edge,
    );
    canvas.drawPath(arrow, Paint()..color = GcColors.energy);
  }

  void _tower(
    Canvas canvas,
    Offset c,
    double cell,
    Tower tower, {
    bool ghost = false,
    bool firing = false,
    double? yaw,
    double kick = 0,
    double lean = 0,
    double press = 1,
    bool flip = false,
  }) => drawTower(
    canvas,
    c,
    cell,
    tower.type,
    coating: game.progress.command.paint(tower.type),
    tier: tower.appearance,
    fusion: tower.fusion,
    apex: tower.apex,
    ghost: ghost,
    firing: firing,
    yaw: yaw,
    kick: kick,
    lean: lean,
    press: press,
    flip: flip,
    empty: game.dogs.any((d) => d.home == tower),
    frame: _calm ~/ 5 + tower.slot,
  );

  void _badge(
    Canvas canvas,
    Size size,
    IconData icon,
    String label, {
    bool right = false,
  }) {
    // Vào đợt vài giây thì chỉ còn biểu tượng, nhường chỗ cho quái.
    final short = game.fighting && game.waveTick > 4 * hz;
    final painter = TextPainter(
      text: TextSpan(
        children: [
          TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(
              fontFamily: icon.fontFamily,
              fontSize: 14,
              color: right ? GcColors.core : GcColors.energy,
            ),
          ),
          TextSpan(
            text: short ? '' : ' $label',
            style: textStyle.copyWith(
              fontSize: 12,
              color: GcColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final p = Offset(right ? size.width - painter.width - 6 : 6, 7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (p & painter.size).inflate(4),
        const Radius.circular(8),
      ),
      Paint()..color = const Color(0xd9141a22),
    );
    painter.paint(canvas, p);
    painter.dispose();
  }

  void _text(
    Canvas canvas,
    String text,
    Offset center,
    double size,
    Color color, {
    bool bold = false,
    bool outline = false,
    double opacity = 1,
  }) {
    final dark = GcColors.edge.withValues(alpha: opacity);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: textStyle
            .merge(gcNumbers)
            .copyWith(
              fontSize: size,
              color: color.withValues(alpha: color.a * opacity),
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              shadows: outline
                  ? [
                      for (final d in const [
                        Offset(-1.6, 0),
                        Offset(1.6, 0),
                        Offset(0, -1.6),
                        Offset(0, 1.9),
                      ])
                        Shadow(color: dark, offset: d),
                    ]
                  : null,
            ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(BoardPainter oldDelegate) => true;
}

final _filters = {
  for (final p in TowerPaint.values) p: ColorFilter.matrix(p.matrix),
};

/// Một tháp ở tâm ô [c]. Dùng chung cho bàn chơi, thẻ và cây tiến hóa. Chỉ bàn
/// chơi truyền [yaw], hướng nòng, để vẽ bệ và đầu súng rời.
void drawTower(
  Canvas canvas,
  Offset c,
  double cell,
  TowerType type, {
  TowerPaint? coating,
  int tier = 0,
  Fusion? fusion,
  Apex? apex,
  bool ghost = false,
  bool firing = false,
  bool empty = false,
  int frame = 0,
  double? yaw,
  double kick = 0,
  double lean = 0,
  double press = 1,
  bool flip = false,
}) {
  final art = ZArt.current.value;
  // Tháp ghép và tháp từ cấp 4 có tranh riêng. Chưa nạp hoặc hỏng thì dùng
  // tranh tháp gốc kèm vòng sáng.
  final own = fusion != null
      ? 'f_${fusion.name}'
      : tier > 0
      ? '${type.name}$tier'
      : null;
  final drawn = own != null && art != null && art.ready('${own}_0');
  final color = GcColors.tower(type);
  final second = fusion == null ? null : GcColors.tower(fusion.other);
  final alpha = ghost ? .5 : 1.0;
  final base = Rect.fromCenter(
    center: c + Offset(0, cell * .1),
    width: cell * 1.02,
    height: cell * .72,
  );
  if (!drawn && (tier > 0 || second != null)) {
    // Vòng sáng dày dần theo cấp; tháp ghép có nửa vòng màu hệ thứ hai.
    final glow = second ?? color;
    canvas.drawOval(
      base.inflate(cell * .05),
      Paint()..color = glow.withValues(alpha: (.16 + .08 * tier) * alpha),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * (.035 + .02 * tier)
      ..color = color.withValues(alpha: alpha);
    canvas.drawArc(base, 0, -math.pi, false, ring);
    ring.color = glow.withValues(alpha: alpha);
    canvas.drawArc(base, 0, math.pi, false, ring);
  }
  final paint = Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(0, 0, 0, alpha);
  if (coating != null) paint.colorFilter = _filters[coating];
  final name =
      '${drawn ? own : type.name}_${empty
          ? 'e0'
          : firing
          ? 's0'
          : frame % 6}';
  final center = c - Offset(0, cell * .27);
  final turned =
      yaw != null &&
      art != null &&
      Turret.draw(
        canvas,
        art,
        c,
        cell,
        type,
        yaw: yaw,
        paint: paint,
        tier: tier,
        fusion: fusion,
        kick: kick,
      );
  if (flip && !turned) {
    canvas
      ..save()
      ..translate(center.dx * 2, 0)
      ..scale(-1, 1);
  }
  final painted =
      turned ||
      art != null &&
          (lean.abs() < .01 && press == 1
              ? art.draw(canvas, name, center, cell * 1.54, paint: paint)
              : art.leaning(
                  canvas,
                  name,
                  center,
                  cell * 1.54,
                  lean: flip ? -lean : lean,
                  press: press,
                  paint: paint,
                ));
  if (flip && !turned) canvas.restore();
  if (!painted) {
    // Hình thay thế: bệ thép với vòng màu của hệ và nòng ngắn.
    canvas.drawOval(
      base,
      Paint()..color = GcColors.edge.withValues(alpha: alpha),
    );
    canvas.drawOval(
      base.deflate(cell * .08),
      Paint()..color = color.withValues(alpha: alpha),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: c - Offset(0, cell * .2),
          width: cell * .26,
          height: cell * .55,
        ),
        Radius.circular(cell * .1),
      ),
      Paint()..color = GcColors.stone.withValues(alpha: alpha),
    );
  }
  if (second != null) {
    final gem = c + Offset(-cell * .36, -cell * .3);
    canvas.drawCircle(gem, cell * .12, Paint()..color = GcColors.edge);
    canvas.drawCircle(gem, cell * .085, Paint()..color = second);
  }
  if (apex != null && fusion == null) {
    _apexMark(canvas, c, cell, apex);
    return;
  }
  for (var i = 0; i < tier; i++) {
    final star = c + Offset((i - (tier - 1) / 2) * cell * .17, cell * .42);
    canvas.drawCircle(star, cell * .084, Paint()..color = GcColors.edge);
    canvas.drawCircle(star, cell * .051, Paint()..color = GcColors.energy);
  }
}

/// Hai nhánh cấp 10 dùng chung tranh, khác nhau ở dấu trên bệ: tam giác cho
/// nhánh đầu, hình thoi cho nhánh sau.
void _apexMark(Canvas canvas, Offset c, double cell, Apex apex) {
  final first = Apex.of(apex.owner).first == apex;
  final p = c + Offset(0, cell * .4);
  Path mark(double r) =>
      _polygon(p, r, first ? 3 : 4, first ? -math.pi / 2 : 0);
  canvas.drawPath(mark(cell * .15), Paint()..color = GcColors.edge);
  canvas.drawPath(mark(cell * .095), Paint()..color = GcColors.text);
}

class TowerIcon extends StatelessWidget {
  const TowerIcon(
    this.type, {
    super.key,
    this.size = 42,
    this.coating,
    this.tier = 0,
    this.fusion,
    this.apex,
  });
  final Fusion? fusion;
  final Apex? apex;
  final TowerType type;
  final TowerPaint? coating;
  final int tier;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _TowerPainter(type, tier, fusion, apex, coating),
  );
}

class _TowerPainter extends CustomPainter {
  _TowerPainter(this.type, this.tier, this.fusion, this.apex, this.coating)
    : super(repaint: ZArt.current);
  final Apex? apex;
  final Fusion? fusion;
  final TowerPaint? coating;
  final int tier;
  final TowerType type;

  // Tranh cao hơn ô nên thu lại cho vừa khung thẻ.
  @override
  void paint(Canvas canvas, Size size) => drawTower(
    canvas,
    size.center(Offset(0, size.height * .16)),
    size.shortestSide * .74,
    type,
    coating: coating,
    tier: tier,
    fusion: fusion,
    apex: apex,
  );

  @override
  bool shouldRepaint(_TowerPainter oldDelegate) =>
      oldDelegate.coating != coating ||
      oldDelegate.fusion != fusion ||
      oldDelegate.apex != apex ||
      oldDelegate.type != type ||
      oldDelegate.tier != tier;
}

Path _polygon(Offset c, double r, int sides, double start) {
  final path = Path();
  for (var i = 0; i < sides; i++) {
    final a = start + i * 2 * math.pi / sides;
    final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  return path..close();
}
