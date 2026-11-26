// 契约版本 v1

import 'package:mc00_flash/core/clock/clock.dart';

/// Deterministic controllable clock for unit and widget tests.
class FakeClock implements Clock {
  FakeClock([DateTime? initial])
    : _current = initial ?? DateTime(2026, 11, 26, 10, 0);

  DateTime _current;

  @override
  DateTime now() => _current;

  void setNow(DateTime value) {
    _current = value;
  }

  void advance(Duration delta) {
    _current = _current.add(delta);
  }
}
