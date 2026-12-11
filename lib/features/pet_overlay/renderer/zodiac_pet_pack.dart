import '../state/pet_state.dart';

/// Lightweight description of a zodiac character asset pack.
///
/// Missing moods resolve to `idle`; missing files are handled by the renderer
/// via an image error fallback chain, so the app never crashes.
class ZodiacPetPack {
  const ZodiacPetPack({
    required this.id,
    required this.basePath,
    this.files = defaultFiles,
  });

  static const Map<PetMood, String> defaultFiles = <PetMood, String>{
    PetMood.idle: 'idle.png',
    PetMood.happy: 'happy.png',
    PetMood.sleeping: 'sleeping.png',
    PetMood.thinking: 'thinking.png',
  };

  static const ZodiacPetPack goat2027 = ZodiacPetPack(
    id: '2027_goat',
    basePath: 'assets/pet/2027_goat',
  );

  final String id;
  final String basePath;
  final Map<PetMood, String> files;

  String get idleAsset => '$basePath/${files[PetMood.idle] ?? 'idle.png'}';

  /// Ordered asset candidates for [mood]: dedicated image first, then idle.
  List<String> candidatesFor(PetMood mood) {
    final dedicated = files[mood];
    final result = <String>[];
    if (dedicated != null) result.add('$basePath/$dedicated');
    if (!result.contains(idleAsset)) result.add(idleAsset);
    return result;
  }
}
