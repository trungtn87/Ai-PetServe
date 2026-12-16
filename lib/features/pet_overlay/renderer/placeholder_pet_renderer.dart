import 'package:material_ui/material_ui.dart';

import '../state/pet_state.dart';
import 'pet_avatar_renderer.dart';

/// Simple icon-based renderer; also the last-resort fallback for missing art.
class PlaceholderPetRenderer implements PetAvatarRenderer {
  const PlaceholderPetRenderer({this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context, PetState state) {
    return Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: _colorForMood(state.mood),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
        ),
        child: Icon(_iconForMood(state.mood), color: Colors.white, size: 40),
      ),
    );
  }

  Color _colorForMood(PetMood mood) {
    return switch (mood) {
      PetMood.idle => Colors.indigo,
      PetMood.listening => Colors.teal,
      PetMood.thinking => Colors.amber.shade700,
      PetMood.speaking => Colors.deepPurple,
      PetMood.happy => Colors.pink,
      PetMood.sleeping => Colors.blueGrey,
    };
  }

  IconData _iconForMood(PetMood mood) {
    return switch (mood) {
      PetMood.idle => Icons.pets,
      PetMood.listening => Icons.hearing,
      PetMood.thinking => Icons.psychology,
      PetMood.speaking => Icons.chat_bubble_outline,
      PetMood.happy => Icons.favorite,
      PetMood.sleeping => Icons.bedtime,
    };
  }
}
