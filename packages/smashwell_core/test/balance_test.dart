import 'dart:convert';
import 'dart:io';

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';

Matcher _refuses(String field, [String? problem]) => throwsA(
  isA<BalanceException>()
      .having((e) => e.field, 'field', field)
      .having((e) => e.problem, 'problem', contains(problem ?? ''))
      .having((e) => '$e', 'text', contains(field)),
);

/// Every path in the file, such as `powerUps.rain.seconds`.
Iterable<String> _paths(Map<String, dynamic> json, [String prefix = '']) =>
    json.entries.expand(
      (entry) => [
        '$prefix${entry.key}',
        if (entry.value case final Map<String, dynamic> group)
          ..._paths(group, '$prefix${entry.key}.'),
      ],
    );

/// A copy of the file with [path] changed by [edit].
Map<String, dynamic> _edited(
  String path,
  void Function(Map<String, dynamic> group, String key) edit,
) {
  final json = balanceJson();
  final keys = path.split('.');
  var group = json;
  for (final key in keys.take(keys.length - 1)) {
    group = group[key] as Map<String, dynamic>;
  }
  edit(group, keys.last);
  return json;
}

Map<String, dynamic> _with(String path, Object? value) =>
    _edited(path, (group, key) => group[key] = value);

void _expectContains(Object? actual, Object? spec, String path) {
  if (spec is Map<String, dynamic>) {
    for (final entry in spec.entries) {
      _expectContains(
        (actual! as Map<String, dynamic>)[entry.key],
        entry.value,
        '$path.${entry.key}',
      );
    }
  } else {
    expect(actual, spec, reason: path);
  }
}

void main() {
  final paths = _paths(balanceJson()).toList();

  test('balance.json holds every value listed in the specs', () {
    final spec = File('../../docs/gameplay.md').readAsStringSync();
    final block = RegExp(r'```json\n([\s\S]*?)```').firstMatch(spec)!.group(1)!;
    _expectContains(balanceJson(), jsonDecode(block), 'balance');

    final balance = Balance.parse(balanceText());
    expect(spec, contains('keeps 60% of its speed'));
    expect(balance.physics.ballSpeedKept, 0.6);
    expect(spec, contains('circle 0.25 m around the aimed line'));
    expect(balance.physics.extraBallSpread, 0.25);
    expect(spec, contains('the second breaks it. The Heart pane needs four'));
    expect(balance.thickPaneHits, 2);
    expect(balance.heartPaneHits, 4);
    expect(
      File('../../docs/ui.md').readAsStringSync(),
      contains('pulses at 5 or fewer'),
    );
    expect(balance.lowBalls, 5);
    expect(
      File('../../docs/levels.md').readAsStringSync(),
      allOf(contains('0.55 from the axis'), contains('its radius, always 0.3')),
    );
    expect(balance.gapDistance, 0.55);
    expect(balance.gapSize, 0.3);
  });

  test('room depth and speed match the world table', () {
    final balance = Balance.parse(balanceText());
    final rows = RegExp(
      r'^\| w(\d\d) \|[^|]*\|[^|]*\| (\d+) \| ([\d.]+) \|',
      multiLine: true,
    ).allMatches(File('../../docs/levels.md').readAsStringSync()).toList();
    expect(rows, hasLength(balance.worldCount + 1));
    for (final row in rows) {
      final world = int.parse(row.group(1)!);
      if (world == 0) {
        expect(balance.endlessSpeed(1), double.parse(row.group(3)!));
        expect(
          balance.endlessSpeed(1) * balance.roomSeconds,
          double.parse(row.group(2)!),
        );
        continue;
      }
      expect(balance.roomDepth(world), double.parse(row.group(2)!));
      expect(
        balance.worldSpeed(world),
        closeTo(double.parse(row.group(3)!), 1e-9),
      );
    }
    expect(() => balance.roomDepth(0), throwsRangeError);
    expect(() => balance.roomDepth(balance.worldCount + 1), throwsRangeError);
  });

  test('budgets, room shares and fairness match docs/levels.md', () {
    final balance = Balance.parse(balanceText());
    final levels = balance.levels;
    final spec = File('../../docs/levels.md').readAsStringSync();
    final rows = RegExp(
      r'^\| (\d+) \| (\d+) \((\d+)\) \| (\d+) \| (\d+) \| (\d+) \|',
      multiLine: true,
    ).allMatches(spec).toList();
    expect(rows, hasLength(balance.worldCount));
    for (final row in rows) {
      final cells = [for (var i = 1; i <= 6; i++) int.parse(row.group(i)!)];
      final budget = levels.budget(cells[0]);
      expect([
        budget.panes,
        budget.thickPanes,
        for (final kind in GemKind.values) budget.gems(kind),
      ], cells.sublist(1));
    }
    expect(levels.budget(0), same(levels.budget(balance.worldCount)));
    expect(() => levels.budget(balance.worldCount + 1), throwsRangeError);
    expect(spec, contains('Half the panes, 25% more gem value'));
    expect(levels.calmPaneFactor, 0.5);
    expect(levels.calmGemValueFactor, 1.25);
    expect(spec, contains('Depth is 8 to 16 m.'));
    expect([levels.leastSegmentDepth, levels.mostSegmentDepth], [8, 16]);
    expect(spec, contains('visible for at least 2.5 s before arrival'));
    expect(levels.visibleSeconds, 2.5);
    expect(spec, contains('no obstacle in the first 3 s'));
    expect(levels.startSeconds, 3);
    expect(spec, contains('no gem within 1 s of it'));
    expect(levels.aloneSeconds, 1);
    expect(spec, contains('two doors are at least 4 s apart'));
    expect(levels.doorGapSeconds, 4);
    expect(spec, contains('at least 1 s before arrival'));
    expect(levels.doorOpenSeconds, 1);
    expect(spec, contains('at least 1.5 s further down'));
    expect(levels.frostedGapSeconds, 1.5);
    expect(spec, contains('within 1 pane and 3 balls of gem value'));
    expect([levels.paneTolerance, levels.gemValueTolerance], [1, 3]);
    expect(spec, contains('then 3 or 4 more times'));
    expect([levels.leastNewRepeats, levels.mostNewRepeats], [3, 4]);
    expect(spec, contains('New element plus those of the last two worlds'));
    expect(levels.mixedWorlds, 2);
    expect(spec, contains('up to 50 times'));
    expect(levels.roomTries, 50);
    expect(spec, contains('a star gem in the last 4 s'));
    expect(levels.endStarSeconds, 4);
    expect(spec, contains('at least 60% of its panes in the lower half'));
    expect(levels.leastPushLateShare, 0.6);
    expect(spec, contains('aims for 67%'));
    expect(levels.pushLateShare, 0.67);
    expect(spec, contains('0.7 of the most that one segment has'));
    expect(levels.paceSlack, 0.7);
  });

  test('the clear view is long enough for R1 at the highest speed', () {
    final balance = Balance.parse(balanceText());
    expect(
      balance.levels.clearView,
      greaterThan(balance.endlessMaxSpeed * balance.levels.visibleSeconds),
    );
  });

  test('a bad ball budget is refused by its position', () {
    void refused(void Function(List<dynamic> budgets) damage, String field) {
      final json = balanceJson();
      damage((json['levels'] as Map)['budgets'] as List);
      expect(() => Balance.fromJson(json), _refuses(field));
    }

    refused((b) => b.removeLast(), 'levels.budgets');
    refused((b) => b[2] = 3, 'levels.budgets[2]');
    refused((b) => (b[2] as Map).remove('jade'), 'levels.budgets[2].jade');
    refused((b) => (b[2] as Map)['ruby'] = 1, 'levels.budgets[2].ruby');
    refused((b) => (b[2] as Map)['panes'] = 0, 'levels.budgets[2].panes');
    // More thick panes than panes.
    refused((b) => (b[2] as Map)['thick'] = 99, 'levels.budgets[2].thick');
  });

  test('every value reaches its own field', () {
    final balance = Balance.fromJson(balanceJson());
    expect(balance.startBalls, 30);
    expect(balance.throwCost, 1);
    expect(balance.crashCost, 8);
    expect(balance.crashGraceSeconds, 1);
    expect(
      [for (final kind in GemKind.values) balance.gemBalls(kind)],
      [3, 6, 12],
    );
    expect(balance.streakLevels, [8, 16, 24]);
    expect(balance.maxThrowsPerSecond, 8);
    expect(balance.continueBalls, 15);
    expect(balance.continueWaitSeconds, 3);
    expect(balance.continueClearSeconds, 3);
    expect(balance.roomSeconds, 30);
    expect(balance.endlessStartSpeed, 12);
    expect(balance.endlessSpeedStep, 0.2);
    expect(balance.endlessMaxSpeed, 12);
    expect(
      [for (final kind in PowerUpKind.values) balance.powerUpSeconds(kind)],
      [5, 6, 5],
    );
    expect(balance.featherSpeedFactor, 0.5);
    expect(balance.burstRadius, 1.5);
    final physics = balance.physics;
    expect(physics.shaftRadius, 3);
    expect(physics.ballRadius, 0.15);
    expect(physics.ballSpeedRelativeToCamera, 30);
    expect(physics.ballGravity, 4);
    expect(physics.ballBounce, 0.4);
    expect(physics.ballLifeSeconds, 3);
    expect(physics.cameraRadius, 0.6);
    expect(physics.breakRadius, 0.9);
    expect(physics.gemRadius, 0.45);
    expect(physics.powerUpRadius, 0.45);
    expect(physics.verticalFovDegrees, 75);
  });

  test('streak of 8, 16 and 24 gives 2, 3 and 4 balls per throw', () {
    final balance = Balance.parse(balanceText());
    expect(
      [
        for (final streak in [0, 7, 8, 15, 16, 23, 24, 99])
          balance.streakLevel(streak),
      ],
      [0, 0, 1, 1, 2, 2, 3, 3],
    );
  });

  group('a missing field is refused by name:', () {
    for (final path in paths) {
      test(path, () {
        final json = _edited(path, (group, key) => group.remove(key));
        expect(() => Balance.fromJson(json), _refuses(path, 'missing'));
      });
    }
  });

  group('a mistyped field is refused by name:', () {
    for (final path in paths) {
      test(path, () {
        for (final wrong in ['3', true, null]) {
          expect(
            () => Balance.fromJson(_with(path, wrong)),
            _refuses(path, 'must be'),
          );
        }
      });
    }
  });

  test('an unknown field is refused by name, at any depth', () {
    for (final path in ['extra', 'gems.ruby', 'physics.x', 'powerUps.rain.y']) {
      expect(() => Balance.fromJson(_with(path, 1)), _refuses(path, 'unknown'));
    }
  });

  group('a value out of range is refused by name:', () {
    for (final path in paths.where(_isNumber)) {
      test('$path below 0', () {
        expect(() => Balance.fromJson(_with(path, -1)), _refuses(path));
      });
    }

    const wrong = <String, List<Object>>{
      'startBalls': [0, 30.5],
      'maxThrowsPerSecond': [0, 61],
      'roomSeconds': [0],
      'endlessMaxSpeed': [11.9],
      'powerUps.feather.speedFactor': [0, 1.1],
      'gapPane.distance': [0, 1],
      // An opening of 0.45 would touch the wall.
      'gapPane.size': [0, 0.45],
      // With 0.2 the camera of 0.6 m would never fit.
      'rotatingPane.size': [0.19, 0.85],
      'rotatingPane.distance': [0, 0.5],
      'rotatingPane.turnBeats': [0, 0.02],
      'beatsPerMinute': [0],
      'door.thickness': [0],
      'door.buttonRadius': [0, 3.0],
      'rods.count': [0, 13, 2.5],
      'rods.radius': [0, 0.6],
      // Rods of 2.28 m would not reach the camera.
      'rods.length': [2.28, 3.0],
      // The camera touches rods that swing by less than 10.9 degrees.
      'rods.swingDegrees': [10.8, 91],
      'rods.swingBeats': [0, 0.02],
      'paneHits.rods': [0],
      // With 0.2 the camera of 0.6 m would never fit.
      'irisPane.size': [0.19, 1],
      'irisPane.blades': [3, 25, 8.5],
      'irisPane.openBeats': [0],
      'irisPane.closedBeats': [0],
      // It would not be fully open or closed.
      'irisPane.moveBeats': [0, 0.02, 1.1],
      'circlingGem.turnBeats': [0, 0.02],
      'windZone.push': [0],
      'linkedPanes.least': [1],
      'linkedPanes.most': [1],
      'levels.firstWorlds.circlingGem': [0, 25],
      'levels.doorOpenSeconds': [0],
      'physics.ballBounce': [1.1],
      'physics.ballSpeedKept': [0, 1.1],
      'physics.ballRadius': [0, 3.0],
      'physics.cameraRadius': [0, 3.0],
      'physics.breakRadius': [0, 3.1],
      'physics.gemRadius': [0, 3.0],
      'physics.powerUpRadius': [0, 3.0],
      'physics.extraBallSpread': [3.0],
      'physics.verticalFovDegrees': [0, 180],
      'levels.segmentDepth.most': [7.9],
      'levels.firstWorlds.door': [0, 99],
      'levels.clearView': [0],
      'levels.narrowestScreen': [0, 1.1],
      'levels.calmRoom.paneFactor': [0],
      'levels.paneTolerance': [0.5],
      'levels.roomTries': [0, 1.5],
      'levels.newRepeats.most': [2],
      'levels.endStarSeconds': [0],
      'levels.pushRoom.leastLateShare': [0.4, 0.8],
      'levels.pushRoom.lateShare': [0.59, 0.76],
      'physics.shaftRadius': [double.nan, double.infinity],
    };
    for (final MapEntry(key: path, value: values) in wrong.entries) {
      for (final value in values) {
        test('$path of $value', () {
          expect(() => Balance.fromJson(_with(path, value)), _refuses(path));
        });
      }
    }
  });

  test('a repeated field is refused by name, at any depth', () {
    void refused(String from, String to, String field) {
      final text = balanceText().replaceFirst(from, to);
      expect(text, isNot(balanceText()));
      expect(() => Balance.parse(text), _refuses(field, 'repeated'));
    }

    refused('"startBalls"', '"startBalls": 30, "startBalls"', 'startBalls');
    refused('"amber"', '"amber": 3, "amber"', 'gems.amber');
    refused(
      '"speedFactor"',
      '"speedFactor": 0.5, "speedFactor"',
      'powerUps.feather.speedFactor',
    );
    refused('"gems"', '"gems": {}, "gems"', 'gems');
    // The same key, written with an escape.
    refused('"jade"', r'"jade": 6, "j\u0061de"', 'gems.jade');
    // Refused even in a field that is not known, inside a list.
    refused('"gems"', '"x": [1, {"y": 1, "y": 2}], "gems"', 'x[1].y');
  });

  test('very long text is refused like any other', () {
    final text = balanceText().replaceFirst('30', '"${'a' * 5000000}"');
    expect(() => Balance.parse(text), _refuses('startBalls', 'must be'));
  });

  test('brackets and quotes inside text are not taken for fields', () {
    // Not a repeat, so it gets as far as the first missing field.
    expect(
      () => Balance.parse(r'{"a": "{\"a\": 1, [", "b": {"a": 1}}'),
      _refuses('startBalls', 'missing'),
    );
  });

  test('a duration shorter than one step is refused by name', () {
    for (final path in [
      'roomSeconds',
      'crashGraceSeconds',
      'continueWaitSeconds',
      'continueClearSeconds',
      'powerUps.feather.seconds',
      'powerUps.burst.seconds',
      'powerUps.rain.seconds',
      'physics.ballLifeSeconds',
    ]) {
      expect(
        () => Balance.fromJson(_with(path, 0.0166)),
        _refuses(path, 'one step'),
        reason: path,
      );
      Balance.fromJson(_with(path, 0.0167));
    }
  });

  test('a wait may be 0, which turns it off', () {
    for (final path in [
      'crashGraceSeconds',
      'continueWaitSeconds',
      'continueClearSeconds',
    ]) {
      Balance.fromJson(_with(path, 0));
    }
  });

  test('a bad list entry is refused by its position', () {
    void refused(String list, List<Object> value, String field) =>
        expect(() => Balance.fromJson(_with(list, value)), _refuses(field));
    refused('streakLevels', [], 'streakLevels');
    refused('streakLevels', [0, 16, 24], 'streakLevels[0]');
    refused('streakLevels', [8, 8, 24], 'streakLevels[1]');
    refused('streakLevels', [8, 16, 24.5], 'streakLevels[2]');
    refused('worldRoomDepths', [], 'worldRoomDepths');
    refused('worldRoomDepths', [
      ...List.filled(11, 120),
      0,
    ], 'worldRoomDepths[11]');
  });

  test('text that is not a JSON object is refused', () {
    for (final text in ['', '{', '[]', '3']) {
      expect(() => Balance.parse(text), throwsA(isA<BalanceException>()));
    }
  });

  test('loaded lists cannot be changed', () {
    final balance = Balance.parse(balanceText());
    expect(() => balance.streakLevels.add(1), throwsUnsupportedError);
  });
}

bool _isNumber(String path) {
  Object? value = balanceJson();
  for (final key in path.split('.')) {
    value = (value! as Map<String, dynamic>)[key];
  }
  return value is num;
}
