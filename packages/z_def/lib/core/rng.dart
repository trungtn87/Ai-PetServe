/// Bộ sinh số giả ngẫu nhiên 32 bit (xorshift32), cùng seed luôn cho cùng dãy.
class SeededRng {
  SeededRng(int seed) : _state = _mix(seed);

  int _state;

  static int _mix(int seed) {
    var x = (seed ^ 0x9E3779B9) & 0xFFFFFFFF;
    if (x == 0) x = 0x6D2B79F5;
    return x;
  }

  int nextUint32() {
    var x = _state;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _state = x & 0xFFFFFFFF;
    return _state;
  }

  /// Số nguyên trong [0, max).
  int nextInt(int max) => nextUint32() % max;

  double nextDouble() => nextUint32() / 4294967296.0;

  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
  }
}
