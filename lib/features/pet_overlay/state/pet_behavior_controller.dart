import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'pet_state.dart';

/// Local (no API) reflex logic: tap, long-press and inactivity sleep.
class PetBehaviorController extends ChangeNotifier {
  PetBehaviorController({
    Random? random,
    this.bubbleDuration = const Duration(seconds: 3),
    this.sleepAfter = const Duration(seconds: 60),
    this.onTapped,
    this.onMoodChanged,
  }) : _random = random ?? Random() {
    _restartSleepTimer();
  }

  static const List<String> tapLines = <String>[
    'Gọi Z à?',
    'Z sẵn sàng nha!',
    'Z đang trực chiến đây~',
    'Nghỉ mắt xíu không? Z nhắc đó!',
    'Có việc gì cứ giao cho Z!',
    'Z đây, Z đây!',
    'Hôm nay làm gì tiếp nè? Bảo Z nha!',
    'Nhớ uống nước đó, Z dặn rồi nha!',
  ];
  static const String wakeLine = 'Ủa, Z dậy rồi nè!';
  static const String listeningLine = 'Z đang nghe...';

  final Random _random;
  final Duration bubbleDuration;
  final Duration sleepAfter;

  /// Called when the user taps the Pet (to forward `petTapped` via bridge).
  final void Function(PetMood mood)? onTapped;

  /// Called whenever a local behaviour changes the mood.
  final void Function(PetMood mood)? onMoodChanged;

  PetState _state = const PetState();
  String? _bubbleText;
  int _bounceCount = 0;
  Timer? _revertTimer;
  Timer? _sleepTimer;
  bool _disposed = false;

  /// Notifies a bounce animation should play (value increments each time).
  final ValueNotifier<int> bounceSignal = ValueNotifier<int>(0);

  PetState get state => _state;
  String? get bubbleText => _bubbleText;
  int get bounceCount => _bounceCount;

  void onTap() {
    final wasSleeping = _state.mood == PetMood.sleeping;
    _cancelRevert();
    _restartSleepTimer();
    if (wasSleeping) {
      _setMood(PetMood.idle);
      _showBubble(wakeLine);
    } else {
      _setMood(PetMood.happy);
      _bounce();
      _showBubble(tapLines[_random.nextInt(tapLines.length)]);
    }
    onTapped?.call(_state.mood);
    _revertTimer = Timer(bubbleDuration, _returnToIdle);
  }

  void onLongPressStart() {
    _cancelRevert();
    _restartSleepTimer();
    _setMood(PetMood.listening);
    _showBubble(listeningLine);
  }

  void onLongPressEnd() {
    _cancelRevert();
    _restartSleepTimer();
    _returnToIdle();
  }

  /// Applies a state pushed from the main app (`setPetState`).
  void applyExternalState(PetState next) {
    _cancelRevert();
    _bubbleText = null;
    _state = next;
    if (next.mood == PetMood.sleeping) {
      _sleepTimer?.cancel();
    } else {
      _restartSleepTimer();
    }
    _notify();
  }

  void _returnToIdle() {
    _revertTimer = null;
    _bubbleText = null;
    if (_state.mood != PetMood.idle) {
      _setMood(PetMood.idle);
    } else {
      _notify();
    }
  }

  void _fallAsleep() {
    _sleepTimer = null;
    _cancelRevert();
    _bubbleText = null;
    _setMood(PetMood.sleeping);
  }

  void _setMood(PetMood mood) {
    final changed = _state.mood != mood;
    _state = _state.copyWith(mood: mood);
    _notify();
    if (changed) onMoodChanged?.call(mood);
  }

  void _showBubble(String text) {
    _bubbleText = text;
    _notify();
  }

  void _bounce() {
    _bounceCount++;
    bounceSignal.value = _bounceCount;
  }

  void _cancelRevert() {
    _revertTimer?.cancel();
    _revertTimer = null;
  }

  void _restartSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = Timer(sleepAfter, _fallAsleep);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _revertTimer?.cancel();
    _sleepTimer?.cancel();
    bounceSignal.dispose();
    super.dispose();
  }
}
