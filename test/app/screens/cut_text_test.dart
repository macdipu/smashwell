import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smashwell/app/screens/cut_glass.dart';
import 'package:smashwell/app/screens/cut_letters.dart';
import 'package:smashwell/app/screens/cut_text.dart';
import 'package:smashwell/app/screens/glass_name.dart';

import 'harness.dart';

/// What each letter must look like. A # is glass and a . is not; a ? is too
/// close to an edge to say.
const looks = {
  '0': ['?###?', '##?##', '##.##', '##.##', '##.##', '##?##', '?###?'],
  '1': ['?##?.', '?##?.', '.?#?.', '.?#?.', '.?#?.', '??#??', '?####'],
  '2': ['?###?', '##?##', '??.##', '.?##?', '?##?.', '##???', '#####'],
  '3': ['?###?', '##?##', '??.##', '.?##?', '??.##', '##?##', '?###?'],
  '4': ['.?#?.', '.##..', '?#?#?', '##?#?', '#####', '..?#?', '..?#?'],
  '5': ['####?', '##???', '##??.', '#####', '??.##', '##?##', '?###?'],
  '6': ['?###?', '##?##', '##??.', '#####', '##.##', '##?##', '?###?'],
  '7': ['#####', '???##', '..?#?', '..?#?', '..##.', '.?#?.', '.?#?.'],
  '8': ['?###?', '##?##', '##.##', '?###?', '##.##', '##?##', '?###?'],
  '9': ['?###?', '##?##', '##.##', '#####', '.??##', '##?##', '?###?'],
  'A': ['.?#?.', '.###.', '.#?#.', '.#.#.', '?#?#?', '?###?', '#?.?#'],
  'B': ['####?', '##?##', '##.##', '####?', '##.##', '##?##', '####?'],
  'C': ['?###?', '##?##', '##.??', '##...', '##.??', '##?##', '?###?'],
  'D': ['####?', '##?##', '##.##', '##.##', '##.##', '##?##', '####?'],
  'E': ['?####', '##???', '##?..', '####?', '##?..', '##???', '?####'],
  'G': ['?###?', '##?##', '##...', '##?##', '##?##', '##?##', '?###?'],
  'H': ['##.##', '##.##', '##?##', '#####', '##.##', '##.##', '##.##'],
  'I': ['#', '#', '#', '#', '#', '#', '#'],
  'L': ['##?..', '##?..', '##?..', '##?..', '##?..', '##???', '?####'],
  'M': [
    '##?.?##',
    '###.###',
    '###?###',
    '#######',
    '##?#?##',
    '##...##',
    '##...##',
  ],
  'N': ['##.?#', '##??#', '###?#', '#####', '#?###', '#??##', '#?.##'],
  'O': ['?###?', '##?##', '##.##', '##.##', '##.##', '##?##', '?###?'],
  'P': ['####?', '##?##', '##.##', '#####', '##??.', '##...', '##...'],
  'R': ['####?', '##?#?', '##.#?', '####?', '##?#.', '##?#?', '##.##'],
  'S': ['?###?', '##?##', '##???', '?###?', '???##', '##?##', '?###?'],
  'T': ['#####', '??#??', '.?#?.', '.?#?.', '.?#?.', '.?#?.', '.?#?.'],
  'V': ['#?.?#', '?#.#?', '?#.#?', '.#?#.', '.#?#.', '.?#?.', '.?#?.'],
  'W': [
    '##...##',
    '?#.?.#?',
    '?#?#?#?',
    '?#?#?#?',
    '.##?##.',
    '.##?##.',
    '.##.##.',
  ],
  'Y': ['##.##', '?#.#?', '.#?#.', '.?#?.', '.?#?.', '.?#?.', '.?#?.'],
  'm': [
    '.......',
    '.......',
    '######?',
    '#??#??#',
    '#??#??#',
    '#??#??#',
    '#??#??#',
  ],
};

/// The middle of each cell of [looks] that says something, and whether it is
/// glass.
Iterable<(Offset, bool)> cellsOf(String name) sync* {
  final rows = looks[name]!;
  final width = cutLetterWidth(cutLetters[name]!);
  for (final (y, row) in rows.indexed) {
    for (var x = 0; x < row.length; x++) {
      if (row[x] == '?') continue;
      yield (
        Offset(
          (x + 0.5) * width / row.length,
          (y + 0.5) * cutLetterHeight / rows.length,
        ),
        row[x] == '#',
      );
    }
  }
}

Future<ui.Color Function(Offset place)> pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('picture')),
  );
  final (data, width) = (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData();
    final width = image.width;
    image.dispose();
    return (data!, width);
  }))!;
  ui.Color colorAt(Offset place) {
    final at = ((place.dy * 3).floor() * width + (place.dx * 3).floor()) * 4;
    return ui.Color.fromARGB(
      255,
      data.getUint8(at),
      data.getUint8(at + 1),
      data.getUint8(at + 2),
    );
  }

  return colorAt;
}

void main() {
  Future<void> show(
    WidgetTester tester,
    Widget child, {
    double fontScale = 1,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        textScaler: TextScaler.linear(fontScale),
        disableAnimations: true,
        devicePixelRatio: 3,
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: const ValueKey('picture'),
            child: ColoredBox(color: const Color(0xFF000000), child: child),
          ),
        ),
      ),
    ),
  );

  test('every letter has the shape of that letter', () {
    expect(looks.keys, unorderedEquals(cutLetters.keys));
    for (final name in looks.keys) {
      final shape = outlinePath(cutLetters[name]!);
      for (final (place, glass) in cellsOf(name)) {
        expect(shape.contains(place), glass, reason: '$name at $place');
      }
    }
  });

  test('digits are equally wide, so that a counter does not jump', () {
    expect({
      for (final digit in '0123456789'.split(''))
        if (digit != '1') cutLetterWidth(cutLetters[digit]!),
    }, hasLength(1));
  });

  testWidgets('the name is painted with its nine letters', (tester) async {
    await show(
      tester,
      SizedBox(width: 342, child: GlassName(name: l10n.appTitle)),
    );
    final size = tester.getSize(find.byType(GlassName));
    final colorAt = await pixels(tester);
    final checked = {true: 0, false: 0};
    for (final (i, name) in l10n.appTitle.toUpperCase().split('').indexed) {
      final shape = outlinePath(cutLetters[name]!);
      for (final (place, glass) in cellsOf(name)) {
        // The ball, its hole and the long crack are in the middle of the A.
        if (name == 'A' && (place - const Offset(46, 66)).distance < 58) {
          continue;
        }
        // The thickness of the glass is seen just below it, a little to the
        // side.
        const sides = [-6.0, 0.0, 6.0];
        const ups = [6.0, 12.0, 18.0, 24.0];
        if (!glass &&
            ups.any(
              (up) =>
                  sides.any((side) => shape.contains(place - Offset(side, up))),
            )) {
          continue;
        }
        checked[glass] = checked[glass]! + 1;
        final light = colorAt(GlassName.placeOf(i, place, size))
            .computeLuminance();
        expect(
          light,
          glass ? greaterThan(0.18) : lessThan(0.1),
          reason: '$name, letter $i, at $place',
        );
      }
    }
    // Enough of both is left to tell the letters apart.
    expect(checked[true], greaterThan(100));
    expect(checked[false], greaterThan(20));
  });

  testWidgets('a number is painted with its digits', (tester) async {
    await show(tester, const CutText.number('4 m', size: 100));
    final shown = tester.getSize(find.byType(CutText));
    final colorAt = await pixels(tester);
    const unit = 72 / cutLetterHeight;
    for (final (place, glass) in cellsOf('4')) {
      expect(
        colorAt((place + const Offset(9, 9)) * unit).computeLuminance(),
        glass ? greaterThan(0.4) : lessThan(0.4),
        reason: '$place',
      );
    }
    await show(tester, const CutText.number('4 m', size: 100), fontScale: 2);
    expect(tester.getSize(find.byType(CutText)).height, shown.height * 2);
  });

  testWidgets('titles are drawn in capitals and read as written', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final title in [
      l10n.settings,
      l10n.privacy,
      l10n.credits,
      l10n.gameOver,
      l10n.newBestDepth,
      l10n.replayCountsTitle,
    ]) {
      final text = CutText.title(title, size: 32);
      expect(text.isDrawn, isTrue, reason: title);
      await show(tester, text);
      expect(find.bySemanticsLabel(title), findsOneWidget);
      expect(find.byType(Text), findsNothing);
    }
    handle.dispose();
  });

  testWidgets('the font stands in for letters that are not drawn', (
    tester,
  ) async {
    await show(tester, const CutText.title('Réglages', size: 32));
    expect(find.text('Réglages'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
