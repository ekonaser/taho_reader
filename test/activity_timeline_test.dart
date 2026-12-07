import 'package:flutter_test/flutter_test.dart';
import 'package:taho_reader/activity_timeline.dart';

void main() {
  test(
    'buildActivityLogEventTimeRange converts offsets into actual timestamps',
    () {
      final windowStart = DateTime(2024, 1, 1, 0, 0);

      final range = buildActivityLogEventTimeRange(
        windowStart: windowStart,
        startOffsetMinutes: 60,
        endOffsetMinutes: 180,
      );

      expect(range.start, DateTime(2024, 1, 1, 1, 0));
      expect(range.end, DateTime(2024, 1, 1, 3, 0));
    },
  );
}
