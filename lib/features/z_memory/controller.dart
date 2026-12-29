import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/storage/google_drive_storage.dart';
import '../google_drive/drive_api_client.dart';
import 'archive.dart';
import 'local.dart';
import 'notes_key.dart';

class MemoryPreview {
  MemoryPreview(this.copy, this.localStamp, this.versions);
  final MemoryCopy copy;
  final String localStamp;
  final List<({DateTime time, int count})> versions;
}

class GroupStatus {
  const GroupStatus(this.message, {this.pending = false, this.time});
  final String message;
  final bool pending;
  final DateTime? time;
}

class ZMemory extends ChangeNotifier {
  ZMemory(this.local, this.storage, this.api);
  final LocalMemory local;
  final GoogleDriveStorage storage;
  final DriveApiClient api;
  static const _prefix = 'z.memory.v1.';
  static const _owner = '${_prefix}owner', _paused = '${_prefix}paused';
  final statuses = <MemoryGroup, GroupStatus>{};
  bool busy = false, paused = false, privateOn = false, connected = false;
  bool _live = true, _foreground = true;
  Timer? _timer;
  String? notice;
  int get pending => statuses.values.where((e) => e.pending).length;
  String _key(MemoryGroup group) => '$_prefix${group.name}';
  GroupStatus status(MemoryGroup group) =>
      statuses[group] ?? const GroupStatus('Chưa kiểm tra');

  void foreground(bool value) {
    _timer?.cancel();
    _foreground = value;
    if (value && _live) {
      unawaited(sync());
      _timer = Timer.periodic(
        const Duration(minutes: 3),
        (_) => unawaited(sync()),
      );
    }
  }

  @override
  void dispose() {
    _live = false;
    _timer?.cancel();
    super.dispose();
  }

  void _notify() {
    if (_live) notifyListeners();
  }

  Future<T?> _exclusive<T>(Future<T> Function() job) async {
    if (!_live || busy) return null;
    busy = true;
    notice = null;
    _notify();
    try {
      return await job();
    } on MemoryIssue catch (e) {
      notice = e.message;
    } catch (_) {
      notice = 'Chưa hoàn tất. Kiểm tra mạng, quyền và dữ liệu rồi thử lại.';
    } finally {
      busy = false;
      _notify();
    }
    return null;
  }

  Future<void> setPaused(bool pause) async {
    await _exclusive(() async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setBool(_paused, pause)) throw stale;
      paused = pause;
    });
    if (!pause) await sync(force: true);
  }

  Future<ZMemoryArchive> _connect(SharedPreferences prefs) async {
    final account = await storage.read();
    connected =
        account.signedIn &&
        (account.folderId ?? '').isNotEmpty &&
        (account.memoryId ?? '').isNotEmpty;
    if (!connected) throw noDrive;
    final archive = ZMemoryArchive(
      api,
      storage,
      account,
      () => _live && _foreground,
    );
    final bound = prefs.getString(_owner);
    if (bound != null && bound != archive.owner) {
      connected = false;
      throw accountChanged;
    }
    if (bound == null && !await prefs.setString(_owner, archive.owner)) {
      throw stale;
    }
    return archive;
  }

  Future<T> _online<T>(ZMemoryArchive drive, Future<T> Function() job) =>
      api.forChatAccount(drive.account.email!, () async {
        await drive.verify();
        return job();
      });

  Payload? _mark(SharedPreferences p, MemoryGroup group) {
    final value = p.getString(_key(group));
    return value == null ? null : jsonDecode(value) as Payload;
  }

  Future<void> _confirm(
    SharedPreferences prefs,
    MemoryCopy saved,
    String stamp, {
    String? message,
  }) async {
    final group = saved.group;
    final now = DateTime.now();
    final data = {
      'file': saved.fileId,
      'remote': saved.revision,
      'local': stamp,
      'at': now.toIso8601String(),
    };
    if (!await prefs.setString(_key(group), jsonEncode(data))) throw stale;
    await prefs.remove('${_key(group)}.pending');
    statuses[group] = GroupStatus(message ?? 'Đã đối chiếu', time: now);
  }

  Future<void> _pending(
    SharedPreferences prefs,
    MemoryGroup group,
    String message,
  ) async {
    if (prefs.getBool('${_key(group)}.pending') != true) {
      await prefs.setBool('${_key(group)}.pending', true);
    }
    statuses[group] = GroupStatus(
      message,
      pending: true,
      time: statuses[group]?.time,
    );
  }

  /// The original database is the durable queue. Re-read it on every retry,
  /// including edits from Android or the overlay while this engine was stopped.
  Future<void> sync({bool force = false}) async {
    await _exclusive(() async {
      final prefs = await SharedPreferences.getInstance();
      paused = prefs.getBool(_paused) ?? false;
      // Rebuild the last known state even when sync is paused or signed out.
      // Preview and forgetting the private key must still work after restart.
      for (final group in MemoryGroup.values) {
        if (statuses.containsKey(group)) continue;
        DateTime? at;
        try {
          at = DateTime.tryParse(_mark(prefs, group)?['at'] ?? '');
        } catch (_) {
          await _pending(prefs, group, 'Không đọc được mốc trên máy.');
          continue;
        }
        final pending = prefs.getBool('${_key(group)}.pending') ?? false;
        if (pending || at != null) {
          statuses[group] = GroupStatus(
            pending ? 'Chờ đối chiếu' : 'Lần khớp gần nhất',
            pending: pending,
            time: at,
          );
        }
      }
      final owner = prefs.getString(_owner);
      NotesKey? privateKey;
      try {
        if (owner != null) privateKey = await NotesKey.load(owner);
        privateOn = privateKey != null;
        if (!privateOn) {
          statuses[MemoryGroup.notes] = const GroupStatus('Chỉ trên máy');
        }
      } catch (_) {
        statuses[MemoryGroup.notes] = const GroupStatus(
          'Chưa mở được kho khóa',
          pending: true,
        );
      }
      final drive = await _connect(prefs);
      if (paused) return;
      var verified = false, unavailable = false;
      for (final group in MemoryGroup.values) {
        if (!_foreground || !_live) break;
        if (group == MemoryGroup.notes && privateKey == null) continue;
        try {
          final mark = _mark(prefs, group);
          final data = await local.read(group);
          final stamp = fingerprint(data);
          final changed = mark?['local'] != stamp;
          final pendingKey = '${_key(group)}.pending';
          if (!force && !changed && prefs.getBool(pendingKey) != true) {
            statuses[group] = GroupStatus(
              'Lần khớp gần nhất',
              time: DateTime.parse(mark!['at']),
            );
            continue;
          }
          if (!force &&
              mark == null &&
              group.count(data) == 0 &&
              statuses[group]?.message == 'Chưa có dữ liệu') {
            continue;
          }
          if (changed && group.count(data) > 0) {
            await _pending(prefs, group, 'Chờ gửi');
          }
          // An unavailable account affects every group. Avoid repeating
          // a failing network check five times during one automatic pass.
          if (unavailable) {
            await _pending(prefs, group, 'Chưa xác minh. Sẽ thử lại.');
            continue;
          }
          await api.forChatAccount(drive.account.email!, () async {
            if (!verified) {
              try {
                await drive.verify();
                verified = true;
              } catch (_) {
                unavailable = true;
                rethrow;
              }
            }
            final old = await drive.read(group);
            if (mark != null && mark['file'] != old?.fileId) {
              throw invalidArchive;
            }
            if (old != null) {
              final remote = await old.data(old.latest, privateKey);
              if (fingerprint(remote) == stamp ||
                  (!changed && mark?['remote'] == old.revision)) {
                await drive.check();
                await _confirm(prefs, old, stamp);
                return;
              }
              if (group.count(data) == 0) {
                throw const MemoryIssue(
                  'Máy trống. Có bản trên Drive để xem lại.',
                );
              }
              if (mark?['remote'] != old.revision) throw diverged;
            } else if (group.count(data) == 0) {
              statuses[group] = const GroupStatus('Chưa có dữ liệu');
              await prefs.remove(pendingKey);
              return;
            }
            if (fingerprint(await local.read(group)) != stamp) throw stale;
            final saved = await drive.write(group, data, old, privateKey);
            await _confirm(prefs, saved, stamp);
          });
          if (fingerprint(await local.read(group)) != stamp) {
            await _pending(prefs, group, 'Có thay đổi mới trên máy');
          }
        } on MemoryIssue catch (e) {
          await _pending(prefs, group, e.message);
          if (e == accountChanged) rethrow;
        } catch (_) {
          await _pending(prefs, group, 'Chưa xác minh. Sẽ thử lại.');
        }
      }
    });
  }

  Future<void> enableNotes(String password) async {
    final ok = await _exclusive(() async {
      final drive = await _connect(await SharedPreferences.getInstance());
      return _online(drive, () async {
        final old = await drive.read(MemoryGroup.notes);
        final salt = old == null
            ? NotesKey.newSalt()
            : old.latest['body']['salt'] as String;
        final key = await NotesKey.fromPassword(password, salt);
        if (old != null) await old.data(old.latest, key);
        await drive.unchanged(MemoryGroup.notes, old);
        await drive.check();
        await key.remember(drive.owner);
        privateOn = true;
        return true;
      });
    });
    if (ok == true) await sync(force: true);
  }

  Future<void> disableNotes() async {
    await _exclusive(() async {
      await NotesKey.forget();
      privateOn = false;
      statuses[MemoryGroup.notes] = const GroupStatus(
        'Đã tắt. Bản mã trên Drive vẫn còn.',
      );
    });
  }

  Future<MemoryPreview?> preview(MemoryGroup group) => _exclusive(() async {
    final p = await SharedPreferences.getInstance();
    final drive = await _connect(p);
    return _online(drive, () async {
      final copy = await drive.read(group);
      if (copy == null) {
        throw const MemoryIssue('Chưa tìm thấy bản trên Drive.');
      }
      final mark = _mark(p, group);
      if (mark != null && mark['file'] != copy.fileId) throw invalidArchive;
      final key = group == MemoryGroup.notes
          ? await NotesKey.load(drive.owner)
          : null;
      final versions = <({DateTime time, int count})>[];
      for (final row in [copy.latest, copy.previous].nonNulls) {
        final content = await copy.data(row, key);
        versions.add((
          time: DateTime.parse(row['saved']).toLocal(),
          count: group.count(content),
        ));
      }
      return MemoryPreview(
        copy,
        fingerprint(await local.read(group)),
        versions,
      );
    });
  });

  Future<String?> restore(MemoryPreview preview, {bool previous = false}) =>
      _exclusive(() async {
        final p = await SharedPreferences.getInstance();
        final drive = await _connect(p);
        final copy = preview.copy;
        final group = copy.group;
        if (copy.document['owner'] != drive.owner) throw accountChanged;
        return _online(drive, () async {
          final key = group == MemoryGroup.notes
              ? await NotesKey.load(drive.owner)
              : null;
          final data = await copy.data(
            previous ? copy.previous! : copy.latest,
            key,
          );
          await drive.unchanged(group, copy);
          if (fingerprint(await local.read(group)) != preview.localStamp) {
            throw stale;
          }
          await drive.check();
          final result = await local.restore(group, data);
          // Restoring intentionally disables alarms and re-registers reminders.
          // A local normalization must not immediately replace the Drive copy.
          final normalized = fingerprint(await local.read(group));
          await _confirm(
            p,
            copy,
            normalized,
            message: previous ? 'Đã chép bản liền trước' : 'Đã chép về máy',
          );
          return result;
        });
      });
}
