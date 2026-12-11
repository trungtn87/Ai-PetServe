/// Message types exchanged between the main app and the overlay isolate.
enum OverlayMessageType {
  ping,
  pong,
  petTapped,
  moodChanged,
  setPetState,
  userPrompt,
  aiReply,
  hideOverlay,
  themeChanged,
  chatUpdated,
  configUpdated,
  custom,
}

/// Typed envelope for messages sent across [OverlayBridge].
class OverlayMessage {
  const OverlayMessage({
    required this.type,
    this.payload = const <String, dynamic>{},
    required this.timestamp,
  });

  factory OverlayMessage.now({
    required OverlayMessageType type,
    Map<String, dynamic> payload = const <String, dynamic>{},
  }) {
    return OverlayMessage(
      type: type,
      payload: payload,
      timestamp: DateTime.now().toUtc(),
    );
  }

  factory OverlayMessage.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String?;
    final type = OverlayMessageType.values.firstWhere(
      (value) => value.name == rawType,
      orElse: () => OverlayMessageType.custom,
    );

    final rawPayload = json['payload'];
    final payload = rawPayload is Map
        ? Map<String, dynamic>.from(rawPayload)
        : const <String, dynamic>{};

    final rawTimestamp = json['timestamp'] as String?;
    final timestamp = rawTimestamp != null
        ? DateTime.tryParse(rawTimestamp)?.toUtc() ?? DateTime.now().toUtc()
        : DateTime.now().toUtc();

    return OverlayMessage(type: type, payload: payload, timestamp: timestamp);
  }

  final OverlayMessageType type;
  final Map<String, dynamic> payload;
  final DateTime timestamp;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'type': type.name,
      'payload': payload,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}
