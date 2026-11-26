// 契约版本 v1

/// Injectable wall-clock abstraction for deterministic 04:00 rollover and
/// scheduler unit tests.
abstract interface class Clock {
  DateTime now();
}

/// Production clock backed by [DateTime.now].
final class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}
