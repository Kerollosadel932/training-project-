import 'package:hive_flutter/hive_flutter.dart';

/// Encodes a UID into a filesystem-safe, collision-free Hive box suffix.
String encodeHiveUidSuffix(String uid) => uid.codeUnits
    .map((int c) => c.toRadixString(16).padLeft(4, '0'))
    .join();

/// Read-only snapshot of legacy per-user Medicine Hive data.
class LegacyMedicineSnapshot {
  const LegacyMedicineSnapshot({required this.items});
  final List<Map<String, dynamic>> items;
}

/// Read-only snapshot of legacy per-user Audio Hive data.
class LegacyAudioSnapshot {
  const LegacyAudioSnapshot({
    required this.bookStates,
    this.activeBookId,
  });

  final Map<String, Map<String, dynamic>> bookStates;
  final String? activeBookId;
}

/// Abstraction for reading legacy Hive boxes during one-time migration.
abstract class LegacyDataReader {
  Future<LegacyMedicineSnapshot> readMedicines(String uid);
  Future<LegacyAudioSnapshot> readAudioStates(String uid);
}

/// Reads legacy UID-scoped Hive boxes written by the pre-Firestore local
/// repositories without modifying or deleting the original data.
class HiveLegacyData implements LegacyDataReader {
  HiveLegacyData({
    Future<void> Function()? initializeDatabase,
  }) : _initializeDatabase = initializeDatabase ?? Hive.initFlutter;

  static const String medicineRecordKey = 'medicine_records';
  static const int medicineSchemaVersion = 1;

  static const String audioRecordKey = 'audio_user_state';
  static const int audioSchemaVersion = 1;

  final Future<void> Function() _initializeDatabase;
  Future<void>? _initFuture;

  Future<void> _ensureInitialized() async {
    try {
      await (_initFuture ??= _initializeDatabase());
    } catch (_) {
      _initFuture = null;
      rethrow;
    }
  }

  static String medicineBoxName(String uid) =>
      'guidepath_medicines_${encodeHiveUidSuffix(uid)}';

  static String audioBoxName(String uid) =>
      'guidepath_audio_${encodeHiveUidSuffix(uid)}';

  @override
  Future<LegacyMedicineSnapshot> readMedicines(String uid) async {
    if (uid.isEmpty) {
      return const LegacyMedicineSnapshot(items: []);
    }
    await _ensureInitialized();
    final String name = medicineBoxName(uid);
    final bool exists = await Hive.boxExists(name);
    if (!exists) {
      return const LegacyMedicineSnapshot(items: []);
    }
    Box<Map>? box;
    final bool wasOpen = Hive.isBoxOpen(name);
    try {
      box = wasOpen ? Hive.box<Map>(name) : await Hive.openBox<Map>(name);
      final Map? raw = box.get(medicineRecordKey);
      if (raw == null ||
          raw['version'] != medicineSchemaVersion ||
          raw['medicines'] is! List) {
        return const LegacyMedicineSnapshot(items: []);
      }
      final List<Map<String, dynamic>> decoded = (raw['medicines'] as List)
          .whereType<Map>()
          .map((Map value) => Map<String, dynamic>.from(value))
          .where((Map<String, dynamic> map) {
            final Object? id = map['id'];
            return id is String && id.isNotEmpty;
          })
          .toList(growable: false);
      return LegacyMedicineSnapshot(items: decoded);
    } finally {
      if (!wasOpen && box != null && box.isOpen) {
        try {
          await box.close();
        } catch (_) {
          // Best-effort close for read-only migration inspection.
        }
      }
    }
  }

  @override
  Future<LegacyAudioSnapshot> readAudioStates(String uid) async {
    if (uid.isEmpty) {
      return const LegacyAudioSnapshot(bookStates: {});
    }
    await _ensureInitialized();
    final String name = audioBoxName(uid);
    final bool exists = await Hive.boxExists(name);
    if (!exists) {
      return const LegacyAudioSnapshot(bookStates: {});
    }
    Box<Map>? box;
    final bool wasOpen = Hive.isBoxOpen(name);
    try {
      box = wasOpen ? Hive.box<Map>(name) : await Hive.openBox<Map>(name);
      final Map? raw = box.get(audioRecordKey);
      if (raw == null ||
          raw['version'] != audioSchemaVersion ||
          raw['bookStates'] is! Map) {
        return const LegacyAudioSnapshot(bookStates: {});
      }
      final Map rawStates = raw['bookStates'] as Map;
      final Map<String, Map<String, dynamic>> states = {
        for (final MapEntry<dynamic, dynamic> entry in rawStates.entries)
          if (entry.key is String &&
              (entry.key as String).isNotEmpty &&
              entry.value is Map)
            entry.key as String: Map<String, dynamic>.from(entry.value as Map),
      };
      final Object? rawActive = raw['activeBookId'];
      final String? activeBookId =
          rawActive is String && rawActive.isNotEmpty ? rawActive : null;
      return LegacyAudioSnapshot(
        bookStates: states,
        activeBookId: activeBookId,
      );
    } finally {
      if (!wasOpen && box != null && box.isOpen) {
        try {
          await box.close();
        } catch (_) {
          // Best-effort close for read-only migration inspection.
        }
      }
    }
  }
}
