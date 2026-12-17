import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';

void main() {
  group('DateFormatter Unit Tests', () {
    final sampleDate = DateTime(2026, 3, 5, 14, 7);

    test('formats full dates under all AppDateFormatPreference modes', () {
      expect(
        DateFormatter.formatFull(
          sampleDate,
          format: AppDateFormatPreference.medium,
        ),
        equals('Mar 05, 2026'),
      );
      expect(
        DateFormatter.formatFull(
          sampleDate,
          format: AppDateFormatPreference.ddmmyyyy,
        ),
        equals('05/03/2026'),
      );
      expect(
        DateFormatter.formatFull(
          sampleDate,
          format: AppDateFormatPreference.iso,
        ),
        equals('2026-03-05'),
      );
    });

    test('formats short, time, and combined date-time strings', () {
      expect(DateFormatter.formatShort(sampleDate), equals('Mar 05'));
      expect(DateFormatter.formatTime(sampleDate), equals('2:07 PM'));
      expect(
        DateFormatter.formatDateTime(
          sampleDate,
          format: AppDateFormatPreference.iso,
        ),
        equals('2026-03-05 • 2:07 PM'),
      );
      expect(
        DateFormatter.formatDateTime(
          sampleDate,
          format: AppDateFormatPreference.ddmmyyyy,
        ),
        equals('05/03/2026 • 2:07 PM'),
      );
    });

    test('formats relative dates and falls back to chosen preference beyond 6 days', () {
      final now = DateTime(2026, 3, 10, 22, 30);

      expect(
        DateFormatter.formatRelative(DateTime(2026, 3, 10, 1, 0), now: now),
        equals('Today'),
      );
      expect(
        DateFormatter.formatRelative(DateTime(2026, 3, 9, 23, 59), now: now),
        equals('Yesterday'),
      );
      expect(
        DateFormatter.formatRelative(DateTime(2026, 3, 11, 8, 0), now: now),
        equals('Tomorrow'),
      );
      expect(
        DateFormatter.formatRelative(DateTime(2026, 3, 8, 12, 0), now: now),
        equals('2 days ago'),
      );
      expect(
        DateFormatter.formatRelative(DateTime(2026, 3, 4, 12, 0), now: now),
        equals('6 days ago'),
      );
      expect(
        DateFormatter.formatRelative(
          DateTime(2026, 3, 3, 12, 0),
          now: now,
          format: AppDateFormatPreference.ddmmyyyy,
        ),
        equals('03/03/2026'),
      );
      expect(
        DateFormatter.formatRelative(
          DateTime(2026, 3, 12, 12, 0),
          now: now,
          format: AppDateFormatPreference.iso,
        ),
        equals('2026-03-12'),
      );
    });
  });
}
