/// High-level mood/animation states for the floating Pet.
enum PetMood { idle, listening, thinking, speaking, happy, sleeping }

/// Immutable state snapshot rendered by [PetOverlayView].
class PetState {
  const PetState({
    this.mood = PetMood.idle,
    this.statusText,
    this.isVisible = true,
  });

  factory PetState.fromJson(Map<String, dynamic> json) {
    final rawMood = json['mood'] as String?;
    final mood = PetMood.values.firstWhere(
      (value) => value.name == rawMood,
      orElse: () => PetMood.idle,
    );

    return PetState(
      mood: mood,
      statusText: json['statusText'] as String?,
      isVisible: json['isVisible'] as bool? ?? true,
    );
  }

  final PetMood mood;
  final String? statusText;
  final bool isVisible;

  PetState copyWith({PetMood? mood, String? statusText, bool? isVisible}) {
    return PetState(
      mood: mood ?? this.mood,
      statusText: statusText ?? this.statusText,
      isVisible: isVisible ?? this.isVisible,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'mood': mood.name,
      'statusText': statusText,
      'isVisible': isVisible,
    };
  }
}
