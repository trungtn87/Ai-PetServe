import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/area_bot.dart';
import '../core/game.dart';
import '../core/progress.dart';
import '../core/storage.dart';

typedef AreaRater = Future<AreaMarks> Function(
  int seed,
  String snapshot,
  int region,
  bool boss,
);

/// Chỉ một hàng đợi cho cả bản đồ và trận. Kết quả đánh trước chưa mở
/// không được ghi vào tiến trình. Khi mở phải trùng cả hạt và đội.
class AreaSession extends ChangeNotifier {
  AreaSession(
    this.campaign, {
    this.rate = rateSnapshot,
    DateTime Function()? clock,
    int? seed,
  }) : now = clock ?? DateTime.now,
       _rng = Random(seed);
  final Campaign campaign;
  final AreaRater rate;
  final DateTime Function() now;
  final Random _rng;
  Progress get p => campaign.progress;
  AreaBook get book => p.areas;
  final failed = <int>{};
  final _warm = <int, AreaEntry>{};
  final _rated = <int, AreaMarks>{};
  int? _priority;
  bool _busy = false, _closed = false, writeFailed = false;

  int _seed(int id) => _warm[id]?.seed ?? _rng.nextInt(0x7fffffff);

  Future<void> save() async {
    try {
      await campaign.save();
      if (writeFailed && !_closed) {
        writeFailed = false;
        notifyListeners();
      }
    } on Object {
      if (!_closed) {
        writeFailed = true;
        notifyListeners();
      }
    }
  }

  SiegePay? open() {
    final legacy = p.siege.run != null;
    final pay = p.closeLegacy(now());
    final before = book.entries.length;
    book.enter(p, _seed);
    if (legacy || before != book.entries.length) unawaited(save());
    prioritize(book.newest);
    return pay;
  }

  void prioritize(int id) {
    _priority = id;
    unawaited(_drain());
  }

  void retry(int id) {
    failed.remove(id);
    notifyListeners();
    prioritize(id);
  }

  // Việc trong ngày và sổ trùm thay đổi ngay khi đánh. Chúng không
  // thay đổi sức đội nên không làm mất kết quả đánh thử.
  bool _sameTeam(String? a, String? b) {
    if (a == b) return true;
    if (a == null || b == null) return false;
    String team(String raw) => jsonEncode(
      (jsonDecode(raw) as Map)
        ..remove('command')
        ..remove('gifts')
        ..remove('bosses'),
    );
    return team(a) == team(b);
  }

  Future<void> _drain() async {
    if (_busy || _closed) return;
    _busy = true;
    try {
      while (!_closed) {
        final waiting = book.entries.values.where(
          (e) => e.pending != null && !failed.contains(e.id),
        );
        final e =
            waiting.where((e) => e.id == _priority).firstOrNull ??
            waiting.firstOrNull ??
            _warm.values
                .where(
                  (e) =>
                      !_rated.containsKey(e.id) &&
                      !book.entries.containsKey(e.id),
                )
                .firstOrNull;
        if (e == null) break;
        try {
          final marks = await rate(e.seed, e.pending!, e.region, e.boss);
          if (_closed) return;
          final opened = book.entries[e.id];
          if (opened == null) {
            if (_warm[e.id] == e) _rated[e.id] = marks;
          } else if (opened.seed == e.seed &&
              _sameTeam(opened.pending, e.pending)) {
            opened.complete(marks);
            notifyListeners();
            unawaited(save());
          }
        } on Object {
          if (_closed) return;
          _warm.remove(e.id);
          if (book.entries.containsKey(e.id)) {
            failed.add(e.id);
            notifyListeners();
          }
        }
      }
    } finally {
      _busy = false;
    }
  }

  bool change(int id) {
    if (!book.reroll(id, p, _rng.nextInt(0x7fffffff))) return false;
    unawaited(save());
    notifyListeners();
    prioritize(id);
    return true;
  }

  AreaRun start(int id) {
    final run = book.start(id, p);
    _warm.clear();
    _rated.clear();
    final team = p.encode(includeLevels: false);
    for (final next in adjacentAreas(id)) {
      if (!book.entries.containsKey(next)) {
        _warm[next] = AreaEntry(next, _seed(next), team);
      }
    }
    unawaited(save());
    unawaited(_drain());
    return run;
  }

  void checkPass(AreaRun run) {
    if (book.entries[book.current]!.passed) return;
    final added = book.pass(run, p, _seed);
    for (final id in added) {
      final entry = book.entries[id]!;
      final marks = _rated[id];
      if (marks != null && _sameTeam(_warm[id]?.pending, entry.pending)) {
        entry.complete(marks);
      }
    }
    notifyListeners();
    prioritize(book.newest);
  }

  // Tính phần mới kể cả khi quay về bản đồ rồi đánh lại đầu lượt.
  bool recordTurn(AreaGame turn) {
    final a = book.active!;
    final counted = a['kills'] as int? ?? 0;
    final dead = turn.mother?.core.hp == 0 && a['felled'] != true;
    if (dead) {
      p.felled(turn.bossKind);
      a['felled'] = true;
    }
    final won = turn.phase == Phase.won;
    if (turn.killed > counted || won) {
      p.tally(now(), {
        Quest.purge: turn.killed - counted,
        if (won) Quest.hold: turn.count,
      });
      a['kills'] = max(counted, turn.killed);
    }
    if (won) {
      a.remove('kills');
      a.remove('felled');
    }
    return dead;
  }

  void checkpoint(AreaRun run) {
    if (run.board.fighting) recordTurn(run.board);
    book.checkpoint(run);
    unawaited(save());
  }

  AreaPay? finish([AreaRun? run]) {
    if (book.active != null && run != null && run.board.fighting) {
      recordTurn(run.board);
    }
    final pay = book.settle(p, now(), run: run);
    if (pay != null) {
      _warm.clear();
      _rated.clear();
      unawaited(save());
      notifyListeners();
    }
    return pay;
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
