import '../mock/mock_medicines.dart';
import '../models/medicine.dart';

/// In-memory repository holding local mock medicine records and dose state.
class MedicineRepository {
  MedicineRepository({List<Medicine>? initialMedicines})
      : _items = List<Medicine>.from(initialMedicines ?? mockMedicines);

  final List<Medicine> _items;

  List<Medicine> getAll() {
    final List<Medicine> sorted = List<Medicine>.from(_items);
    sorted.sort((a, b) {
      final int aMins = a.effectiveHour * 60 + a.effectiveMinute;
      final int bMins = b.effectiveHour * 60 + b.effectiveMinute;
      return aMins.compareTo(bMins);
    });
    return sorted;
  }

  Medicine? getById(String id) {
    for (final Medicine item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Medicine? getNextDose() {
    for (final Medicine item in getAll()) {
      if (item.status == DoseStatus.upcoming ||
          item.status == DoseStatus.snoozed) {
        return item;
      }
    }
    return null;
  }

  Medicine add({
    required String name,
    required String dose,
    required MedicineFrequency frequency,
    required int hour,
    required int minute,
    String notes = '',
  }) {
    final Medicine created = Medicine(
      id: 'med-${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      dose: dose.trim(),
      frequency: frequency,
      hour: hour,
      minute: minute,
      notes: notes.trim(),
      addedAt: DateTime.now(),
      status: DoseStatus.upcoming,
    );
    _items.add(created);
    return created;
  }

  void update(Medicine updated) {
    final int index = _items.indexWhere((m) => m.id == updated.id);
    if (index == -1) return;
    _items[index] = updated;
  }

  void delete(String id) {
    _items.removeWhere((m) => m.id == id);
  }

  void markTaken(String id, {DateTime? now}) {
    final int index = _items.indexWhere((m) => m.id == id);
    if (index == -1) return;
    final DateTime timestamp = now ?? DateTime.now();
    final String timeText =
        Medicine.formatHourMinute(timestamp.hour, timestamp.minute);
    _items[index] = _items[index].copyWith(
      status: DoseStatus.taken,
      lastTakenLabel: 'Today, $timeText',
      clearSnooze: true,
    );
  }

  void snooze(String id, {int minutes = 10}) {
    final int index = _items.indexWhere((m) => m.id == id);
    if (index == -1) return;
    final Medicine current = _items[index];
    final int totalMinutes =
        (current.effectiveHour * 60 + current.effectiveMinute + minutes) %
            (24 * 60);
    _items[index] = current.copyWith(
      status: DoseStatus.snoozed,
      snoozedHour: totalMinutes ~/ 60,
      snoozedMinute: totalMinutes % 60,
    );
  }

  void skip(String id) {
    final int index = _items.indexWhere((m) => m.id == id);
    if (index == -1) return;
    _items[index] = _items[index].copyWith(
      status: DoseStatus.skipped,
      clearSnooze: true,
    );
  }
}
