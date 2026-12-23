import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

/// Published by the author of PCG32, not made by our code:
/// https://github.com/imneme/pcg-c/blob/master/test-high/expected/check-pcg32.out
/// Seed 42, stream 54. Each round draws 6 numbers, 65 coins, 33 dice and a
/// shuffled pack of cards, so later rounds also prove `nextInt`.
const _published = [
  [0xa15c02b7, 0x7b47f409, 0xba1d3330, 0x83d2f293, 0xbfa4784b, 0xcbed606e],
  [0x74ab93ad, 0x1c1da000, 0x494ff896, 0x34462f2f, 0xd308a3e5, 0x0fa83bab],
  [0x39af5f9f, 0x04196b18, 0xc3c3eb28, 0xc076c60c, 0xc693e135, 0xf8f63932],
  [0x55ce6851, 0x97a7726d, 0x17e10815, 0x58007d43, 0x962fb148, 0xb9bb55bd],
  [0xfcef7cd6, 0x1b488b5a, 0xd0daf7ea, 0x1d9a70f7, 0x241a37cf, 0x9a3857b7],
];
const _publishedCoins =
    'HHTTTHTHHHTHTTTHHHHHTTTHHHTHTHTHTTHTTTHHHHHHTTTTHHTTTTTHTTTTTTTHT';
const _publishedDice =
    '3 4 1 1 2 2 3 2 4 3 2 4 3 3 5 2 3 1 3 1 5 1 4 1 5 6 4 6 6 2 6 3 3';

void main() {
  test('the generator matches the published PCG32 outputs', () {
    final random = SeededRandom(42, stream: 54);
    for (final (round, expected) in _published.indexed) {
      expect(
        [for (var i = 0; i < 6; i++) random.nextUint32()],
        expected,
        reason: 'round ${round + 1}',
      );
      final coins = [
        for (var i = 0; i < 65; i++)
          if (random.nextInt(2) == 1) 'H' else 'T',
      ];
      final dice = [for (var i = 0; i < 33; i++) random.nextInt(6) + 1];
      if (round == 0) {
        expect(coins.join(), _publishedCoins);
        expect(dice.join(' '), _publishedDice);
      }
      for (var left = 52; left > 1; left--) {
        random.nextInt(left);
      }
    }
  });

  // Our own outputs, kept so that a rewrite cannot change existing rooms.
  test('the largest seed and stream give the stored outputs', () {
    final random = SeededRandom(0xffffffff, stream: 0xffffffff);
    expect([for (var i = 0; i < 4; i++) random.nextUint32()], _storedLargest);
  });

  test('the same seed and stream repeat, and another stream differs', () {
    List<int> draw(int seed, int stream) {
      final random = SeededRandom(seed, stream: stream);
      return [for (var i = 0; i < 20; i++) random.nextUint32()];
    }

    expect(draw(7, 1), draw(7, 1));
    expect(draw(7, 1), isNot(draw(7, 2)));
    expect(draw(7, 1), isNot(draw(8, 1)));
  });

  test('nextDouble is the next output divided by 2^32', () {
    final random = SeededRandom(42, stream: 54);
    expect(random.nextDouble(), 0xa15c02b7 / 4294967296);
    for (var i = 0; i < 10000; i++) {
      expect(random.nextDouble(), allOf(greaterThanOrEqualTo(0), lessThan(1)));
    }
  });

  test('nextInt gives every value below its limit about equally often', () {
    final random = SeededRandom(1);
    final counts = List.filled(7, 0);
    for (var i = 0; i < 70000; i++) {
      counts[random.nextInt(7)]++;
    }
    expect(counts, everyElement(inInclusiveRange(9500, 10500)));
  });

  test('nextInt accepts limits of 1 and 2^32', () {
    expect(SeededRandom(3).nextInt(1), 0);
    expect(SeededRandom(42, stream: 54).nextInt(4294967296), 0xa15c02b7);
  });

  // Worked out by hand from the published outputs above. With this limit
  // 2^32 mod limit is 0x7fffffff, so the second output, 0x7b47f409, is dropped.
  test('nextInt drops the outputs that would favour small results', () {
    final random = SeededRandom(42, stream: 54);
    expect(
      [for (var i = 0; i < 5; i++) random.nextInt(0x80000001)],
      [
        0xa15c02b7 - 0x80000001,
        0xba1d3330 - 0x80000001,
        0x83d2f293 - 0x80000001,
        0xbfa4784b - 0x80000001,
        0xcbed606e - 0x80000001,
      ],
    );
  });

  // Here 2^32 mod limit is exactly the second output, 0x7b47f409.
  test('nextInt keeps the lowest output that is fair', () {
    final random = SeededRandom(42, stream: 54);
    expect(random.nextInt(0x84b80bf7), 0xa15c02b7 - 0x84b80bf7);
    expect(random.nextInt(0x84b80bf7), 0x7b47f409);
  });

  test('numbers that do not fit in 32 bits are refused', () {
    expect(() => SeededRandom(-1), throwsRangeError);
    expect(() => SeededRandom(4294967296), throwsRangeError);
    expect(() => SeededRandom(0, stream: -1), throwsRangeError);
    expect(() => SeededRandom(0).nextInt(0), throwsRangeError);
    expect(() => SeededRandom(0).nextInt(4294967297), throwsRangeError);
  });
}

const _storedLargest = [2727234612, 3418776703, 1321226237, 2906836531];
