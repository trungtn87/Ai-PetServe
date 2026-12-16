import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/overlay_constants.dart';
import '../state/pet_state.dart';
import 'pet_avatar_renderer.dart';
import 'placeholder_pet_renderer.dart';
import 'zodiac_pet_pack.dart';

/// Callback reporting asset load success/failure for overlay diagnostics.
typedef ImageStatusCallback = void Function(
  String assetPath,
  bool loaded,
  String? error,
);

/// Image-based renderer with fade/scale mood switching, breathing and bounce.
class AnimatedPetRenderer implements PetAvatarRenderer {
  const AnimatedPetRenderer({
    this.pack = ZodiacPetPack.goat2027,
    this.bounceSignal,
    this.size = OverlayConstants.petSize,
    this.enableBreathing = true,
    this.onImageStatus,
  });

  final ZodiacPetPack pack;

  /// Notifies when a bounce should play (e.g. on tap).
  final Listenable? bounceSignal;
  final double size;
  final bool enableBreathing;
  final ImageStatusCallback? onImageStatus;

  @override
  Widget build(BuildContext context, PetState state) {
    return AnimatedPetAvatar(
      pack: pack,
      mood: state.mood,
      bounceSignal: bounceSignal,
      size: size,
      enableBreathing: enableBreathing,
      onImageStatus: onImageStatus,
    );
  }
}

class AnimatedPetAvatar extends StatefulWidget {
  const AnimatedPetAvatar({
    super.key,
    required this.pack,
    required this.mood,
    this.bounceSignal,
    this.size = OverlayConstants.petSize,
    this.enableBreathing = true,
    this.onImageStatus,
  });

  final ZodiacPetPack pack;
  final PetMood mood;
  final Listenable? bounceSignal;
  final double size;
  final bool enableBreathing;
  final ImageStatusCallback? onImageStatus;

  @override
  State<AnimatedPetAvatar> createState() => _AnimatedPetAvatarState();
}

class _AnimatedPetAvatarState extends State<AnimatedPetAvatar>
    with TickerProviderStateMixin {
  late final AnimationController _breathing = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  late final Animation<double> _breathScale = Tween<double>(
    begin: 1.0,
    end: 1.04,
  ).animate(CurvedAnimation(parent: _breathing, curve: Curves.easeInOut));

  late final Animation<double> _bounceScale = TweenSequence<double>(
    <TweenSequenceItem<double>>[
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.12), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.12, end: 1.0), weight: 60),
    ],
  ).animate(CurvedAnimation(parent: _bounce, curve: Curves.easeOut));

  late final Animation<double> _bounceLift = TweenSequence<double>(
    <TweenSequenceItem<double>>[
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -8.0), weight: 40),
      TweenSequenceItem(tween: Tween(begin: -8.0, end: 0.0), weight: 60),
    ],
  ).animate(CurvedAnimation(parent: _bounce, curve: Curves.easeOut));

  String? _lastReportedKey;

  @override
  void initState() {
    super.initState();
    widget.bounceSignal?.addListener(_playBounce);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBreathing();
  }

  @override
  void didUpdateWidget(AnimatedPetAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bounceSignal != widget.bounceSignal) {
      oldWidget.bounceSignal?.removeListener(_playBounce);
      widget.bounceSignal?.addListener(_playBounce);
    }
    if (oldWidget.mood != widget.mood ||
        oldWidget.enableBreathing != widget.enableBreathing) {
      _syncBreathing();
    }
  }

  /// Breathing only runs while idle; stopped entirely otherwise (battery & reduced motion).
  void _syncBreathing() {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.enableBreathing && !reduceMotion && widget.mood == PetMood.idle) {
      // ~2s cycle: 1s forward + 1s reverse.
      if (!_breathing.isAnimating) _breathing.repeat(reverse: true);
    } else {
      _breathing.stop();
      _breathing.value = 0;
    }
  }

  void _playBounce() {
    if (mounted) _bounce.forward(from: 0);
  }

  void _reportImageStatus(String assetPath, bool loaded, String? error) {
    final key = '$assetPath|$loaded|${error ?? ''}';
    if (_lastReportedKey == key) return;
    _lastReportedKey = key;
    widget.onImageStatus?.call(assetPath, loaded, error);
  }

  @override
  void dispose() {
    widget.bounceSignal?.removeListener(_playBounce);
    _breathing.dispose();
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rawSize =
            (constraints.hasBoundedWidth && constraints.hasBoundedHeight)
            ? math.min(widget.size, constraints.biggest.shortestSide)
            : widget.size;
        final effectiveSize = rawSize > 0 ? rawSize : widget.size;

        return Center(
          child: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[_breathing, _bounce]),
            builder: (context, child) {
              return Transform.translate(
                offset: Offset(0, _bounceLift.value),
                child: Transform.scale(
                  scale: _breathScale.value * _bounceScale.value,
                  child: child,
                ),
              );
            },
            child: SizedBox(
              width: effectiveSize,
              height: effectiveSize,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(
                      begin: 0.92,
                      end: 1.0,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _PetImage(
                  key: ValueKey<PetMood>(widget.mood),
                  candidates: widget.pack.candidatesFor(widget.mood),
                  mood: widget.mood,
                  size: effectiveSize,
                  onImageStatus: _reportImageStatus,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Tries each candidate asset in order, then falls back to the placeholder.
class _PetImage extends StatelessWidget {
  const _PetImage({
    super.key,
    required this.candidates,
    required this.mood,
    required this.size,
    this.onImageStatus,
  });

  final List<String> candidates;
  final PetMood mood;
  final double size;
  final ImageStatusCallback? onImageStatus;

  @override
  Widget build(BuildContext context) {
    return _build(context, 0);
  }

  Widget _build(BuildContext context, int index) {
    if (index >= candidates.length) {
      return PlaceholderPetRenderer(size: size)
          .build(context, PetState(mood: mood));
    }
    final assetPath = candidates[index];
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      cacheWidth: math.max(1, (size * 3).round()),
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (frame != null) {
          onImageStatus?.call(assetPath, true, null);
        }
        return child;
      },
      errorBuilder: (context, error, stackTrace) {
        onImageStatus?.call(assetPath, false, error.toString());
        return _build(context, index + 1);
      },
    );
  }
}
