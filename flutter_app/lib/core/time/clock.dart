/// Injectable clock so time-dependent logic can be tested deterministically.
abstract class Clock {
  DateTime nowUtc();
  DateTime nowLocal() => nowUtc().toLocal();
  int nowEpochMillis() => nowUtc().millisecondsSinceEpoch;
  int nowEpochSeconds() => nowUtc().millisecondsSinceEpoch ~/ 1000;
}

class SystemClock extends Clock {
  SystemClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();
}

class FixedClock extends Clock {
  FixedClock(this._now);

  DateTime _now;

  @override
  DateTime nowUtc() => _now;

  void advance(Duration duration) => _now = _now.add(duration);
  void set(DateTime value) => _now = value.toUtc();
}
