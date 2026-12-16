import 'package:flutter_test/flutter_test.dart';
import 'package:pomoflux/core.dart';

void main() {
  test('split across midnight excluding paused gaps', () {
    final midnight = DateTime(2026, 12, 15).millisecondsSinceEpoch;
    expect(
      splitDays({
        'parts': [
          [midnight - 3000, midnight + 2000, 5000],
          [midnight + 5000, midnight + 6000, 1000],
        ],
      }),
      {'2026-12-14': 3000, '2026-12-15': 3000},
    );
  });
  test('timer formatting', () {
    expect(time(1500000), '25:00');
    expect(time(3601000), '01:00:01');
  });
}
