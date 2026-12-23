import 'package:flutter_test/flutter_test.dart';
import 'package:guidepath/data/models/medicine.dart';

void main() {
  Medicine base({
    DoseStatus status = DoseStatus.upcoming,
    String? statusDate,
    DateTime? lastTakenAt,
    String? lastTakenLabel,
  }) =>
      Medicine(
        id: 'm1',
        name: 'Vitamin D',
        dose: '1000 IU',
        frequency: MedicineFrequency.onceDaily,
        hour: 8,
        minute: 0,
        addedAt: DateTime(2026, 12, 1),
        status: status,
        statusDate: statusDate,
        lastTakenAt: lastTakenAt,
        lastTakenLabel: lastTakenLabel,
        snoozedHour: status == DoseStatus.snoozed ? 8 : null,
        snoozedMinute: status == DoseStatus.snoozed ? 10 : null,
      );

  group('dateKey and lastTakenText', () {
    test('dateKey pads month and day', () {
      expect(Medicine.dateKey(DateTime(2026, 1, 5)), '2026-01-05');
    });

    test('lastTakenText says Today, Yesterday, or the date', () {
      final DateTime now = DateTime(2026, 12, 21, 9, 0);
      expect(Medicine.lastTakenText(DateTime(2026, 12, 21, 7, 5), now),
          'Today, 7:05 AM');
      expect(Medicine.lastTakenText(DateTime(2026, 12, 20, 23, 59), now),
          'Yesterday, 11:59 PM');
      expect(Medicine.lastTakenText(DateTime(2026, 12, 1, 12, 0), now),
          'Dec 1, 2026, 12:00 PM');
      expect(
          Medicine.lastTakenText(
              DateTime(2025, 12, 31, 0, 0), DateTime(2026, 1, 1, 0, 1)),
          'Yesterday, 12:00 AM');
    });
  });

  group('rolledOver', () {
    final DateTime now = DateTime(2026, 12, 21, 9, 0);

    test('keeps a status set today', () {
      final Medicine m =
          base(status: DoseStatus.taken, statusDate: '2026-12-21');
      expect(m.rolledOver(now).status, DoseStatus.taken);
    });

    test('returns a status from an earlier day to upcoming', () {
      for (final DoseStatus s in [
        DoseStatus.taken,
        DoseStatus.skipped,
        DoseStatus.snoozed,
      ]) {
        final Medicine r =
            base(status: s, statusDate: '2026-12-20').rolledOver(now);
        expect(r.status, DoseStatus.upcoming, reason: '$s');
        expect(r.snoozedHour, isNull);
        expect(r.formattedEffectiveTime, '8:00 AM');
      }
    });

    test('does not roll over legacy records with no status date', () {
      final Medicine m = base(status: DoseStatus.taken);
      expect(m.rolledOver(now).status, DoseStatus.taken);
    });

    test('recomputes the last-taken label from the timestamp', () {
      final Medicine m = base(
        status: DoseStatus.taken,
        statusDate: '2026-12-20',
        lastTakenAt: DateTime(2026, 12, 20, 8, 5),
        lastTakenLabel: 'Today, 8:05 AM',
      );
      expect(m.rolledOver(now).lastTakenLabel, 'Yesterday, 8:05 AM');
    });

    test('keeps a stored label when there is no timestamp', () {
      final Medicine m = base(lastTakenLabel: 'Today, 8:05 AM');
      expect(m.rolledOver(now).lastTakenLabel, 'Today, 8:05 AM');
    });
  });

  group('JSON', () {
    test('round-trips statusDate and lastTakenAt', () {
      final Medicine m = base(
        status: DoseStatus.taken,
        statusDate: '2026-12-21',
        lastTakenAt: DateTime(2026, 12, 21, 8, 5),
      );
      final Medicine back = Medicine.fromJson(m.toJson());
      expect(back.statusDate, '2026-12-21');
      expect(back.lastTakenAt, DateTime(2026, 12, 21, 8, 5));
      expect(back.status, DoseStatus.taken);
    });

    test('reads old records that lack the new fields', () {
      final Medicine back = Medicine.fromJson({
        'id': 'x',
        'name': 'Old',
        'dose': '1',
        'frequency': 'onceDaily',
        'hour': 8,
        'minute': 0,
        'addedAt': '2026-12-01T00:00:00.000',
        'status': 'taken',
      });
      expect(back.statusDate, isNull);
      expect(back.lastTakenAt, isNull);
      expect(back.status, DoseStatus.taken);
    });
  });
}
