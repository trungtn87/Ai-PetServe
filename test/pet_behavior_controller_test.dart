import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/pet_overlay/state/pet_behavior_controller.dart';
import 'package:petserve/features/pet_overlay/state/pet_state.dart';

void main() {
  testWidgets(
    'tap -> happy + bubble + bounce + petTapped, back to idle in 3s',
    (tester) async {
      final taps = <PetMood>[];
      final controller = PetBehaviorController(onTapped: taps.add);

      controller.onTap();
      expect(controller.state.mood, PetMood.happy);
      expect(PetBehaviorController.tapLines, contains(controller.bubbleText));
      expect(controller.bounceCount, 1);
      expect(taps, <PetMood>[PetMood.happy]);

      await tester.pump(const Duration(seconds: 2));
      expect(controller.state.mood, PetMood.happy);

      await tester.pump(const Duration(seconds: 2));
      expect(controller.state.mood, PetMood.idle);
      expect(controller.bubbleText, isNull);
      controller.dispose();
    },
  );

  testWidgets('long press -> listening, release -> idle', (tester) async {
    final controller = PetBehaviorController();

    controller.onLongPressStart();
    expect(controller.state.mood, PetMood.listening);
    expect(controller.bubbleText, PetBehaviorController.listeningLine);

    await tester.pump(const Duration(seconds: 10));
    expect(controller.state.mood, PetMood.listening);

    controller.onLongPressEnd();
    expect(controller.state.mood, PetMood.idle);
    expect(controller.bubbleText, isNull);
    controller.dispose();
  });

  testWidgets('60s inactivity -> sleeping; tap wakes with a line', (
    tester,
  ) async {
    final controller = PetBehaviorController();

    await tester.pump(const Duration(seconds: 59));
    expect(controller.state.mood, PetMood.idle);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.state.mood, PetMood.sleeping);

    controller.onTap();
    expect(controller.state.mood, PetMood.idle);
    expect(controller.bubbleText, PetBehaviorController.wakeLine);
    await tester.pump(const Duration(seconds: 4));
    expect(controller.bubbleText, isNull);
    controller.dispose();
  });

  testWidgets('interaction resets the sleep timer', (tester) async {
    final controller = PetBehaviorController();

    await tester.pump(const Duration(seconds: 50));
    controller.onTap();
    await tester.pump(const Duration(seconds: 50));
    expect(controller.state.mood, isNot(PetMood.sleeping));
    controller.dispose();
  });

  testWidgets('external state overrides mood', (tester) async {
    final controller = PetBehaviorController();

    controller.applyExternalState(const PetState(mood: PetMood.thinking));
    expect(controller.state.mood, PetMood.thinking);
    await tester.pump(const Duration(seconds: 5));
    expect(controller.state.mood, PetMood.thinking);
    controller.dispose();
  });
}
