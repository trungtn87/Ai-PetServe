import '../pet_overlay/state/pet_state.dart';
import 'ai_brain_provider.dart';
import 'models/ai_response.dart';

/// Deterministic mock [AiBrainProvider] for Milestone 0 architecture wiring.
class MockAiBrainProvider implements AiBrainProvider {
  const MockAiBrainProvider();

  @override
  Future<AiResponse> generateReply({
    required String prompt,
    ChatActionContext? actions,
    List<String> contextMemories = const <String>[],
  }) async {
    return AiResponse(
      text: '[Mock AI] Đã nhận: "$prompt"',
      suggestedMood: PetMood.happy,
      metadata: <String, dynamic>{
        'provider': 'mock',
        'memoryCount': contextMemories.length,
      },
    );
  }
}
