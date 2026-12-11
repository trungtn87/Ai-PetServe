import '../../pet_overlay/state/pet_state.dart';

/// Structured output returned by an [AiBrainProvider].
class AiResponse {
  const AiResponse({
    required this.text,
    this.suggestedMood = PetMood.speaking,
    this.metadata = const <String, dynamic>{},
    this.modelUsed,
    this.isFallbackUsed = false,
    this.isError = false,
    this.errorCode,
  });

  final String text;
  final PetMood suggestedMood;
  final Map<String, dynamic> metadata;
  final String? modelUsed;
  final bool isFallbackUsed;
  final bool isError;
  final String? errorCode;
}
