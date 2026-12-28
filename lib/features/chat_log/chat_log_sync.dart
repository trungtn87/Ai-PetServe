import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/storage/drive_hub_storage.dart';
import '../drive_hub/drive_hub_service.dart';
import '../memory/conversation_events.dart';
import 'chat_log_store.dart';
import 'secret_redactor.dart';

/// Tình trạng đẩy nhật ký chat lên Drive, để trang Lịch sử chat hiển thị.
class ChatLogSyncStatus {
  const ChatLogSyncStatus({
    this.running = false,
    this.lastOkAt,
    this.error,
    this.needsScriptUpdate = false,
  });

  final bool running;
  final int? lastOkAt;
  final String? error;
  final bool needsScriptUpdate;

  ChatLogSyncStatus copyWith({
    bool? running,
    int? lastOkAt,
    String? error,
    bool clearError = false,
    bool? needsScriptUpdate,
  }) => ChatLogSyncStatus(
    running: running ?? this.running,
    lastOkAt: lastOkAt ?? this.lastOkAt,
    error: clearError ? null : (error ?? this.error),
    needsScriptUpdate: needsScriptUpdate ?? this.needsScriptUpdate,
  );
}

/// Đẩy nhật ký chat lên `PetServe Z/chats` theo lô 50 tin, xóa trên Drive các
/// phiên đã xóa trên máy. App chính và overlay dùng chung lease trong SQLite.
class ChatLogSync {
  ChatLogSync({
    required this.store,
    required this.hub,
    this.secrets,
    this.debounce = const Duration(seconds: 5),
    this.retryAfter = const Duration(minutes: 2),
  });

  final ChatLogStore store;
  final DriveHubService hub;

  /// Các chuỗi bí mật cụ thể của app cần che (khóa đã lưu, token Hub…).
  final Future<List<String>> Function()? secrets;
  final Duration debounce;
  final Duration retryAfter;

  static const int batchSize = 50;
  static const int maxText = 8000;

  final ValueNotifier<ChatLogSyncStatus> status = ValueNotifier(
    const ChatLogSyncStatus(),
  );

  StreamSubscription<void>? _changes;
  Timer? _timer;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;

  void start() {
    if (_disposed) return;
    _changes ??= ConversationEvents.changes.listen((_) => schedule());
    schedule(const Duration(seconds: 2));
  }

  void schedule([Duration? delay]) {
    if (_disposed) return;
    _timer?.cancel();
    _timer = Timer(delay ?? debounce, () => unawaited(syncNow()));
  }

  /// Chạy một lượt đồng bộ ngay. Nếu đang chạy, lượt mới nối tiếp sau đó.
  Future<void> syncNow() {
    if (_disposed) return Future<void>.value();
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final run = _run().whenComplete(() {
      _running = null;
      if (!_disposed && _again) {
        _again = false;
        schedule(Duration.zero);
      }
    });
    _running = run;
    return run;
  }

  Future<void> _run() async {
    if (_disposed) return;
    status.value = status.value.copyWith(
      running: true,
      needsScriptUpdate: false,
    );
    try {
      final connection = await hub.chatConnection();
      if (!connection.isConfigured) {
        if (!_disposed) status.value = status.value.copyWith(running: false);
        return;
      }
      final lease = await store.tryAcquireSyncLease();
      if (_disposed) {
        await lease?.release();
        return;
      }
      if (lease == null) {
        // The other isolate may already have read its final empty batch.
        status.value = status.value.copyWith(running: false);
        schedule(const Duration(seconds: 2));
        return;
      }
      final error = await _syncWithLease(lease, connection);
      if (_disposed) return;
      if (error == null) {
        status.value = status.value.copyWith(
          running: false,
          lastOkAt: DateTime.now().millisecondsSinceEpoch,
          clearError: true,
          needsScriptUpdate: false,
        );
      } else {
        status.value = status.value.copyWith(running: false, error: error);
        schedule(retryAfter);
      }
    } catch (_) {
      if (_disposed) return;
      status.value = status.value.copyWith(
        running: false,
        error: 'Chưa đồng bộ được nhật ký. Z sẽ thử lại.',
      );
      schedule(retryAfter);
    }
  }

  Future<String?> _syncWithLease(
    ChatLogLease lease,
    DriveHubConfig connection,
  ) async {
    final heartbeat = Timer.periodic(ChatLogLease.lifetime ~/ 3, (timer) async {
      try {
        await lease.renew();
      } catch (_) {
        // The next guarded write/ack will check ownership again.
        timer.cancel();
      }
    });
    try {
      const changed =
          'Có phiên chờ tài khoản Drive ban đầu. Hãy kiểm tra kết nối.';
      final destination = chatDestination(connection);
      if (destination == null) return changed;
      Future<bool> current() async =>
          connection.matches(await hub.chatConnection());

      // A cursor advances even across a full page from a damaged session.
      // Skip just that session for this pass. A later sync starts at the head.
      ChatLogEntry? cursor;
      final blocked = <String>{};
      String? issue;
      while (!_disposed) {
        for (final op in await store.pendingDeletes()) {
          if (blocked.contains(op.session)) continue;
          if (!await lease.claimSession(op.session, destination)) {
            issue ??= changed;
            blocked.add(op.session);
            continue;
          }
          if (_disposed || !await current()) return changed;
          final result = await hub.deleteChatSession(
            connection: connection,
            session: op.session,
            days: op.days,
            beforeTrash: lease.renew,
          );
          if (!await current()) return changed;
          if (result.chatIssue != null) {
            issue ??= result.chatIssue!.message;
            blocked.add(op.session);
            continue;
          }
          if (!result.ok) return _failure(result);
          await lease.completeDelete(op.id);
        }
        final batch = await store.pendingEntries(
          limit: batchSize,
          after: cursor,
        );
        if (_disposed || batch.isEmpty) return issue;
        cursor = batch.last;
        final sessions = <String, List<ChatLogEntry>>{};
        for (final entry in batch) {
          if (!blocked.contains(entry.session)) {
            (sessions[entry.session] ??= []).add(entry);
          }
        }
        if (sessions.isEmpty) continue;
        for (final session in sessions.keys) {
          if (!await lease.claimSession(session, destination)) {
            issue ??= changed;
            blocked.add(session);
          }
        }
        final List<String> known;
        try {
          known = await secrets?.call() ?? const [];
        } catch (_) {
          return 'Chưa đọc được kho khóa. Tạm dừng tải tin lên Drive.';
        }
        for (final MapEntry(key: session, value: entries) in sessions.entries) {
          if (_disposed || !await current()) return changed;
          if (blocked.contains(session) || !await lease.canWrite(session)) {
            continue;
          }
          final result = await hub.appendChat(
            connection: connection,
            entries: [for (final entry in entries) toWire(entry, known: known)],
            canWrite: lease.canWrite,
          );
          if (!await current()) return changed;
          if (result.chatIssue != null) {
            blocked.add(session);
            issue ??= result.chatIssue!.message;
            continue;
          }
          if (!result.ok) return _failure(result);
          await lease.markSynced(entries.map((e) => e.uid));
        }
      }
      return issue;
    } finally {
      heartbeat.cancel();
      await lease.release();
    }
  }

  String _failure(DriveHubResult result) {
    if (DriveHubService.isOldScriptError(result)) {
      if (!_disposed) {
        status.value = status.value.copyWith(needsScriptUpdate: true);
      }
      return 'Cần cập nhật Apps Script lên bản mới để lưu chat lên Drive.';
    }
    return 'Chưa đồng bộ được nhật ký. Z sẽ thử lại.';
  }

  /// Dạng một tin gửi lên Apps Script, đã che bí mật và giới hạn độ dài.
  static Map<String, dynamic> toWire(
    ChatLogEntry entry, {
    Iterable<String> known = const [],
  }) {
    if (entry.private) throw StateError('Tin chỉ trên máy');
    var text = SecretRedactor.redact(entry.content, known: known);
    if (text.length > maxText) text = '${text.substring(0, maxText - 1)}…';
    return <String, dynamic>{
      'id': entry.uid,
      'session': entry.session,
      'role': entry.role == 'model' ? 'model' : 'user',
      'day': entry.day,
      'text': text,
      if (entry.modelUsed != null && entry.modelUsed!.isNotEmpty)
        'model': entry.modelUsed,
      'at': entry.createdAt,
    };
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    unawaited(_changes?.cancel());
    status.dispose();
  }
}
