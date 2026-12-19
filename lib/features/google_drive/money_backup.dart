import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:moneyflow/backup.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';

import '../../core/storage/google_drive_storage.dart';
import 'drive_api_client.dart';
import 'google_auth.dart';

class BackupProblem implements Exception {
  const BackupProblem(this.message);
  final String message;
}

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

class LedgerCopy {
  LedgerCopy(this.text, this.events);
  final String text;
  final List<DataRowMap> events;
  String get hash => _hash(text);

  static Future<LedgerCopy> local(MoneyStore store) async {
    final events = await store.backupEvents();
    final bytes = await const BackupCodec().encode(events);
    if (bytes.length > maximumBackupBytes) {
      throw const BackupProblem(
        'Sổ vượt giới hạn 15 MB. Z chưa thay bản sao lưu.',
      );
    }
    return LedgerCopy(utf8.decode(bytes), events);
  }

  static Future<LedgerCopy> decode(String text) async {
    final events = await const BackupCodec().decode(utf8.encode(text));
    if (events.isEmpty) throw const FormatException('Sổ trống.');
    return LedgerCopy(text, events);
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

  static Future<MoneyArchive> connect(MoneyStore store) async {
    const storage = FlutterGoogleDriveStorage();
    final account = await storage.read();
    final email = account.email;
    final folder = account.folderId;
    if (email == null || email.isEmpty || folder == null) {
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
    final api = DriveApiClient(
      tokens: GoogleSignInTokenSource(),
      email: () async => email,
    );
    try {
      if (await api.accountEmail() != email) {
        throw const BackupProblem('Hãy kết nối lại Google Drive.');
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

  Future<LedgerCopy> read(DriveFile file) async {
    await checkAccount();
    return LedgerCopy.decode(await api.downloadText(file.id));
  }

  Future<void> _put(
    String parent,
    Map<String, DriveFile> entries,
    String name,
    String text,
  ) async {
    await checkAccount();
    final old = entries[name];
    final file = old == null
        ? await api.createText(
            name,
            parent,
            text,
            mimeType: 'application/json',
            appProperties: tag,
          )
        : await api.updateText(old.id, text, mimeType: 'application/json');
    entries[name] = file;
    if (await api.downloadText(file.id) != text) {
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
  });
  final MoneyStore store;
  final Future<MoneyArchive> Function(MoneyStore) connect;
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
    Future<void> renew() async {
      final next = '${clock().millisecondsSinceEpoch}:$token';
      final updated = await store.rows(
        "UPDATE settings SET value=? WHERE key='z_lease' AND value=? RETURNING value",
        [next, lease],
      );
      if (updated.isEmpty) throw _busy;
      lease = next;
    }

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
      await store.write(
        "DELETE FROM settings WHERE key='z_lease' AND value=?",
        [lease],
      );
    }
  }

  Future<void> _bind(MoneyArchive drive) async {
    await drive.checkAccount();
    final email = await drive.api.email();
    if (email != null) await store.writeSetting('z_drive_owner', _hash(email));
  }

  Future<String> save({bool automatic = false}) async {
    if (automatic && await store.setting('z_auto') == 'off') {
      return 'Tự động sao lưu đang tắt.';
    }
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
      if ((await LedgerCopy.local(store)).hash != local.hash) {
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
      if (current == null) return '$mode\nChưa có bản sao lưu trên Drive.';
      final remote = await drive.read(current);
      final same = remote.hash == (await LedgerCopy.local(store)).hash;
      return '$mode\nLần sao lưu gần nhất: ${stamp(current)}.\n${same ? "Sổ trên máy khớp với Drive." : "Sổ trên máy khác bản trên Drive."}';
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
    final copy = await drive.read(file);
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

  Future<String> restore(RestorePreview selected) => _withLease((drive) async {
    final parent = selected.file.name == 'current.json'
        ? drive.root
        : drive.history;
    final fresh = (await drive.files(parent))[selected.file.name];
    if (fresh == null ||
        fresh.id != selected.file.id ||
        (await drive.read(fresh)).hash != selected.copy.hash) {
      throw const BackupProblem('Bản trên Drive đã thay đổi. Hãy chọn lại.');
    }
    final current = (await drive.files(drive.root))['current.json'];
    final remote = current == null ? null : await drive.read(current);
    final original = await LedgerCopy.local(store);
    if (selected.copy.hash == original.hash) {
      return 'Sổ trên máy đã khớp bản đã chọn.';
    }
    await _bind(drive);
    await drive.safety(original);
    await drive.checkAccount();
    await store.replaceFromDrive(selected.copy.events, original.events);
    await store.writeSetting('z_last_hash', remote?.hash ?? '');
    return 'Đã khôi phục ${selected.copy.events.length} thay đổi. Số dư đã được kiểm tra.';
  });
}
