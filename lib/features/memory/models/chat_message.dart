/// Speaker role for a persisted chat message.
enum ChatRole { user, model }

/// Single chat turn stored in SQLite `chat_messages` table.
class ChatMessage {
  const ChatMessage({
    this.id,
    this.private = false,
    this.sentNote,
    required this.role,
    required this.content,
    this.modelUsed,
    this.isFallback = false,
    required this.createdAt,
  });

  factory ChatMessage.now({
    required ChatRole role,
    required String content,
    String? modelUsed,
    bool isFallback = false,
    bool private = false,
    String? sentNote,
  }) {
    return ChatMessage(
      role: role,
      private: private,
      sentNote: sentNote,
      content: content,
      modelUsed: modelUsed,
      isFallback: isFallback,
      createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }

  factory ChatMessage.fromMap(Map<String, Object?> map) {
    final rawRole = map['role'] as String?;
    final role = rawRole == ChatRole.model.name
        ? ChatRole.model
        : ChatRole.user;
    final rawFallback = map['is_fallback'];
    final isFallback = rawFallback is int
        ? rawFallback == 1
        : (rawFallback is bool ? rawFallback : false);

    return ChatMessage(
      id: map['id'] as int?,
      private: map['private'] == 1,
      sentNote: map['sent_note'] as String?,
      role: role,
      content: (map['content'] as String?) ?? '',
      modelUsed: map['model_used'] as String?,
      isFallback: isFallback,
      createdAt: (map['created_at'] as int?) ?? 0,
    );
  }

  final int? id;
  final bool private;
  final String? sentNote;
  final ChatRole role;
  final String content;
  final String? modelUsed;
  final bool isFallback;
  final int createdAt;

  ChatMessage copyWith({
    int? id,
    ChatRole? role,
    String? content,
    String? modelUsed,
    bool? isFallback,
    int? createdAt,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      private: private,
      sentNote: sentNote,
      role: role ?? this.role,
      content: content ?? this.content,
      modelUsed: modelUsed ?? this.modelUsed,
      isFallback: isFallback ?? this.isFallback,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      if (id != null) 'id': id,
      'role': role.name,
      if (private) 'private': 1,
      if (sentNote != null) 'sent_note': sentNote,
      'content': content,
      'model_used': modelUsed,
      'is_fallback': isFallback ? 1 : 0,
      'created_at': createdAt,
    };
  }

  /// Formats this message for [AiBrainProvider.generateReply] `contextMemories`.
  String toContextMemory() => private ? '' : '${role.name}: $content';
}
