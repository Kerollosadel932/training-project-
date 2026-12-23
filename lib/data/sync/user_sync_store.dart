import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'hive_legacy_data.dart';

enum SyncOpType { upsert, delete }

/// A single durable offline operation queued for Firestore replay.
class PendingSyncOp {
  const PendingSyncOp({
    required this.type,
    required this.id,
    required this.updatedAtMs,
    this.data,
  });

  final SyncOpType type;
  final String id;
  final int updatedAtMs;
  final Map<String, dynamic>? data;

  Map<String, dynamic> toJson() => {
        'op': type.name,
        'id': id,
        'updatedAtMs': updatedAtMs,
        if (data != null) 'data': data,
      };

  static PendingSyncOp? fromJson(Map<String, dynamic> json) {
    final Object? rawId = json['id'];
    final Object? rawOp = json['op'];
    if (rawId is! String || rawId.isEmpty || rawOp is! String) return null;
    final SyncOpType type =
        rawOp == SyncOpType.delete.name ? SyncOpType.delete : SyncOpType.upsert;
    final int updatedAtMs = (json['updatedAtMs'] as num?)?.toInt() ?? 0;
    final Object? rawData = json['data'];
    return PendingSyncOp(
      type: type,
      id: rawId,
      updatedAtMs: updatedAtMs,
      data: rawData is Map ? Map<String, dynamic>.from(rawData) : null,
    );
  }
}

/// Snapshot of a user's persisted sync state for a single collection domain.
class UserSyncState {
  UserSyncState({
    Map<String, Map<String, dynamic>>? records,
    Map<String, int>? tombstones,
    List<PendingSyncOp>? pendingOps,
    this.migrationCompleted = false,
    this.lastSyncedAtMs,
  })  : records = records ?? {},
        tombstones = tombstones ?? {},
        pendingOps = pendingOps ?? [];

  static const int schemaVersion = 1;

  final Map<String, Map<String, dynamic>> records;
  final Map<String, int> tombstones;
  final List<PendingSyncOp> pendingOps;
  bool migrationCompleted;
  int? lastSyncedAtMs;

  bool hasPendingDelete(String id) => pendingOps
      .any((PendingSyncOp op) => op.id == id && op.type == SyncOpType.delete);

  bool hasPendingUpsert(String id) => pendingOps
      .any((PendingSyncOp op) => op.id == id && op.type == SyncOpType.upsert);

  /// Records a local upsert, replacing any older queued op for the same [id]
  /// and clearing any older tombstone only if explicitly re-created.
  void enqueueUpsert(String id, Map<String, dynamic> data, int updatedAtMs) {
    records[id] = Map<String, dynamic>.from(data);
    tombstones.remove(id);
    pendingOps.removeWhere((PendingSyncOp op) => op.id == id);
    pendingOps.add(PendingSyncOp(
      type: SyncOpType.upsert,
      id: id,
      updatedAtMs: updatedAtMs,
      data: Map<String, dynamic>.from(data),
    ));
  }

  /// Records a durable deletion tombstone and queues a Firestore delete.
  void enqueueDelete(String id, int deletedAtMs) {
    records.remove(id);
    tombstones[id] = deletedAtMs;
    pendingOps.removeWhere((PendingSyncOp op) => op.id == id);
    pendingOps.add(PendingSyncOp(
      type: SyncOpType.delete,
      id: id,
      updatedAtMs: deletedAtMs,
    ));
  }

  /// Marks a queued operation as confirmed by Firestore.
  /// Leaves tombstones intact so stale legacy data never resurrects deletions.
  void acknowledgeOp(PendingSyncOp confirmed) {
    pendingOps.removeWhere(
      (PendingSyncOp op) =>
          op.id == confirmed.id &&
          op.type == confirmed.type &&
          op.updatedAtMs == confirmed.updatedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'version': schemaVersion,
        'records': {
          for (final MapEntry<String, Map<String, dynamic>> entry
              in records.entries)
            entry.key: entry.value,
        },
        'tombstones': tombstones,
        'pendingOps':
            pendingOps.map((PendingSyncOp op) => op.toJson()).toList(),
        'migrationCompleted': migrationCompleted,
        'lastSyncedAtMs': lastSyncedAtMs,
      };

  factory UserSyncState.fromJson(Map? raw) {
    if (raw == null || raw['version'] != schemaVersion) {
      return UserSyncState();
    }
    final Map<String, Map<String, dynamic>> records = {};
    final Object? rawRecords = raw['records'];
    if (rawRecords is Map) {
      for (final MapEntry<dynamic, dynamic> entry in rawRecords.entries) {
        if (entry.key is String &&
            (entry.key as String).isNotEmpty &&
            entry.value is Map) {
          records[entry.key as String] =
              Map<String, dynamic>.from(entry.value as Map);
        }
      }
    }

    final Map<String, int> tombstones = {};
    final Object? rawTombstones = raw['tombstones'];
    if (rawTombstones is Map) {
      for (final MapEntry<dynamic, dynamic> entry in rawTombstones.entries) {
        if (entry.key is String && entry.value is num) {
          tombstones[entry.key as String] = (entry.value as num).toInt();
        }
      }
    }

    final List<PendingSyncOp> pendingOps = [];
    final Object? rawOps = raw['pendingOps'];
    if (rawOps is List) {
      for (final Object? item in rawOps) {
        if (item is Map) {
          final PendingSyncOp? parsed =
              PendingSyncOp.fromJson(Map<String, dynamic>.from(item));
          if (parsed != null) pendingOps.add(parsed);
        }
      }
    }

    return UserSyncState(
      records: records,
      tombstones: tombstones,
      pendingOps: pendingOps,
      migrationCompleted: raw['migrationCompleted'] == true,
      lastSyncedAtMs: (raw['lastSyncedAtMs'] as num?)?.toInt(),
    );
  }
}

/// UID-scoped durable store for local cache, deletion tombstones, pending
/// Firestore operations, and legacy migration state.
abstract class UserSyncStore {
  Future<void> open(String uid);
  Future<void> close();
  Future<UserSyncState> loadState(String domain);
  Future<void> saveState(String domain, UserSyncState state);
}

/// Hive-backed [UserSyncStore] where every authenticated user gets an
/// isolated Hive box: `guidepath_sync_<hex(uid)>`.
class HiveUserSyncStore implements UserSyncStore {
  HiveUserSyncStore({
    this.boxPrefix = 'guidepath_sync',
    Future<void> Function()? initializeDatabase,
  }) : _initializeDatabase = initializeDatabase ?? Hive.initFlutter;

  final String boxPrefix;
  final Future<void> Function() _initializeDatabase;
  Future<void>? _initFuture;
  Box<Map>? _box;
  String? _openUid;

  String boxName(String uid) => '${boxPrefix}_${encodeHiveUidSuffix(uid)}';

  Future<void> _ensureInitialized() async {
    try {
      await (_initFuture ??= _initializeDatabase());
    } catch (_) {
      _initFuture = null;
      rethrow;
    }
  }

  @override
  Future<void> open(String uid) async {
    if (uid.isEmpty) {
      await close();
      return;
    }
    if (_openUid == uid && _box != null && _box!.isOpen) {
      return;
    }
    await close();
    await _ensureInitialized();
    final Box<Map> opened = await Hive.openBox<Map>(boxName(uid));
    _box = opened;
    _openUid = uid;
  }

  @override
  Future<void> close() async {
    final Box<Map>? existing = _box;
    _box = null;
    _openUid = null;
    if (existing != null && existing.isOpen) {
      await existing.close();
    }
  }

  @override
  Future<UserSyncState> loadState(String domain) async {
    final Box<Map>? box = _box;
    if (box == null || !box.isOpen) {
      throw StateError('UserSyncStore is not open.');
    }
    final Map? raw = box.get(domain);
    return UserSyncState.fromJson(raw);
  }

  @override
  Future<void> saveState(String domain, UserSyncState state) async {
    final Box<Map>? box = _box;
    if (box == null || !box.isOpen) {
      throw StateError(
        'UserSyncStore is not open for domain "$domain" '
        '(openUid=$_openUid, boxOpen=${box?.isOpen}).',
      );
    }
    try {
      await box.put(domain, state.toJson());
    } catch (error, stackTrace) {
      debugPrint(
        'HiveUserSyncStore.saveState failed for domain="$domain" '
        'box="${box.name}": $error\n$stackTrace',
      );
      rethrow;
    }
  }
}
