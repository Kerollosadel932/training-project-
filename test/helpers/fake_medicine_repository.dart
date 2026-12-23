import 'package:guidepath/data/mock/mock_medicines.dart';
import 'package:guidepath/data/models/medicine.dart';
import 'package:guidepath/data/repositories/medicine_repository.dart';

class FakeMedicineRepository extends MedicineRepository {
  FakeMedicineRepository({List<Medicine>? medicines})
      : _items = List<Medicine>.from(medicines ?? mockMedicines),
        super.base();

  final List<Medicine> _items;

  @override
  bool get isReady => true;

  @override
  String? get lastError => null;

  @override
  Future<void> bindUser(String? uid) async {}

  @override
  Future<void> clearUser() async {}

  @override
  List<Medicine> getAll() {
    final List<Medicine> result = List<Medicine>.from(_items)
      ..sort((a, b) => (a.effectiveHour * 60 + a.effectiveMinute)
          .compareTo(b.effectiveHour * 60 + b.effectiveMinute));
    return result;
  }

  @override
  Medicine? getById(String id) {
    for (final Medicine medicine in _items) {
      if (medicine.id == id) return medicine;
    }
    return null;
  }

  @override
  Medicine? getNextDose() {
    for (final Medicine medicine in getAll()) {
      if (medicine.status == DoseStatus.upcoming ||
          medicine.status == DoseStatus.snoozed) {
        return medicine;
      }
    }
    return null;
  }

  @override
  Future<Medicine> add({
    required String name,
    required String dose,
    required MedicineFrequency frequency,
    required int hour,
    required int minute,
    String notes = '',
  }) async {
    final DateTime now = DateTime.now();
    final Medicine medicine = Medicine(
      id: 'fake-${now.microsecondsSinceEpoch}',
      name: name.trim(),
      dose: dose.trim(),
      frequency: frequency,
      hour: hour,
      minute: minute,
      notes: notes.trim(),
      addedAt: now,
    );
    _items.add(medicine);
    notifyListeners();
    return medicine;
  }

  @override
  Future<void> update(Medicine updated) async {
    final int index =
        _items.indexWhere((Medicine medicine) => medicine.id == updated.id);
    if (index >= 0) {
      _items[index] = updated;
      notifyListeners();
    }
  }

  @override
  Future<void> delete(String id) async {
    final int count = _items.length;
    _items.removeWhere((Medicine medicine) => medicine.id == id);
    if (_items.length != count) notifyListeners();
  }

  @override
  Future<void> markTaken(String id, {DateTime? now}) async {
    final int index =
        _items.indexWhere((Medicine medicine) => medicine.id == id);
    if (index < 0) return;
    final DateTime timestamp = now ?? DateTime.now();
    _items[index] = _items[index].copyWith(
      status: DoseStatus.taken,
      lastTakenLabel:
          'Today, ${Medicine.formatHourMinute(timestamp.hour, timestamp.minute)}',
      clearSnooze: true,
    );
    notifyListeners();
  }

  @override
  Future<void> snooze(String id, {int minutes = 10}) async {
    final int index =
        _items.indexWhere((Medicine medicine) => medicine.id == id);
    if (index < 0) return;
    final Medicine medicine = _items[index];
    final int total =
        (medicine.effectiveHour * 60 + medicine.effectiveMinute + minutes) %
            1440;
    _items[index] = medicine.copyWith(
      status: DoseStatus.snoozed,
      snoozedHour: total ~/ 60,
      snoozedMinute: total % 60,
    );
    notifyListeners();
  }

  @override
  Future<void> skip(String id) async {
    final int index =
        _items.indexWhere((Medicine medicine) => medicine.id == id);
    if (index < 0) return;
    _items[index] = _items[index].copyWith(
      status: DoseStatus.skipped,
      clearSnooze: true,
    );
    notifyListeners();
  }
}
