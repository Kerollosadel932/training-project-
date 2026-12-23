import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../models/medicine.dart';

/// Reactive repository contract for medicine records and dose state.
abstract class MedicineRepository extends ChangeNotifier {
  MedicineRepository.base();

  factory MedicineRepository({List<Medicine>? initialMedicines}) =
      LocalMedicineRepository;

  bool get isReady;
  String? get lastError;

  List<Medicine> getAll();
  Medicine? getById(String id);
  Medicine? getNextDose();

  Future<Medicine> add({
    required String name,
    required String dose,
    required MedicineFrequency frequency,
    required int hour,
    required int minute,
    String notes = '',
  });

  Future<void> update(Medicine updated);
  Future<void> delete(String id);
  Future<void> markTaken(String id, {DateTime? now});
  Future<void> snooze(String id, {int minutes = 10});
  Future<void> skip(String id);

  Future<void> bindUser(String? uid);
  Future<void> clearUser();
}

/// Persists one authenticated user's medicines in that user's own Hive box.
///
/// The database keeps a single versioned snapshot per user. This makes each
/// mutation one Hive write and prevents records from different accounts from
/// sharing an in-memory list or database key.
class LocalMedicineRepository extends MedicineRepository {
  LocalMedicineRepository({
    List<Medicine>? initialMedicines,
    String? Function()? currentUid,
    Future<void> Function()? initializeDatabase,
    Future<void> Function(Box<Map> box, Map<String, dynamic> record)?
        writeRecord,
    DateTime Function()? clock,
  })  : _clock = clock ?? DateTime.now,
        _initialMedicines = initialMedicines == null
            ? null
            : List<Medicine>.unmodifiable(initialMedicines),
        _currentUid =
            currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
        _initializeDatabase = initializeDatabase ?? Hive.initFlutter,
        _writeRecord = writeRecord ?? _defaultWriteRecord,
        super.base();

  static const String _recordKey = 'medicine_records';
  static const int _schemaVersion = 1;

  final List<Medicine>? _initialMedicines;
  final String? Function() _currentUid;
  final DateTime Function() _clock;
  final Future<void> Function() _initializeDatabase;
  final Future<void> Function(Box<Map>, Map<String, dynamic>) _writeRecord;
  final List<Medicine> _items = [];
  Box<Map>? _box;
  String? _activeUid;
  String? _lastError;
  bool _isReady = false;
  int _generation = 0;
  Future<void> _mutationQueue = Future<void>.value();
  Future<void> _bindingQueue = Future<void>.value();
  Future<void>? _databaseInitialization;

  static Future<void> _defaultWriteRecord(
    Box<Map> box,
    Map<String, dynamic> record,
  ) async {
    await box.put(_recordKey, record);
  }

  @override
  bool get isReady => _isReady;

  @override
  String? get lastError => _lastError;

  String _boxName(String uid) =>
      'guidepath_medicines_${uid.codeUnits.map((int c) => c.toRadixString(16).padLeft(4, '0')).join()}';

  String _requiredUid() {
    final String? uid = _currentUid();
    if (!_isReady ||
        uid == null ||
        uid.isEmpty ||
        uid != _activeUid ||
        _box == null) {
      throw StateError('No active authenticated Medicine user.');
    }
    return uid;
  }

  void _assertStillOwner(String uid, int generation, Box<Map> box) {
    if (generation != _generation ||
        uid != _activeUid ||
        _currentUid() != uid ||
        !identical(box, _box) ||
        !box.isOpen) {
      throw StateError('The active Medicine account changed.');
    }
  }

  List<Medicine> _decodeRecord(Map? raw) {
    if (raw == null) return [];
    final Object? version = raw['version'];
    if (version != _schemaVersion || raw['medicines'] is! List) {
      throw const FormatException('Medicine database format is invalid.');
    }
    return (raw['medicines'] as List)
        .whereType<Map>()
        .map((Map value) => Medicine.fromJson(Map<String, dynamic>.from(value)))
        .where((Medicine medicine) => medicine.id.isNotEmpty)
        .toList();
  }

  Map<String, dynamic> _encodeRecord(List<Medicine> medicines) => {
        'version': _schemaVersion,
        'medicines':
            medicines.map((Medicine medicine) => medicine.toJson()).toList(),
      };

  @override
  Future<void> bindUser(String? uid) async {
    final int generation = ++_generation;
    final Box<Map>? oldBox = _box;

    // Clear the previous account's visible/cache state before waiting for I/O.
    _box = null;
    _activeUid = null;
    _items.clear();
    _isReady = false;
    _lastError = null;
    notifyListeners();

    final Future<void> previousBinding = _bindingQueue;
    final Completer<void> bindingComplete = Completer<void>();
    _bindingQueue = bindingComplete.future;

    Box<Map>? opened;
    try {
      await previousBinding;
      await _mutationQueue;
      if (oldBox != null && oldBox.isOpen) await oldBox.close();
      if (generation != _generation || uid == null || uid.isEmpty) return;
      if (_currentUid() != uid) {
        throw _InvalidMedicineUserException(
            'Cannot bind Medicine to a different authenticated user.');
      }
      try {
        await (_databaseInitialization ??= _initializeDatabase());
      } catch (_) {
        _databaseInitialization = null;
        rethrow;
      }
      final Box<Map> openedBox = await Hive.openBox<Map>(_boxName(uid));
      opened = openedBox;
      if (generation != _generation || _currentUid() != uid) {
        await openedBox.close();
        return;
      }

      final Map? record = openedBox.get(_recordKey);
      List<Medicine> loaded = _decodeRecord(record);
      if (record == null && _initialMedicines != null) {
        loaded = List<Medicine>.from(_initialMedicines);
        await _writeRecord(openedBox, _encodeRecord(loaded));
      }

      if (generation != _generation || _currentUid() != uid) {
        await openedBox.close();
        return;
      }
      _box = openedBox;
      _activeUid = uid;
      _items
        ..clear()
        ..addAll(loaded);
      _isReady = true;
      notifyListeners();
    } catch (error) {
      if (opened != null && opened.isOpen && !identical(opened, _box)) {
        try {
          await opened.close();
        } catch (_) {
          // Preserve the original initialization error for the caller.
        }
      }
      if (generation == _generation) {
        _box = null;
        _activeUid = null;
        _items.clear();
        _isReady = false;
        _lastError = 'Medicine data could not be loaded.';
        notifyListeners();
      }
      if (error is _InvalidMedicineUserException) rethrow;
    } finally {
      bindingComplete.complete();
    }
  }

  @override
  Future<void> clearUser() async {
    final int generation = ++_generation;
    final Box<Map>? oldBox = _box;
    _box = null;
    _activeUid = null;
    _items.clear();
    _isReady = false;
    _lastError = null;
    notifyListeners();
    final Future<void> previousBinding = _bindingQueue;
    final Completer<void> bindingComplete = Completer<void>();
    _bindingQueue = bindingComplete.future;
    try {
      await previousBinding;
      await _mutationQueue;
      if (generation == _generation && oldBox != null && oldBox.isOpen) {
        await oldBox.close();
      }
    } finally {
      bindingComplete.complete();
    }
  }

  @override
  List<Medicine> getAll() {
    _requiredUid();
    final DateTime now = _clock();
    final List<Medicine> sorted =
        _items.map((Medicine m) => m.rolledOver(now)).toList();
    sorted.sort((Medicine a, Medicine b) {
      final int aMins = a.effectiveHour * 60 + a.effectiveMinute;
      final int bMins = b.effectiveHour * 60 + b.effectiveMinute;
      return aMins.compareTo(bMins);
    });
    return sorted;
  }

  @override
  Medicine? getById(String id) {
    _requiredUid();
    for (final Medicine item in _items) {
      if (item.id == id) return item.rolledOver(_clock());
    }
    return null;
  }

  @override
  Medicine? getNextDose() {
    for (final Medicine item in getAll()) {
      if (item.status == DoseStatus.upcoming ||
          item.status == DoseStatus.snoozed) {
        return item;
      }
    }
    return null;
  }

  Future<T> _mutate<T>(T Function(List<Medicine> nextItems) operation) {
    final String uid = _requiredUid();
    final Box<Map> box = _box!;
    final int generation = _generation;
    final Future<T> pending = _mutationQueue.then<T>((_) async {
      _assertStillOwner(uid, generation, box);
      final List<Medicine> nextItems = List<Medicine>.from(_items);
      final T result = operation(nextItems);
      try {
        await _writeRecord(box, _encodeRecord(nextItems));
      } catch (_) {
        if (generation == _generation && uid == _activeUid) {
          _lastError = 'Medicine data could not be saved.';
          notifyListeners();
        }
        rethrow;
      }
      _assertStillOwner(uid, generation, box);
      _items
        ..clear()
        ..addAll(nextItems);
      _lastError = null;
      notifyListeners();
      return result;
    });
    _mutationQueue =
        pending.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return pending;
  }

  String _newId() =>
      'med-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32).toRadixString(16)}';

  @override
  Future<Medicine> add({
    required String name,
    required String dose,
    required MedicineFrequency frequency,
    required int hour,
    required int minute,
    String notes = '',
  }) {
    final Medicine created = Medicine(
      id: _newId(),
      name: name.trim(),
      dose: dose.trim(),
      frequency: frequency,
      hour: hour,
      minute: minute,
      notes: notes.trim(),
      addedAt: DateTime.now(),
      status: DoseStatus.upcoming,
    );
    return _mutate<Medicine>((List<Medicine> items) {
      items.add(created);
      return created;
    });
  }

  @override
  Future<void> update(Medicine updated) => _mutate<void>((items) {
        final int index =
            items.indexWhere((Medicine medicine) => medicine.id == updated.id);
        if (index >= 0) items[index] = updated;
      });

  @override
  Future<void> delete(String id) => _mutate<void>((items) {
        items.removeWhere((Medicine medicine) => medicine.id == id);
      });

  @override
  Future<void> markTaken(String id, {DateTime? now}) => _mutate<void>((items) {
        final int index =
            items.indexWhere((Medicine medicine) => medicine.id == id);
        if (index < 0) return;
        final DateTime timestamp = now ?? DateTime.now();
        final String timeText =
            Medicine.formatHourMinute(timestamp.hour, timestamp.minute);
        items[index] = items[index].copyWith(
          status: DoseStatus.taken,
          lastTakenLabel: 'Today, $timeText',
          lastTakenAt: timestamp,
          statusDate: Medicine.dateKey(timestamp),
          clearSnooze: true,
        );
      });

  @override
  Future<void> snooze(String id, {int minutes = 10}) => _mutate<void>((items) {
        final int index =
            items.indexWhere((Medicine medicine) => medicine.id == id);
        if (index < 0) return;
        final Medicine current = items[index].rolledOver(_clock());
        final int rawMinutes =
            current.effectiveHour * 60 + current.effectiveMinute + minutes;
        final int totalMinutes =
            ((rawMinutes % (24 * 60)) + (24 * 60)) % (24 * 60);
        items[index] = current.copyWith(
          status: DoseStatus.snoozed,
          snoozedHour: totalMinutes ~/ 60,
          snoozedMinute: totalMinutes % 60,
          statusDate: Medicine.dateKey(_clock()),
        );
      });

  @override
  Future<void> skip(String id) => _mutate<void>((items) {
        final int index =
            items.indexWhere((Medicine medicine) => medicine.id == id);
        if (index < 0) return;
        items[index] = items[index].copyWith(
          status: DoseStatus.skipped,
          statusDate: Medicine.dateKey(_clock()),
          clearSnooze: true,
        );
      });
}

class _InvalidMedicineUserException extends StateError {
  _InvalidMedicineUserException(super.message);
}
