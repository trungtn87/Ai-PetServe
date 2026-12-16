import 'package:moneyflow/store.dart';
import 'package:moneyflow/finance.dart';

import '../alarm/data/alarm_platform.dart';
import '../alarm/domain/countdown_tool.dart';
import '../memory/memory_repository.dart';
import '../memory/sqlite_memory_repository.dart';
import '../music/music_commands.dart';
import 'plan.dart';

class _Local {
  bool enabled = true;
  String? body;
}

/// Edits and execution compete for the identical serialized snapshot. A stale
/// chat window cannot confirm a newer draft, even with the same request ID.
class ActionSlot {
  ActionSlot(this.repo);
  final ChatMemoryRepository repo;
  static final _ram = Expando<_Local>();
  _Local get _local => _ram[repo] ??= _Local();
  Future<(bool, Plan?)> read() async {
    final r = repo;
    final (enabled, body) = r is SqliteMemoryRepository
        ? await r.actionSlot()
        : (_local.enabled, _local.body);
    if (body == null) return (enabled, null);
    final plan = Plan.decode(body);
    if (plan.expires <= DateTime.now().millisecondsSinceEpoch ||
        plan.session != (await repo.revision()).$1) {
      if (r is! SqliteMemoryRepository && _local.body == body) {
        _local.body = null;
      }
      return (enabled, null);
    }
    return (enabled, plan);
  }

  Future<void> enable(bool value) async {
    final r = repo;
    if (r is SqliteMemoryRepository) return r.enableActions(value);
    _local.enabled = value;
    if (!value) _local.body = null;
  }

  Future<bool> swap(Plan? before, Plan? after) async {
    final session = (before ?? after!).session;
    if (after != null) {
      if (after.expires <= DateTime.now().millisecondsSinceEpoch) return false;
      after.revision++;
    }
    final r = repo;
    if (r is SqliteMemoryRepository) {
      return r.exchangeActions(
        session,
        before?.encode(),
        after?.encode(),
        after?.expires,
      );
    }
    if ((await r.revision()).$1 != session ||
        !_local.enabled ||
        _local.body != before?.encode()) {
      return false;
    }
    _local.body = after?.encode();
    return true;
  }

  Future<bool> current(Plan p) async =>
      (await read()).$2?.encode() == p.encode();
}

class ActionRunner {
  ActionRunner(this.slot, {this.ledger, AlarmPlatform? platform})
    : platform = platform ?? AlarmPlatform.instance;
  final ActionSlot slot;
  final MoneyStore? ledger;
  final AlarmPlatform platform;

  Future<T> _money<T>(Future<T> Function(MoneyStore) fn) async {
    final db = ledger ?? MoneyStore.onDevice();
    try {
      return await fn(db);
    } finally {
      if (ledger == null) await db.close();
    }
  }

  Future<List<Json>> sources(StepDraft step) => _money(
    (db) => db.transaction(() async {
      final generation = await db.setting('z_restore_id') ?? '';
      final accounts = await db.accounts();
      return [
        for (final a in accounts)
          if (a['archived'] == 0 &&
              (step.kind == Kind.expense
                  ? AccountKind.values.byName(a['kind']).isFunding
                  : AccountKind.values.byName(a['kind']).isMoney))
            {
              'source': a['id'],
              'sourceLabel': "${a['book_name']} · ${a['name']}",
              'book': a['book_id'],
              'version': a['revision'],
              'generation': generation,
            },
      ];
    }),
  );

  Future<void> _write(StepDraft s, Plan p) async {
    final d = s.data;
    await _money((db) async {
      final ok = await db.transaction(() async {
        final a = (await db.rows(
          'SELECT * FROM accounts WHERE id=? AND archived=0 AND icon<>?',
          [d['source'], '__deleted__'],
        )).firstOrNull;
        if (a == null ||
            a['revision'] != d['version'] ||
            a['book_id'] != d['book'] ||
            (await db.setting('z_restore_id') ?? '') != d['generation']) {
          d.remove('source');
          d.remove('sourceLabel');
          return false;
        }
        if (!await slot.current(p)) throw StateError('session');
        if ((await db.rows('SELECT id FROM transactions WHERE id=?', [
          s.id,
        ])).isEmpty) {
          await db.record(
            s.kind == Kind.income ? Operation.income : Operation.expense,
            d['amount'],
            d['source'],
            id: s.id,
            category: d['category'],
            date: d['date'],
            note: s.label,
          );
        }
        return true;
      });
      if (!ok) {
        s.stage = Stage.retry;
        s.result = 'Sổ đã thay đổi. Chọn lại nguồn.';
        return;
      }
      if (!await _receipt(db, s)) throw StateError('receipt');
      s.stage = Stage.done;
      s.result = 'Đã ghi ${dong(d['amount'])} · ${d['sourceLabel']}';
      try {
        if (await db.setting('z_auto') != 'off') {
          await platform.invoke<void>('moneyChanged');
        }
      } catch (_) {
        s.result += ' · Mở MoneyFlow để kiểm tra sao lưu.';
      }
    });
  }

  Future<bool> _receipt(MoneyStore db, StepDraft s) async {
    final d = s.data;
    return (await db.rows(
      'SELECT id FROM transactions WHERE id=? AND operation=? AND source_id=? AND amount=? AND business_date=? AND revision=1 AND category=? AND note=?',
      [
        s.id,
        s.kind.name,
        d['source'],
        d['amount'],
        d['date'],
        d['category'],
        s.label,
      ],
    )).isNotEmpty;
  }

  Future<List<Json>> reminders() async => [
    for (final row in await platform.invoke<List>('listReminders') ?? [])
      Map<String, dynamic>.from(row),
  ];

  Future<void> _execute(StepDraft s, Plan p) async {
    final d = s.data;
    if (!await slot.current(p)) return;
    switch (s.kind) {
      case Kind.expense:
      case Kind.income:
        await _write(s, p);
        return;
      case Kind.remind:
        if (s.at!.timeZoneOffset.inMinutes != d['zone'] ||
            !s.at!.isAfter(DateTime.now())) {
          s.stage = Stage.retry;
          s.result = 'Giờ đã qua hoặc múi giờ đổi. Chọn lại giờ.';
          return;
        }
        final mode = await platform.invoke<String>('putReminder', {
          'id': s.id,
          'at': d['at'],
          'title': s.label,
        });
        if (mode == 'blocked' || mode == 'past') {
          s.stage = Stage.retry;
          s.result = mode == 'blocked'
              ? 'Thông báo đang tắt.'
              : 'Chọn lại giờ nhắc.';
          return;
        }
        if (!['exact', 'approx'].contains(mode) ||
            !(await reminders()).any(
              (r) =>
                  r['id'] == s.id &&
                  r['at'] == d['at'] &&
                  r['title'] == s.label,
            )) {
          throw StateError('reminder');
        }
        s.result =
            'Đã đặt nhắc ${mode == 'approx' ? 'gần ' : ''}${stamp(s.at!)}';
      case Kind.music:
        final response = await dispatchMusicCommand(d['action'], d['value']);
        s.result = response.text;
        if (!response.isError &&
            !RegExp('^(Đã |Đang phát |Nhạc đã tắt)').hasMatch(response.text)) {
          s.stage = Stage.retry;
          return;
        }
        if (response.isError) {
          s.stage = Stage.uncertain;
          return;
        }
      case Kind.countdown:
      case Kind.remaining:
        if (s.kind == Kind.countdown &&
            await platform.invoke<Map>('getCountdown') != null) {
          s.stage = Stage.retry;
          s.result = 'Đang có bộ đếm. Hãy kiểm tra trước khi thay.';
          return;
        }
        s.result =
            await CountdownTool.execute(
              platform,
              {
                'action': s.kind == Kind.countdown ? 'start' : 'status',
                'seconds': d['seconds'],
              },
              current: () => slot.current(p),
              confirm: (_) async => false,
              directStart: true,
            ) ??
            'Đã hủy';
      case Kind.alarms:
        final all = await platform.list();
        s.result = all.isEmpty
            ? 'Không có báo thức.'
            : all
                  .map(
                    (a) =>
                        "${a['time_hhmm']} · ${a['label']} · ${a['enabled'] == true ? 'Bật' : 'Tắt'}",
                  )
                  .join('\n');
      default:
        throw StateError('unsupported');
    }
    s.stage = Stage.done;
  }

  Future<void> run(Plan plan, void Function(Plan) onChange) async {
    if (plan.busy || plan.chosen.isEmpty || plan.chosen.any((s) => !s.ready)) {
      return;
    }
    var active = plan;
    final selected = plan.chosen.map((s) => s.id).toList();
    for (final id in selected) {
      final claim = active.copy();
      for (final item in claim.steps) {
        if (item.editable && !item.checked && !item.separate) {
          item.stage = Stage.skipped;
          item.result = 'Đã bỏ qua.';
        }
      }
      final step = claim.steps.singleWhere((s) => s.id == id);
      step.stage = Stage.running;
      step.result = 'Đang thực hiện…';
      step.data['started'] = DateTime.now().millisecondsSinceEpoch;
      if (!await slot.swap(active, claim)) return;
      onChange(claim);
      final next = claim.copy();
      final output = next.steps.singleWhere((s) => s.id == id);
      try {
        await _execute(output, claim);
      } catch (_) {
        output.stage = Stage.uncertain;
        output.result = 'Cần kiểm tra. Z sẽ không tự chạy lại.';
      }
      if (!await slot.swap(claim, next)) return;
      onChange(next);
      active = next;
    }
  }

  /// Never replay an interrupted write. Only reconcile verifiable receipts.
  Future<Plan> recover(Plan p) async {
    final next = p.copy();
    final s = next.steps.firstWhere((s) => s.stage == Stage.running);
    if (DateTime.now().millisecondsSinceEpoch - s.data['started'] < 45000) {
      return p;
    }
    var ok = false;
    try {
      if (s.financial) ok = await _money((db) => _receipt(db, s));
      if (s.kind == Kind.remind) {
        ok = (await reminders()).any(
          (r) => r['id'] == s.id && r['at'] == s.data['at'],
        );
      }
    } catch (_) {}
    s.stage = ok ? Stage.done : Stage.uncertain;
    s.result = ok
        ? 'Đã đối chiếu thành công.'
        : 'Cần kiểm tra. Không tự chạy lại.';
    return await slot.swap(p, next) ? next : p;
  }
}
