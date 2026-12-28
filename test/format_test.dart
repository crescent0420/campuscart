import 'package:campuscart/core/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('money has thousands separators', () {
    expect(money(100), 'RWF 100');
    expect(money(5000000), 'RWF 5,000,000');
  });

  test('B7, B8: the time left is rounded up', () {
    final now = DateTime(2026, 12, 28, 12);
    String left(Duration time) => timeLeft(now.add(time), now: now);
    expect(left(const Duration(days: 60) - const Duration(seconds: 5)), '60 days');
    expect(left(const Duration(hours: 47, minutes: 59)), '48 hours');
    expect(left(const Duration(minutes: 1)), '1 minute');
    expect(left(Duration.zero), 'no time');
  });

  test('B17: dates and hours are in Kigali time, whatever the phone says', () {
    final lateEvening = DateTime.utc(2026, 12, 28, 22, 30);
    expect(shortDate(lateEvening), '29 Dec 2026');
    expect(clock(lateEvening), '00:30');
  });
}
