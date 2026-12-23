import 'package:game_engine/game_engine.dart';
import 'package:test/test.dart';

void main() {
  group('Score', () {
    test('adds points', () {
      expect(Score.zero.add(3).add(4), const Score(7));
    });

    test('rejects negative points', () {
      expect(() => Score.zero.add(-1), throwsArgumentError);
    });
  });
}
