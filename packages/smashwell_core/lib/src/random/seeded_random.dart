/// The game's own random generator, so a seed builds the same room for ever.
///
/// This is PCG32 (XSH-RR) by Melissa O'Neill, https://www.pcg-random.org.
/// Its 64-bit state is kept as two 32-bit halves, and no step needs more than
/// 53 bits, so the numbers do not depend on how a platform stores integers.
class SeededRandom {
  /// [seed] and [stream] are 32-bit. Each stream gives a separate sequence for
  /// the same seed.
  SeededRandom(int seed, {int stream = 0})
    : _incrementHigh =
          RangeError.checkValueInInterval(stream, 0, _mask, 'stream') >>> 31,
      _incrementLow = ((stream << 1) | 1) & _mask {
    RangeError.checkValueInInterval(seed, 0, _mask, 'seed');
    _advance();
    final low = _low + seed;
    _low = low & _mask;
    if (low > _mask) _high = (_high + 1) & _mask;
    _advance();
  }

  static const _mask = 0xffffffff;
  static const _range = 0x100000000;

  // The multiplier 6364136223846793005.
  static const _multiplierHigh = 0x5851f42d;
  static const _multiplierLow = 0x4c957f2d;

  final int _incrementHigh;
  final int _incrementLow;
  int _high = 0;
  int _low = 0;

  /// The low 32 bits of a product.
  static int _multiply(int a, int b) =>
      ((((a >>> 16) * b & 0xffff) << 16) + (a & 0xffff) * b) & _mask;

  void _advance() {
    // The low halves give a full 64-bit product, in 16-bit pieces.
    final a0 = _low & 0xffff;
    final a1 = _low >>> 16;
    const b0 = _multiplierLow & 0xffff;
    const b1 = _multiplierLow >>> 16;
    final p00 = a0 * b0;
    final p01 = a0 * b1;
    final p10 = a1 * b0;
    final middle = (p00 >>> 16) + (p01 & 0xffff) + (p10 & 0xffff);
    final low = (((middle & 0xffff) << 16) | (p00 & 0xffff)) + _incrementLow;
    final high =
        a1 * b1 +
        (p01 >>> 16) +
        (p10 >>> 16) +
        (middle >>> 16) +
        _multiply(_low, _multiplierHigh) +
        _multiply(_high, _multiplierLow) +
        _incrementHigh +
        (low > _mask ? 1 : 0);
    _low = low & _mask;
    _high = high & _mask;
  }

  /// A whole number from 0 to 2^32 - 1.
  int nextUint32() {
    final high = _high;
    final low = _low;
    _advance();
    final mixedHigh = high ^ (high >>> 18);
    final mixedLow = low ^ (((high << 14) & _mask) | (low >>> 18));
    final word = ((mixedHigh << 5) & _mask) | (mixedLow >>> 27);
    final turn = high >>> 27;
    return ((word >>> turn) | (word << (32 - turn))) & _mask;
  }

  /// A whole number from 0 up to, but not including, [limit]. Every value is
  /// equally likely. [limit] is at most 2^32.
  int nextInt(int limit) {
    RangeError.checkValueInInterval(limit, 1, _range, 'limit');
    // Drops the lowest few outputs, which would favour small results.
    final reject = _range % limit;
    while (true) {
      final value = nextUint32();
      if (value >= reject) return value % limit;
    }
  }

  /// A number from 0 up to, but not including, 1.
  double nextDouble() => nextUint32() / _range;
}
