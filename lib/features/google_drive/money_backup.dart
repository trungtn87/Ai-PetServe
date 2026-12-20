import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:moneyflow/backup.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/storage/google_drive_storage.dart';
import 'drive_api_client.dart';
import 'google_auth.dart';

class BackupProblem implements Exception {
  const BackupProblem(this.message);
  final String message;
}

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

class _TooLarge extends BackupProblem {
  const _TooLarge()
    : super(
        'Sổ trên máy vượt giới hạn 15 MB. Z chưa thay bản sao lưu trên Drive.',
      );
}

class LedgerCopy {
  LedgerCopy._(this.text, this.events, this.hash);
  final String text;
  final List<DataRowMap> events;
  final String hash;

  static Future<LedgerCopy> local(MoneyStore store) async {
    final events = await store.backupEvents();
    final (text, hash) = await Isolate.run(() async {
      final bytes = await const BackupCodec().encode(events);
      if (bytes.length > maximumBackupBytes) throw const _TooLarge();
      return (utf8.decode(bytes), sha256.convert(bytes).toString());
    });
    return LedgerCopy._(text, events, hash);
  }

  static Future<LedgerCopy> decode(String text) =>
      Isolate.run(() => _decode(text));

  static Future<LedgerCopy> _decode(String text) async {
    final bytes = utf8.encode(text);
    final events = await const BackupCodec().decode(bytes);
    if (events.isEmpty) throw const FormatException('Sổ trống.');
    return LedgerCopy._(text, events, sha256.convert(bytes).toString());
  }
}

// All files are private to the finance folder and tagged separately from chat.
class MoneyArchive {
  MoneyArchive(
    this.api,
    this.root,
    this.history,
    this.checkAccount, {
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;
  final DriveApiClient api;
  final String root, history;
  final Future<void> Function() checkAccount;
  final DateTime Function() clock;
  static const tag = {'petserveFinance': '1'};
  static const _transferTimeout = Duration(seconds: 120);

  static Future<MoneyArchive> connect(
    MoneyStore store, {
    GoogleDriveStorage storage = const FlutterGoogleDriveStorage(),
    DriveApiClient? client,
  }) async {
    final account = await storage.read();
    final email = account.email;
    final folder = account.folderId;
    if (email == null || email.isEmpty || folder == null || folder.isEmpty) {
      throw const BackupProblem(
        'Đăng nhập Google Drive trong PetServe rồi thử lại.',
      );
    }
    Future<void> check() async {
      final current = await storage.read();
      final bound = await store.setting('z_drive_owner');
      if (current.email != email ||
          current.folderId != folder ||
          (bound != null && bound != _hash(email))) {
        throw const BackupProblem(
          'Tài khoản Drive đã thay đổi. Hãy dùng lại tài khoản đã liên kết với sổ.',
        );
      }
    }

    await check();
    final api =
        client ??
        DriveApiClient(
          tokens: GoogleSignInTokenSource(),
          email: () async => email,
        );
    try {
      if (await api.accountEmail() != email) {
        throw const BackupProblem('Hãy kết nối lại Google Drive.');
      }
      if (!await api.exists(folder)) {
        throw const BackupProblem(
          'Không tìm thấy thư mục PetServe Z trên Drive. Hãy khôi phục thư mục từ thùng rác hoặc kết nối lại Google Drive.',
        );
      }
      await check();
      final root = await api.ensureFolder('MoneyFlow', folder);
      final history = await api.ensureFolder('backups', root.id);
      await check();
      return MoneyArchive(api, root.id, history.id, check);
    } catch (_) {
      api.dispose();
      rethrow;
    }
  }

  String get day => clock()
      .toUtc()
      .add(const Duration(hours: 7))
      .toIso8601String()
      .substring(0, 10);

  Future<Map<String, DriveFile>> files(String parent) async {
    await checkAccount();
    final result = <String, DriveFile>{};
    for (final file in await api.children(parent, folders: false)) {
      if (file.appProperties['petserveFinance'] != '1') continue;
      if (result.containsKey(file.name)) {
        throw const BackupProblem(
          'Có bản trùng tên trên Drive. Z đã dừng để tránh ghi nhầm.',
        );
      }
      result[file.name] = file;
    }
    return result;
  }

  Future<String> readText(DriveFile file) async {
    await checkAccount();
    return api.downloadText(file.id, timeout: _transferTimeout);
  }

  Future<LedgerCopy> read(DriveFile file) async =>
      LedgerCopy.decode(await readText(file));

  Future<void> _put(
    String parent,
    Map<String, DriveFile> entries,
    String name,
    String text,
  ) async {
    await checkAccount();
    final old = entries[name];
    final timeout = name == 'metadata.json' ? null : _transferTimeout;
    final file = old == null
        ? await api.createText(
            name,
            parent,
            text,
            mimeType: 'application/json',
            appProperties: tag,
            timeout: timeout,
          )
        : await api.updateText(
            old.id,
            text,
            mimeType: 'application/json',
            timeout: timeout,
          );
    entries[name] = file;
    // Read back the live ledger and the safety copy before replacing data.
    if ((name == 'current.json' || name == 'before-restore.json') &&
        await readText(file) != text) {
      throw const FormatException('Bản ghi không khớp.');
    }
  }

  Future<void> safety(LedgerCopy local) async {
    if (local.events.isEmpty) return;
    await _put(
      history,
      await files(history),
      'before-restore.json',
      local.text,
    );
  }

  Future<void> publish(LedgerCopy copy) async {
    if (copy.events.isEmpty) {
      throw const BackupProblem('Sổ đang trống. Z giữ nguyên bản trên Drive.');
    }
    final main = await files(root);
    final archive = await files(history);
    final date = day;
    await _put(history, archive, '$date.json', copy.text);
    await _put(history, archive, '${date.substring(0, 7)}.json', copy.text);
    await _put(root, main, 'current.json', copy.text);
    for (final (pattern, limit) in [
      (RegExp(r'^\d{4}-\d{2}-\d{2}\.json$'), 7),
      (RegExp(r'^\d{4}-\d{2}\.json$'), 12),
    ]) {
      final names = archive.keys.where(pattern.hasMatch).toList()
        ..sort((a, b) => b.compareTo(a));
      for (final name in names.skip(limit)) {
        await checkAccount();
        await api.trash(archive[name]!.id);
      }
    }
    await _put(
      root,
      main,
      'metadata.json',
      jsonEncode({
        'version': 1,
        'savedAt': clock().toUtc().toIso8601String(),
        'sha256': copy.hash,
        'events': copy.events.length,
      }),
    );
  }
}

class RestorePreview {
  const RestorePreview(this.file, this.copy, this.balance);
  final DriveFile file;
  final LedgerCopy copy;
  final int balance;
}

class ZMoneyBackup {
  ZMoneyBackup(
    this.store, {
    this.connect = MoneyArchive.connect,
    this.clock = DateTime.now,
    this.supportDirectory = getApplicationSupportDirectory,
  });
  final MoneyStore store;
  final Future<MoneyArchive> Function(MoneyStore) connect;
  final Future<Directory> Function() supportDirectory;
  final DateTime Function() clock;
  static const _leaseDuration = Duration(minutes: 1);
  static const _busy = BackupProblem(
    'Z đang xử lý một bản sao lưu. Hãy thử lại sau.',
  );

  Future<T> _run<T>(Future<T> Function(MoneyArchive) action) async {
    final drive = await connect(store);
    try {
      return await action(drive);
    } finally {
      drive.api.dispose();
    }
  }

  Future<T> _withLease<T>(Future<T> Function(MoneyArchive) action) async {
    final token = ids.v4();
    final now = clock().millisecondsSinceEpoch;
    var lease = '$now:$token';
    // CAST reads the timestamp prefix and also accepts old timestamp-only leases.
    final acquired = await store.rows(
      '''
      INSERT INTO settings(key, value) VALUES ('z_lease', ?)
      ON CONFLICT(key) DO UPDATE SET value=excluded.value
      WHERE CAST(settings.value AS INTEGER) <= ?
         OR CAST(settings.value AS INTEGER) > ?
      RETURNING value
    ''',
      [
        lease,
        now - _leaseDuration.inMilliseconds,
        now + _leaseDuration.inMilliseconds,
      ],
    );
    if (acquired.isEmpty) throw _busy;

    // Renew between Drive operations. A resumed job must stop if another
    // engine has already taken over, and must never delete its lease.
    Future<void> updateLease() async {
      final next = '${clock().millisecondsSinceEpoch}:$token';
      final updated = await store.rows(
        "UPDATE settings SET value=? WHERE key='z_lease' AND value=? RETURNING value",
        [next, lease],
      );
      if (updated.isEmpty) throw _busy;
      lease = next;
    }

    // A single ledger transfer can outlast the lease. Share an in-flight
    // renewal with the checks between requests so they cannot race each other.
    Future<void>? pending;
    Future<void> renew() => pending ??= updateLease().whenComplete(() {
      pending = null;
    });
    final heartbeat = Timer.periodic(_leaseDuration ~/ 3, (timer) async {
      try {
        await renew();
      } catch (_) {
        // The next account check must still renew before another write.
        timer.cancel();
      }
    });
    try {
      return await _run(
        (drive) => action(
          MoneyArchive(drive.api, drive.root, drive.history, () async {
            await drive.checkAccount();
            await renew();
          }, clock: drive.clock),
        ),
      );
    } finally {
      heartbeat.cancel();
      try {
        await pending;
      } finally {
        await store.write(
          "DELETE FROM settings WHERE key='z_lease' AND value=?",
          [lease],
        );
      }
    }
  }

  Future<void> _bind(MoneyArchive drive) async {
    await drive.checkAccount();
    final email = await drive.api.email();
    if (email != null) await store.writeSetting('z_drive_owner', _hash(email));
  }

  // Check for a write or a restore while contacting Drive without rebuilding
  // the entire backup. Settings such as lease renewals don't change the ledger.
  Future<(Object?, Object?, Object?)> _revision() async {
    final row = (await store.rows('''
      SELECT (SELECT MAX(sequence) FROM outbox) AS last_event,
             (SELECT value FROM settings WHERE key='materialized_cursor') AS cursor,
             (SELECT value FROM settings WHERE key='z_restore_id') AS restored
    ''')).single;
    return (row['last_event'], row['cursor'], row['restored']);
  }

  Future<String> save({bool automatic = false}) async {
    if (automatic && await store.setting('z_auto') == 'off') {
      return 'Tự động sao lưu đang tắt.';
    }
    final revision = await _revision();
    final local = await LedgerCopy.local(store);
    if (local.events.isEmpty) {
      return 'Sổ đang trống. Z giữ nguyên dữ liệu trên Drive.';
    }
    final last = await store.setting('z_last_hash');
    if (automatic && last == local.hash) return 'Sổ chưa thay đổi.';
    return _withLease((drive) async {
      final main = await drive.files(drive.root);
      final current = main['current.json'];
      final remote = current == null ? null : await drive.read(current);
      if (remote != null &&
          remote.hash == local.hash &&
          main.containsKey('metadata.json')) {
        final meta = jsonDecode(
          await drive.api.downloadText(main['metadata.json']!.id),
        );
        if (meta['sha256'] == local.hash) {
          await _bind(drive);
          await store.writeSetting('z_last_hash', local.hash);
          return 'Sổ đã khớp với Drive. Không cần tạo bản mới.';
        }
      }
      if (remote != null && remote.hash != local.hash && remote.hash != last) {
        throw const BackupProblem(
          'Drive có sổ khác. Z đã giữ nguyên cả hai. Hãy kiểm tra và chọn bản khôi phục.',
        );
      }
      if (automatic && await store.setting('z_auto') == 'off') {
        return 'Đã tắt sao lưu.';
      }
      if (await _revision() != revision) {
        throw const BackupProblem('Sổ vừa thay đổi. Hãy sao lưu lại.');
      }
      await _bind(drive);
      await drive.publish(local);
      await drive.checkAccount();
      await store.writeSetting('z_last_hash', local.hash);
      return 'Z đã sao lưu và kiểm tra ${local.events.length} thay đổi trên Google Drive.';
    });
  }

  Future<String> status() async {
    final enabled = await store.setting('z_auto') != 'off';
    final mode = 'Tự động sao lưu đang ${enabled ? "bật" : "tắt"}.';
    return _run((drive) async {
      final current = (await drive.files(drive.root))['current.json'];
      final latest = current == null
          ? 'Chưa có bản sao lưu trên Drive.'
          : 'Lần sao lưu gần nhất: ${stamp(current)}.';
      final summary = '$mode\n$latest';
      try {
        final local = await LedgerCopy.local(store);
        if (current == null) return summary;
        final same = (await drive.read(current)).hash == local.hash;
        return '$summary\n${same ? "Sổ trên máy khớp với Drive." : "Sổ trên máy khác bản trên Drive."}';
      } on _TooLarge catch (error) {
        return '$summary\n${error.message}';
      }
    });
  }

  static String stamp(DriveFile file) =>
      file.modifiedTime?.toLocal().toString().substring(0, 16) ??
      'chưa rõ thời gian';

  Future<List<DriveFile>> choices({bool yesterday = false}) =>
      _run((drive) async {
        final files = await drive.files(drive.history);
        if (yesterday) {
          final date = DateTime.parse('${drive.day}T00:00:00Z')
              .subtract(const Duration(days: 1))
              .toIso8601String()
              .substring(0, 10);
          return [?files['$date.json']];
        }
        final main = await drive.files(drive.root);
        final list =
            files.values
                .where(
                  (f) =>
                      RegExp(r'^(before-restore|\d{4}-\d{2}(-\d{2})?)\.json$')
                          .hasMatch(f.name),
                )
                .toList()
              ..sort((a, b) => b.name.compareTo(a.name));
        return [?main['current.json'], ...list];
      });

  Future<RestorePreview> preview(DriveFile file) => _run((drive) async {
    final parent = file.name == 'current.json' ? drive.root : drive.history;
    if ((await drive.files(parent))[file.name]?.id != file.id) {
      throw const FormatException();
    }
    return _preview(file, await drive.readText(file));
  });

  static Future<RestorePreview> _preview(DriveFile file, String text) =>
      Isolate.run(() async {
        final copy = await LedgerCopy._decode(text);
        final trial = MoneyStore.memory();
        try {
          await trial.replaceFromDrive(copy.events, []);
          return RestorePreview(
            file,
            copy,
            FinancialSummary(await trial.totals()).money,
          );
        } finally {
          await trial.close();
        }
      });

  static Future<List<DataRowMap>> _verifySnapshot(String path) async {
    final snapshot = MoneyStore.onDevice(databasePath: path);
    try {
      final check = await snapshot.rows('PRAGMA quick_check');
      if (check.single.values.single != 'ok') throw const FormatException();
      return await snapshot.backupEvents();
    } finally {
      await snapshot.close();
    }
  }

  // VACUUM INTO includes committed WAL changes. Use the verified copy itself
  // as the expected history, so a concurrent write aborts replaceFromDrive.
  Future<List<DataRowMap>> _localSafety(MoneyArchive drive) async {
    try {
      final path = p.join(
        (await supportDirectory()).path,
        'before-restore.sqlite',
      );
      final temp = File('$path.${ids.v4()}.tmp');
      try {
        await store.write('VACUUM INTO ?', [temp.path]);
        final events = await _verifySnapshot(temp.path);
        await drive.checkAccount();
        await temp.rename(path);
        return events;
      } finally {
        if (await temp.exists()) await temp.delete();
      }
    } on BackupProblem {
      rethrow;
    } catch (_) {
      throw const BackupProblem(
        'Sổ vượt 15 MB nên không thể lưu before-restore.json trên Drive. Z không lưu được bản dự phòng trên máy và đã giữ nguyên sổ.',
      );
    }
  }

  Future<String> restore(RestorePreview selected) => _withLease((drive) async {
    final parent = selected.file.name == 'current.json'
        ? drive.root
        : drive.history;
    final fresh = (await drive.files(parent))[selected.file.name];
    if (fresh == null ||
        fresh.id != selected.file.id ||
        await drive.readText(fresh) != selected.copy.text) {
      throw const BackupProblem('Bản trên Drive đã thay đổi. Hãy chọn lại.');
    }
    var currentHash = selected.copy.hash;
    if (fresh.name != 'current.json') {
      final current = (await drive.files(drive.root))['current.json'];
      currentHash = current == null ? '' : (await drive.read(current)).hash;
    }
    LedgerCopy? original;
    try {
      original = await LedgerCopy.local(store);
    } on _TooLarge {
      // A smaller Drive backup can still be restored with a local safety copy.
    }
    if (selected.copy.hash == original?.hash) {
      return 'Sổ trên máy đã khớp bản đã chọn.';
    }
    await _bind(drive);
    final List<DataRowMap> expected;
    if (original == null) {
      expected = await _localSafety(drive);
    } else {
      await drive.safety(original);
      expected = original.events;
    }
    await drive.checkAccount();
    await store.replaceFromDrive(selected.copy.events, expected);
    await store.writeSetting('z_last_hash', currentHash);
    final result =
        'Đã khôi phục ${selected.copy.events.length} thay đổi. Số dư đã được kiểm tra.';
    return original == null
        ? '$result\nSổ cũ vượt 15 MB. Z đã lưu before-restore.sqlite trong vùng riêng của ứng dụng trên máy, không cập nhật before-restore.json trên Drive.'
        : result;
  });
}
