import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:new_game/features/game/view/game_page.dart';

void main() {
  testWidgets('shows the score HUD over the game', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GamePage()));
    await tester.pump();
    expect(find.byKey(const Key('score_text')), findsOneWidget);
    expect(find.text('Score 0'), findsOneWidget);
  });
}
