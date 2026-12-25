import 'dart:convert';
import 'dart:io';

import 'package:smashwell_core/smashwell_core.dart';
import 'package:test/test.dart';

import 'support/balance_file.dart';
import 'support/well.dart' show balanceWith;

void main() {
  final balance = Balance.parse(balanceText());

  /// A room whose items are placed by the second in which the camera gets to
  /// them. [items] is given the speed.
  LevelRoom timed(
    List<SegmentItem> Function(double speed) items, {
    int world = 4,
    RoomPurpose? purpose = RoomPurpose.practise,
    double? speed,
  }) {
    final fall = speed ?? balance.worldSpeed(world);
    return LevelRoom(
      world: world,
      purpose: purpose,
      speed: fall,
      segments: [
        Segment(
          id: 'test',
          depth: fall * balance.roomSeconds,
          minWorld: 1,
          weight: 1,
          maxPerRoom: 1,
          items: items(fall),
        ),
      ],
    );
  }

  Set<FairnessRule> broken(LevelRoom room, [Balance? rules]) => {
    for (final problem in checkRoom(room, rules ?? balance)) problem.rule,
  };

  void passes(FairnessRule rule, LevelRoom room, [Balance? rules]) =>
      expect(broken(room, rules), isNot(contains(rule)));

  void fails(FairnessRule rule, LevelRoom room, [Balance? rules]) =>
      expect(broken(room, rules), contains(rule));

  ObstacleItem pane(double y, [ObstacleType type = ObstacleType.flatPane]) =>
      ObstacleItem(type: type, y: y);
  DoorItem door(
    double y, {
    required double button,
    double x = 0,
    double z = 0,
  }) => DoorItem(y: y, buttonX: x, buttonY: button, buttonZ: z);
  GemItem gem(double y, [GemKind kind = GemKind.amber]) =>
      GemItem(kind: kind, x: 0, y: y, z: 0);

  /// The game's balance with a part of `levels` or `physics` changed.
  Balance tuned(String part, String field, Object value) {
    final json = balanceJson();
    final group = part == 'physics' ? json : json['levels'] as Map;
    (part.isEmpty ? group : group[part] as Map)[field] = value;
    return Balance.fromJson(json);
  }

  group('whole rooms', () {
    test('the gate 2 room is a fair first room of world 1', () {
      final file = jsonDecode(
        File('../../assets/levels/w01_room.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final room = LevelRoom(
        world: 1,
        purpose: RoomPurpose.meet,
        speed: balance.worldSpeed(1),
        segments: [
          for (final segment in file['segments'] as List)
            Segment.parse(
              jsonEncode(segment),
              file: 'w01_room.json',
              balance: balance,
            ),
        ],
      );
      expect(room.depth, balance.roomDepth(1));
      expect(checkRoom(room, balance), isEmpty);
      expect(checkPurpose(room, balance), isEmpty);
    });

    test('a room of world 4 with doors can be fair', () {
      final room = timed(
        (v) => [
          for (var i = 0; i < 13; i++)
            if (i % 4 == 1)
              door((3 + i * 2) * v, button: (0.5 + i * 2) * v)
            else
              pane((3 + i * 2) * v),
          for (var i = 0; i < 5; i++) gem((4 + i * 2) * v),
          for (var i = 0; i < 4; i++) gem((14 + i * 2) * v, GemKind.jade),
        ],
      );
      expect(checkRoom(room, balance), isEmpty);
    });

    test('a problem names its rule and its place', () {
      final problems = checkRoom(timed((v) => [pane(16)]), balance);
      expect(problems.first.rule, FairnessRule.r2);
      expect('${problems.first}', allOf(startsWith('R2'), contains('16.0 m')));
    });

    test('segments follow each other, and only Endless has no purpose', () {
      final room = LevelRoom(
        world: 0,
        purpose: null,
        speed: 10,
        segments: [
          const Segment.spacer(30),
          Segment(
            id: 'a',
            depth: 10,
            minWorld: 1,
            weight: 1,
            maxPerRoom: 1,
            items: [pane(4)],
          ),
        ],
      );
      expect(room.depth, 40);
      expect([for (final (depth, _) in room.items) depth], [34]);
      for (final (world, purpose) in [
        (0, RoomPurpose.meet),
        (1, null),
        (-1, RoomPurpose.meet),
      ]) {
        expect(
          () => LevelRoom(
            world: world,
            purpose: purpose,
            speed: 10,
            segments: const [],
          ),
          throwsArgumentError,
        );
      }
    });
  });

  group('R1: every obstacle is visible for 2.5 s', () {
    const r1 = FairnessRule.r1;

    test('passes in the clear view, also at the highest speed', () {
      passes(r1, timed((v) => [pane(3 * v), pane(4 * v)]));
      passes(
        r1,
        timed(
          (v) => [pane(3 * v), pane(4 * v)],
          world: 0,
          purpose: null,
          speed: balance.endlessMaxSpeed,
        ),
      );
    });

    test('fails when the clear view is too short for the speed', () {
      LevelRoom at(double speed) => timed((v) => [pane(5 * v)], speed: speed);
      final near = tuned('', 'clearView', 25);
      passes(r1, at(10), near);
      fails(r1, at(10.1), near);
    });

    test('fails just below a door, which is solid until it opens', () {
      LevelRoom after(double seconds) =>
          timed((v) => [door(10 * v, button: 5 * v), pane((10 + seconds) * v)]);
      passes(r1, after(1.5));
      fails(r1, after(1.4));
    });

    test('passes for the one obstacle that a frosted pane hides', () {
      LevelRoom after(double first, double second) => timed(
        (v) => [
          pane(10 * v, ObstacleType.frostedPane),
          pane((10 + first) * v),
          pane((10 + second) * v),
        ],
        world: 7,
      );
      passes(r1, after(1.5, 2.5));
      fails(r1, after(1.4, 2.5));
      fails(r1, after(1.5, 2.4));
    });

    test('does not depend on the order of obstacles at one depth', () {
      LevelRoom room(List<int> order, double next) => timed((v) {
        final items = [
          pane(10 * v, ObstacleType.frostedPane),
          pane(10 * v),
          pane((10 + next) * v),
          pane((10 + next) * v),
        ];
        return [for (final i in order) items[i]];
      }, world: 7);
      for (final order in [
        [0, 1, 2, 3],
        [1, 0, 2, 3],
        [3, 1, 2, 0],
      ]) {
        passes(r1, room(order, 1.5));
        fails(r1, room(order, 1.4));
      }
    });

    test('takes depths that differ only by rounding as one', () {
      passes(
        r1,
        timed(
          (v) => [
            pane(10 * v, ObstacleType.frostedPane),
            pane(10 * v + 1e-12),
            pane(11.5 * v),
          ],
          world: 7,
        ),
      );
    });

    test('sees a door that comes later in the file', () {
      fails(r1, timed((v) => [pane(11 * v), door(10 * v, button: 5 * v)]));
    });
  });

  group('R2: no obstacle in the first 3 s', () {
    const r2 = FairnessRule.r2;

    test('passes from 3 s on, and gems may come sooner', () {
      passes(r2, timed((v) => [gem(v), pane(3 * v)]));
    });

    test('fails just before', () {
      fails(r2, timed((v) => [pane(2.999 * v)]));
    });

    test('fails when the first obstacle comes last in the file', () {
      fails(r2, timed((v) => [pane(10 * v), pane(2 * v)]));
    });
  });

  group('R3: a new obstacle first appears alone', () {
    const r3 = FairnessRule.r3;
    LevelRoom meet(
      SegmentItem Function(double v) other, {
      RoomPurpose purpose = RoomPurpose.meet,
    }) => timed(
      (v) => [
        pane(10 * v, ObstacleType.thickPane),
        other(v),
        // Later ones may have company.
        pane(20 * v, ObstacleType.thickPane),
        gem(20.5 * v),
      ],
      world: 5,
      purpose: purpose,
    );

    test('passes with nothing within 1 s', () {
      passes(r3, meet((v) => gem(9 * v)));
      passes(r3, meet((v) => pane(11 * v)));
    });

    test('fails with a gem, an obstacle or a power-up within 1 s', () {
      fails(r3, meet((v) => gem(9.1 * v)));
      fails(r3, meet((v) => gem(10.9 * v)));
      fails(r3, meet((v) => pane(10.9 * v)));
      fails(r3, meet((v) => pane(10 * v, ObstacleType.thickPane)));
      fails(
        r3,
        meet(
          (v) => PowerUpItem(kind: PowerUpKind.rain, x: 0, y: 9.1 * v, z: 0),
        ),
      );
    });

    test('is only for the first room, and only for what is new', () {
      passes(r3, meet((v) => gem(9.1 * v), purpose: RoomPurpose.practise));
      passes(
        r3,
        timed(
          (v) => [pane(10 * v), gem(9.5 * v)],
          world: 5,
          purpose: RoomPurpose.meet,
        ),
      );
    });
  });

  group('what reaches further down:', () {
    const r1 = FairnessRule.r1;
    const r2 = FairnessRule.r2;
    const r3 = FairnessRule.r3;
    WindZoneItem wind(double from, double to) =>
        WindZoneItem(y: from, height: to - from, turn: 0);
    LinkedPanesItem linked(double from, double to) =>
        LinkedPanesItem(y: from, count: 3, gap: (to - from) / 2);

    test('R3: a first wind zone or linked group is alone from 1 s before its '
        'top to 1 s after its bottom', () {
      for (final (world, make) in [(10, wind), (11, linked)]) {
        LevelRoom meet(double seconds) => timed(
          (v) => [make(10 * v, 11.5 * v), gem(seconds * v)],
          world: world,
          purpose: RoomPurpose.meet,
        );
        for (final seconds in [9.0, 12.5]) {
          passes(r3, meet(seconds));
        }
        for (final seconds in [9.1, 10.5, 11.6, 12.4]) {
          fails(r3, meet(seconds));
        }
      }
    });

    test(
      'R3: a first obstacle comes 1 s or more after the bottom of an earlier '
      'wind zone',
      () {
        // Wind is not new in world 11.
        LevelRoom meet(double seconds) => timed(
          (v) => [wind(8 * v, 9.5 * v), linked(seconds * v, (seconds + 1) * v)],
          world: 11,
          purpose: RoomPurpose.meet,
        );
        passes(r3, meet(10.5));
        fails(r3, meet(10.4));
      },
    );

    test('R3: another first obstacle is not within 1 s of its bottom', () {
      LevelRoom meet(double seconds) => timed(
        (v) => [wind(8 * v, 9.5 * v), pane(seconds * v, ObstacleType.gapPane)],
        world: 19,
        purpose: RoomPurpose.meet,
      );
      passes(r3, meet(10.5));
      fails(r3, meet(10.4));
    });

    test('R1 and R2 count from the top', () {
      passes(r2, timed((v) => [wind(3 * v, 5 * v)], world: 10));
      fails(r2, timed((v) => [wind(2.9 * v, 5 * v)], world: 10));
      // Clear glass and wind hide nothing.
      passes(
        r1,
        timed(
          (v) => [wind(5 * v, 6 * v), linked(6 * v, 7 * v), pane(7.1 * v)],
          world: 12,
        ),
      );
      LevelRoom behind(double seconds) => timed(
        (v) => [
          pane(10 * v, ObstacleType.frostedPane),
          linked((10 + seconds) * v, (11 + seconds) * v),
        ],
        world: 12,
      );
      // It is one obstacle, so all of it may be hidden.
      passes(r1, behind(1.5));
      fails(r1, behind(1.4));
    });
  });

  group('R4: no segment twice in a row', () {
    const r4 = FairnessRule.r4;
    Segment segment(String id) => Segment(
      id: id,
      depth: 10,
      minWorld: 1,
      weight: 1,
      maxPerRoom: 1,
      items: const [],
    );
    LevelRoom of(List<Segment> segments) => LevelRoom(
      world: 1,
      purpose: RoomPurpose.practise,
      speed: 4,
      segments: segments,
    );

    test('passes when another is between, and for spacers', () {
      passes(r4, of([segment('a'), segment('b'), segment('a')]));
      passes(
        r4,
        of([const Segment.spacer(12), const Segment.spacer(3), segment('a')]),
      );
    });

    test('fails when it repeats, also after a spacer', () {
      fails(r4, of([segment('b'), segment('a'), segment('a')]));
      fails(r4, of([segment('a'), const Segment.spacer(3), segment('a')]));
    });
  });

  group('R5: two doors are at least 4 s apart', () {
    const r5 = FairnessRule.r5;
    LevelRoom doors(double seconds) => timed(
      (v) => [
        door((10 + seconds) * v, button: 9 * v),
        pane(11 * v),
        door(10 * v, button: 5 * v),
      ],
    );

    test('passes at 4 s', () => passes(r5, doors(4)));
    test('fails below 4 s', () => fails(r5, doors(3.9)));
  });

  group('R6: a button is visible for 2.5 s and can be hit', () {
    const r6 = FairnessRule.r6;

    test('passes well above its door, in the middle and at the side', () {
      passes(r6, timed((v) => [door(10 * v, button: 8 * v)]));
      passes(r6, timed((v) => [door(10 * v, button: 8 * v, x: 1.5)]));
    });

    test('counts only from the start of the room', () {
      passes(r6, timed((v) => [door(8 * v, button: 2.5 * v)]));
      fails(r6, timed((v) => [door(8 * v, button: 2.4 * v)]));
    });

    test('fails when it leaves the screen too soon', () {
      // It would pass in the middle.
      LevelRoom at(double x) => timed(
        (v) => [door(10 * v, button: 8 * v, x: x)],
        world: 0,
        purpose: null,
        speed: balance.endlessMaxSpeed,
      );
      passes(r6, at(0));
      passes(r6, at(1.2));
      fails(r6, at(1.4));
      fails(r6, at(-1.4));
    });

    test('allows more towards the top and bottom of the tall screen', () {
      LevelRoom at({required double z, double x = 0}) => timed(
        (v) => [door(10 * v, button: 7 * v, x: x, z: z)],
        world: 0,
        purpose: null,
        speed: balance.endlessMaxSpeed,
      );
      passes(r6, at(z: 1.4));
      passes(r6, at(z: -1.4, x: -1.2));
      final near = tuned('', 'clearView', 32);
      passes(r6, at(z: 1.4), near);
      fails(r6, at(z: 1.6), near);
      fails(r6, at(z: -1.6), near);
    });

    test('works for a door in a later segment', () {
      const speed = 5.0;
      LevelRoom after(double seconds) => LevelRoom(
        world: 4,
        purpose: RoomPurpose.practise,
        speed: speed,
        segments: [
          Segment.spacer(seconds * speed),
          Segment(
            id: 'door',
            depth: 5 * speed,
            minWorld: 4,
            weight: 1,
            maxPerRoom: 1,
            items: [door(4 * speed, button: speed)],
          ),
        ],
      );
      passes(r6, after(10));
      // The same segment, too near the start of the room.
      fails(r6, after(1));
    });

    test('fails when another door or a frosted pane hides it', () {
      LevelRoom below(SegmentItem Function(double v) cover, double seconds) =>
          timed(
            (v) => [cover(v), door(16 * v, button: (10 + seconds) * v)],
            world: 7,
          );
      SegmentItem solid(double v) => door(10 * v, button: 5 * v);
      SegmentItem frosted(double v) => pane(10 * v, ObstacleType.frostedPane);
      passes(r6, below(solid, 1.5));
      fails(r6, below(solid, 1.4));
      passes(r6, below(frosted, 2.5));
      fails(r6, below(frosted, 2.4));
    });

    test('counts how far the wind pushes the throw', () {
      LevelRoom windy(double speed, {double x = 0.9}) => timed(
        (v) => [
          WindZoneItem(y: 4 * v, height: 6 * v, turn: 1),
          door(10.7 * v, button: 10 * v, x: x),
        ],
        world: 0,
        purpose: null,
        speed: speed,
      );
      // At every speed that has wind.
      for (var world = 10; world <= balance.worldCount; world++) {
        passes(r6, windy(balance.worldSpeed(world)));
      }
      passes(r6, windy(balance.endlessMaxSpeed));
      // No throw gets through a storm in time.
      final json = balanceJson()..['windZone'] = {'push': 300};
      fails(r6, windy(12), Balance.fromJson(json));
      // The same storm below the button changes nothing.
      passes(
        r6,
        timed(
          (v) => [
            door(10.7 * v, button: 10 * v, x: 0.9),
            WindZoneItem(y: 10 * v, height: v, turn: 1),
          ],
          world: 0,
          purpose: null,
          speed: 12,
        ),
        Balance.fromJson(json),
      );
    });

    group('in wind, a throw', () {
      // Whether some throw hits a button in the middle at 10 s, [early] seconds
      // before which it must be hit.
      bool isHit({
        required double push,
        required double early,
        double x = 0,
        double speed = 12,
        double? ballSpeed,
        double view = 34,
        (double, double) wind = (4, 10),
      }) {
        final json = balanceJson()..['windZone'] = {'push': push};
        (json['levels'] as Map)['clearView'] = view;
        if (ballSpeed != null) {
          (json['physics'] as Map)['ballSpeedRelativeToCamera'] = ballSpeed;
        }
        final room = timed(
          (v) => [
            WindZoneItem(
              y: wind.$1 * v,
              height: (wind.$2 - wind.$1) * v,
              turn: 1,
            ),
            door((11 - early) * v, button: 10 * v, x: x),
          ],
          world: 0,
          purpose: null,
          speed: speed,
        );
        // Not to be mixed up with a button that is not visible for long enough.
        return !checkRoom(
          room,
          Balance.fromJson(json),
        ).any((problem) => problem.problem.startsWith('no throw'));
      }

      test('must hit early enough for the door', () {
        // Only flights of 0.2 s or more do, and the wind is too strong for
        // them.
        expect(isHit(push: 400, early: 0.3), isFalse);
        expect(isHit(push: 400, early: 0), isTrue);
        expect(isHit(push: 100, early: 0.3), isTrue);
      });

      test('is made before the button leaves the view', () {
        // From then on it is 2.7 m away, too far for this wind.
        expect(isHit(push: 300, early: 0, x: 0.9), isFalse);
        expect(isHit(push: 300, early: 0), isTrue);
        expect(isHit(push: 15, early: 0, x: 0.9), isTrue);
      });

      test('is made once the button is in view', () {
        // The ball is hardly faster than the camera. It needs 2.8 s and a throw
        // from 36 m away.
        bool slow(double view) => isHit(
          push: 0.01,
          early: 0.8,
          speed: 10,
          ballSpeed: 12.86,
          view: view,
        );
        expect(slow(34), isFalse);
        expect(slow(40), isTrue);
      });

      test('stays off the wall on its way', () {
        // Only flights of 0.9 s are early enough, and they go 4 m out.
        expect(isHit(push: 40, early: 0.89, view: 60), isFalse);
        expect(isHit(push: 40, early: 0.86, view: 60), isTrue);
      });

      test('is not changed by wind that ends before the button can be '
          'seen', () {
        // It is seen from 7.2 s on.
        expect(isHit(push: 300, early: 0, x: 0.9, wind: (4, 7.1)), isTrue);
        expect(isHit(push: 300, early: 0, x: 0.9, wind: (4, 7.3)), isFalse);
      });
    });

    test('fails when a hit in the last second is all that is left', () {
      // Solid until 9 s, then seen for 2.5 s up to 1 s before its own door.
      LevelRoom second(double at) => timed(
        (v) => [
          door(10 * v, button: 5 * v),
          door(at * v, button: (at - 0.1) * v),
        ],
      );
      passes(r6, second(12.5));
      fails(r6, second(12.4));
    });

    test('fails when no throw gets there in time', () {
      final room = timed((v) => [door(10 * v, button: 8 * v, x: 1.5)]);
      Balance ball({required double speed, required double range}) =>
          balanceWith(
            physics: {
              'ballSpeedRelativeToCamera': speed,
              'ballLifeSeconds': range / speed,
            },
          );
      passes(r6, room, ball(speed: 30, range: 5));
      // Less than the way to the side.
      fails(r6, room, ball(speed: 30, range: 1.2));
      // Far enough only once the button has left the screen.
      fails(r6, room, ball(speed: 30, range: 1.6));
      // Far enough, but it lands long after the button is passed.
      fails(r6, room, ball(speed: 2, range: 200));
    });

    test('the way to the button counts both directions across', () {
      final room = timed((v) => [door(10 * v, button: 8 * v, z: 1.5)]);
      // On screen until 1.95 m above it, which is 2.46 m away.
      fails(r6, room, tuned('physics', 'ballLifeSeconds', 2.4 / 30));
      passes(r6, room, tuned('physics', 'ballLifeSeconds', 2.5 / 30));
    });
  });

  group('R7: panes and gems match the budget', () {
    const r7 = FairnessRule.r7;

    /// [amber] gems and one star less or more would be 3 and 12 balls.
    LevelRoom filled({
      required int panes,
      required int amber,
      int thick = 0,
      int world = 1,
      RoomPurpose? purpose = RoomPurpose.test,
      List<SegmentItem> extra = const [],
    }) => timed(
      (v) => [
        for (var i = 0; i < panes; i++)
          pane(
            20.0 + i,
            i < thick ? ObstacleType.thickPane : ObstacleType.flatPane,
          ),
        for (var i = 0; i < amber; i++) gem(20.5 + i),
        ...extra,
      ],
      world: world,
      purpose: purpose,
    );

    test('passes within 1 pane and 3 balls', () {
      for (final panes in [7, 8, 9]) {
        for (final amber in [9, 10, 11]) {
          passes(r7, filled(panes: panes, amber: amber));
        }
      }
    });

    test('fails outside', () {
      fails(r7, filled(panes: 6, amber: 10));
      fails(r7, filled(panes: 10, amber: 10));
      fails(r7, filled(panes: 8, amber: 8));
      fails(r7, filled(panes: 8, amber: 12));
    });

    test('counts thick panes on their own too', () {
      // World 5: 14 panes, 3 of them thick, and 48 balls.
      LevelRoom room(int thick) =>
          filled(panes: 14, thick: thick, amber: 16, world: 5);
      for (final thick in [2, 3, 4]) {
        passes(r7, room(thick));
      }
      fails(r7, room(1));
      fails(r7, room(5));
    });

    test('a calm room has half the panes and 25% more gem value', () {
      // World 1: 4 panes and 37.5 balls.
      LevelRoom room(int panes, int amber) =>
          filled(panes: panes, amber: amber, purpose: RoomPurpose.calm);
      passes(r7, room(4, 12));
      passes(r7, room(5, 13));
      fails(r7, room(8, 10));
      fails(r7, room(4, 11));
      fails(r7, room(4, 14));
    });

    test('a calm room has half the thick panes', () {
      // World 5: 7 panes, 1.5 of them thick, and 60 balls.
      LevelRoom room(int thick) => filled(
        panes: 7,
        thick: thick,
        amber: 20,
        world: 5,
        purpose: RoomPurpose.calm,
      );
      passes(r7, room(1));
      passes(r7, room(2));
      fails(r7, room(0));
      fails(r7, room(3));
    });

    test('Endless uses the budget of world 24', () {
      // 24 panes, 9 of them thick, and 69 balls.
      LevelRoom room(int amber) => timed(
        (v) => [
          for (var i = 0; i < 24; i++)
            pane(
              40.0 + i,
              i < 9 ? ObstacleType.thickPane : ObstacleType.flatPane,
            ),
          for (var i = 0; i < amber; i++) gem(40.5 + i),
        ],
        world: 0,
        purpose: null,
        speed: balance.endlessStartSpeed,
      );
      for (final amber in [22, 23, 24]) {
        passes(r7, room(amber));
      }
      fails(r7, room(21));
      fails(r7, room(25));
    });

    test('wind is no pane, and the Heart pane brings a star gem', () {
      LevelRoom room(List<SegmentItem> extra) =>
          filled(panes: 20, thick: 7, amber: 19, world: 12, extra: extra);
      passes(r7, room([]));
      passes(
        r7,
        room([
          for (var i = 0; i < 5; i++) pane(60.0 + i, ObstacleType.windZone),
        ]),
      );
      // A linked group counts as one, however many panes it has.
      LevelRoom linkedFor(int panes) => filled(
        panes: panes,
        thick: 7,
        amber: 19,
        world: 12,
        extra: const [LinkedPanesItem(y: 60, count: 4, gap: 2)],
      );
      passes(r7, linkedFor(20));
      fails(r7, linkedFor(21));
      final heart = pane(70, ObstacleType.heartPane);
      passes(r7, room([heart, gem(69, GemKind.star)]));
      fails(r7, room([heart]));
      fails(r7, room([gem(69, GemKind.star)]));
    });
  });
}
