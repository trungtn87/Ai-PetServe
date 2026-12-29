/// Nhật ký chat trên điện thoại (M2): mỗi tin có mã riêng, chờ đẩy lên
/// `PetServe Z/chats` trên Drive, và được nhóm thành phiên để xem lại.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/storage/drive_hub_storage.dart';

/// Local binding only. Never store a raw account, webhook or token in chat.
String? chatDestination(DriveHubConfig config) {
  if (!config.isConfigured) return null;
  final key = config.google ? config.cacheScope : 'script:${config.webhookUrl}';
  return sha256.convert(utf8.encode(key)).toString();
}

/// Một khoảng nghỉ dài hơn mức này mở phiên mới.
const Duration chatLogSessionGap = Duration(minutes: 30);

class ChatLogEntry {
  const ChatLogEntry({
    required this.uid,
    required this.session,
    required this.role,
    required this.content,
    required this.createdAt,
    required this.day,
    this.modelUsed,
    this.synced = false,
    this.private = false,
  });

  factory ChatLogEntry.fromRow(Map<String, Object?> row) => ChatLogEntry(
    uid: row['uid'] as String,
    session: row['session'] as String,
    role: row['role'] as String,
    content: row['content'] as String? ?? '',
    createdAt: row['created_at'] as int? ?? 0,
    day: row['day'] as String,
    modelUsed: row['model_used'] as String?,
    private: row['private'] == 1,
    synced: (row['synced'] as int? ?? 0) == 1,
  );

  final String uid;
  final String session;

  /// `user` hoặc `model`.
  final String role;
  final String content;
  final int createdAt;

  /// Ngày theo giờ máy, dạng yyyy-MM-dd (tên tệp trên Drive).
  final String day;
  final String? modelUsed;
  final bool synced;
  final bool private;
}

class ChatLogSession {
  const ChatLogSession({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.count,
    required this.preview,
    required this.pending,
    this.onlyPrivate = false,
    this.privatePreview = false,
  });

  final String id;
  final int startedAt;
  final int endedAt;
  final int count;
  final bool onlyPrivate;
  final bool privatePreview;

  /// Câu đầu của phiên, hoặc câu khớp với từ tìm kiếm.
  final String preview;

  /// Số tin chưa lên Drive.
  final int pending;
}

class ChatLogDelete {
  const ChatLogDelete({
    required this.id,
    required this.session,
    required this.days,
  });

  final int id;
  final String session;
  final List<String> days;
}

class ChatLogCounts {
  const ChatLogCounts({required this.pending, required this.deletes});

  final int pending;
  final int deletes;
}

/// Một lượt đồng bộ. Mất quyền khi hết hạn, kể cả khi chưa có lượt mới.
abstract interface class ChatLogLease {
  static const lifetime = Duration(seconds: 90);

  Future<void> renew();
  Future<bool> claimSession(String session, String destination);
  Future<bool> canWrite(String session);
  Future<void> markSynced(Iterable<String> uids);
  Future<void> completeDelete(int id);
  Future<void> release();
}

abstract interface class ChatLogStore {
  /// Trả về null khi app chính hoặc overlay đang giữ quyền đồng bộ.
  Future<ChatLogLease?> tryAcquireSyncLease();

  /// Các tin chưa lên Drive, cũ trước.
  Future<List<ChatLogEntry>> pendingEntries({
    int limit = 50,
    ChatLogEntry? after,
  });

  /// Các phiên đã xóa trên máy nhưng chưa xóa trên Drive.
  Future<List<ChatLogDelete>> pendingDeletes();

  Future<ChatLogCounts> counts();

  /// Phiên mới trước. [query] tìm có dấu hoặc không dấu.
  Future<List<ChatLogSession>> sessions({String query = '', int limit = 200});

  Future<List<ChatLogEntry>> entries(String session);

  /// Xóa phiên trên máy và xếp lệnh xóa trên Drive. Trả về true khi cuộc trò
  /// chuyện đang hiện trong khung chat cũng bị đổi.
  Future<bool> deleteSession(String session);
}
