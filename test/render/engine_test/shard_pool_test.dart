import 'package:flutter_test/flutter_test.dart';
import 'package:smashwell/render/engine_test/shard_pool.dart';

void main() {
  late List<int> freed;
  late ShardPool pool;

  setUp(() {
    freed = [];
    pool = ShardPool(capacity: 3, lifeSeconds: 1.5, onFreed: freed.add);
  });

  List<int> ids() => [for (var i = 0; i < pool.live; i++) pool[i].id];

  test('a full pool reuses the oldest shard', () {
    for (var id = 0; id < 5; id++) {
      pool.release(id: id, pane: 7, now: id / 10);
    }
    expect(pool.live, 3);
    expect(freed, [0, 1]);
    expect(ids(), [2, 3, 4]);
    expect(pool[0].born, 0.2);
    expect(pool[0].pane, 7);
  });

  test('a shard ends when it has lived its full life, not before', () {
    pool
      ..release(id: 1, pane: 0, now: 0)
      ..release(id: 2, pane: 0, now: 1)
      ..expire(1.49);
    expect(freed, isEmpty);
    pool.expire(1.5);
    expect(freed, [1]);
    expect(ids(), [2]);
    pool.expire(9);
    expect(freed, [1, 2]);
    expect(pool.live, 0);
  });

  test('clear frees every shard once', () {
    pool
      ..release(id: 1, pane: 0, now: 0)
      ..release(id: 2, pane: 0, now: 0)
      ..clear()
      ..clear();
    expect(freed, [1, 2]);
  });

  test('places are reused, not made again', () {
    pool.release(id: 1, pane: 0, now: 0);
    final place = pool[0];
    pool
      ..expire(2)
      ..release(id: 2, pane: 0, now: 2)
      ..release(id: 3, pane: 0, now: 2)
      ..release(id: 4, pane: 0, now: 2)
      ..release(id: 5, pane: 0, now: 2);
    expect([pool[0], pool[1], pool[2]], contains(same(place)));
    expect(() => pool[3], throwsRangeError);
  });
}
