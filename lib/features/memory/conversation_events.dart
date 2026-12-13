import 'dart:async';

import '../../core/bridge/overlay_bridge.dart';
import '../../core/bridge/overlay_message.dart';
import 'memory_repository.dart';

class ConversationEvents {
  static final _changes = StreamController<void>.broadcast();
  static Stream<void> get changes => _changes.stream;

  static void changed() => _changes.add(null);

  static Future<void> clear(
    ChatMemoryRepository repository, {
    OverlayBridge? bridge,
  }) async {
    await repository.clearHistory();
    _changes.add(null);
    try {
      await bridge?.send(
        OverlayMessage.now(
          type: OverlayMessageType.chatUpdated,
          payload: {'cleared': true},
        ),
      );
    } catch (_) {}
  }
}
