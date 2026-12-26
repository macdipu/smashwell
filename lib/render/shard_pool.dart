/// One place in a [ShardPool]. Reused, never replaced.
class LiveShard {
  /// The number the caller gave this shard.
  int id = 0;

  /// The pane or gem it came from.
  int pane = 0;

  /// When it broke loose, in seconds.
  double born = 0;
}

/// A fixed number of flying shards. A full pool reuses the oldest one.
///
/// Every shard lives equally long, so the oldest is always the next to go and
/// a ring is enough.
class ShardPool {
  ShardPool({
    required this.capacity,
    required this.lifeSeconds,
    required this.onFreed,
  }) : _ring = List.generate(capacity, (_) => LiveShard(), growable: false);

  final int capacity;
  final double lifeSeconds;

  /// Called with the id of each shard that ends, by age or by reuse.
  final void Function(int id) onFreed;

  final List<LiveShard> _ring;
  int _oldest = 0;
  int _live = 0;

  int get live => _live;

  /// The live shard at [index], the oldest first.
  LiveShard operator [](int index) {
    RangeError.checkValidIndex(index, this, 'index', _live);
    return _ring[(_oldest + index) % capacity];
  }

  void release({required int id, required int pane, required double now}) {
    if (_live == capacity) _dropOldest();
    _ring[(_oldest + _live) % capacity]
      ..id = id
      ..pane = pane
      ..born = now;
    _live++;
  }

  /// Ends every shard that has reached its full life.
  void expire(double now) {
    while (_live > 0 && now - _ring[_oldest].born >= lifeSeconds) {
      _dropOldest();
    }
  }

  void clear() {
    while (_live > 0) {
      _dropOldest();
    }
  }

  void _dropOldest() {
    final id = _ring[_oldest].id;
    _oldest = (_oldest + 1) % capacity;
    _live--;
    onFreed(id);
  }
}
