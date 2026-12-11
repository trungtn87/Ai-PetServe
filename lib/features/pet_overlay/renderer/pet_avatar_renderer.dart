import 'package:flutter/widgets.dart';

import '../state/pet_state.dart';

/// Abstraction for rendering the Pet avatar (e.g., placeholder, Rive, Lottie).
abstract interface class PetAvatarRenderer {
  Widget build(BuildContext context, PetState state);
}
