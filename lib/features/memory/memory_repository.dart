import 'interpreter_mode.dart';
import 'models/chat_message.dart';

/// Single memory item stored for AI context and user personalization.
class MemoryEntry {
  const MemoryEntry({
    required this.id,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String content;
  final DateTime createdAt;
}

/// Contract for persisting and querying Petserve memory entries.
abstract interface class MemoryRepository {
  Future<void> save(MemoryEntry entry);

  Future<List<MemoryEntry>> getRecent({int limit = 10});

  Future<void> clear();
}

/// Extended [MemoryRepository] contract for Milestone 3 chat persistence.
abstract interface class ChatMemoryRepository implements MemoryRepository {
  Future<ChatMessage> insertMessage(ChatMessage message);

  Future<List<ChatMessage>> getRecentMessages({int limit = 10});

  Future<List<ChatMessage>> getAllMessages({int limit = 50});

  Future<void> clearHistory();
  Future<int> countMessages();
  Future<(int, int)> revision();
  Future<ConversationSnapshot> readConversation({int limit = 50});

  /// Read the visible turns and the ten latest non-private turns atomically.
  Future<ConversationSnapshot> forReply();
  Future<ChatMessage?> insertMessageIfSession(ChatMessage message, int session);
}

class ConversationSnapshot {
  const ConversationSnapshot(
    this.session,
    this.messages,
    this.lastInsertedId, [
    this.interpreter,
    this.contextMemories = const [],
  ]);
  final List<String> contextMemories;
  final String? interpreter;
  final int lastInsertedId;
  final int session;
  final List<ChatMessage> messages;
}

/// Ephemeral in-memory [MemoryRepository] for Milestone 0 & tests.
class InMemoryRepository implements MemoryRepository {
  final List<MemoryEntry> _entries = <MemoryEntry>[];

  @override
  Future<void> save(MemoryEntry entry) async {
    _entries.add(entry);
  }

  @override
  Future<List<MemoryEntry>> getRecent({int limit = 10}) async {
    if (_entries.isEmpty) {
      return const <MemoryEntry>[];
    }
    final start = _entries.length > limit ? _entries.length - limit : 0;
    return List<MemoryEntry>.unmodifiable(_entries.sublist(start).reversed);
  }

  @override
  Future<void> clear() async {
    _entries.clear();
  }
}

/// Ephemeral in-memory [ChatMemoryRepository] for widget tests without SQLite.
class InMemoryChatRepository implements ChatMemoryRepository {
  final List<ChatMessage> _messages = <ChatMessage>[];
  int _nextId = 1;
  int _session = 0;
  String? _interpreter;

  @override
  Future<int> countMessages() async => _messages.length;

  @override
  Future<(int, int)> revision() async =>
      (_session, _messages.lastOrNull?.id ?? 0);

  @override
  Future<ConversationSnapshot> forReply() => _snapshot(10, forReply: true);

  @override
  Future<ConversationSnapshot> readConversation({int limit = 50}) =>
      _snapshot(limit);

  Future<ConversationSnapshot> _snapshot(
    int limit, {
    bool forReply = false,
  }) async {
    final start = (_messages.length - limit).clamp(0, _messages.length);
    return ConversationSnapshot(
      _session,
      List.unmodifiable(_messages.sublist(start)),
      _messages.lastOrNull?.id ?? 0,
      _interpreter,
      forReply
          ? _messages.reversed
                .where((m) => !m.private)
                .take(10)
                .map((m) => m.toContextMemory())
                .toList()
                .reversed
                .toList()
          : const [],
    );
  }

  @override
  Future<ChatMessage?> insertMessageIfSession(
    ChatMessage message,
    int session,
  ) async {
    if (session != _session) return null;
    return insertMessage(message);
  }

  @override
  Future<ChatMessage> insertMessage(ChatMessage message) async {
    final stored = message.copyWith(id: _nextId++);
    _messages.add(stored);
    if (message.role == ChatRole.user) {
      _interpreter = InterpreterMode.after(_interpreter, message.content);
    }
    return stored;
  }

  @override
  Future<List<ChatMessage>> getRecentMessages({int limit = 10}) async {
    if (_messages.isEmpty || limit <= 0) return const <ChatMessage>[];
    final start = _messages.length > limit ? _messages.length - limit : 0;
    return List<ChatMessage>.unmodifiable(_messages.sublist(start));
  }

  @override
  Future<List<ChatMessage>> getAllMessages({int limit = 50}) async {
    return getRecentMessages(limit: limit);
  }

  @override
  Future<void> clearHistory() async {
    _messages.clear();
    _session++;
    _interpreter = null;
  }

  @override
  Future<void> save(MemoryEntry entry) async {
    await insertMessage(
      ChatMessage(
        role: ChatRole.user,
        content: entry.content,
        createdAt: entry.createdAt.toUtc().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  Future<List<MemoryEntry>> getRecent({int limit = 10}) async {
    return _messages.reversed
        .where((m) => !m.private)
        .take(limit)
        .map(
          (m) => MemoryEntry(
            id: '${m.id ?? 0}',
            content: m.toContextMemory(),
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              m.createdAt,
              isUtc: true,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> clear() => clearHistory();
}
