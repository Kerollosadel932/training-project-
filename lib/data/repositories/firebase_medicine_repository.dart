import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/medicine.dart';
import '../sync/firestore_cloud_collection.dart';
import '../sync/hive_legacy_data.dart';
import '../sync/user_sync_store.dart';
import 'medicine_repository.dart';

/// Production [MedicineRepository] backed by Cloud Firestore at
/// `users/{uid}/medicines/{medicineId}` with:
/// - UID-scoped local cache, durable deletion tombstones, and a persistent
///   pending-operation queue via [UserSyncStore].
/// - One-time safe migration from legacy Hive boxes via [LegacyDataReader]
///   that never overwrites cloud records or resurrects deleted medicines.
/// - Real-time snapshot synchronization with strict UID/generation isolation.
class FirebaseMedicineRepository extends MedicineRepository {
  FirebaseMedicineRepository({
    FirebaseFirestore? firestore,
    CloudCollection? cloudCollection,
    UserSyncStore? syncStore,
    LegacyDataReader? legacyData,
    String? Function()? currentUid,
    DateTime Function()? clock,
  })  : _cloud = cloudCollection ??
            FirestoreCloudCollection(
              collectionName: collectionName,
              firestore: firestore,
            ),
        _syncStore = syncStore ??
            HiveUserSyncStore(boxPrefix: 'guidepath_sync_medicines'),
        _legacyData = legacyData ?? HiveLegacyData(),
        _currentUid =
            currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
        _clock = clock ?? DateTime.now,
        super.base();

  static const String collectionName = 'medicines';
  static const String _syncDomain = 'medicines';

  final CloudCollection _cloud;
  final UserSyncStore _syncStore;
  final LegacyDataReader _legacyData;
  final String? Function() _currentUid;
  final DateTime Function() _clock;

  final List<Medicine> _items = [];
  UserSyncState _syncState = UserSyncState();
  StreamSubscription<Map<String, Map<String, dynamic>>>? _subscription;
  String? _activeUid;
  String? _lastError;
  bool _isReady = false;
  int _generation = 0;
  bool _disposed = false;
  Future<void> _bindingQueue = Future<void>.value();
  Future<void> _mutationQueue = Future<void>.value();
  Future<void>? _flushInFlight;

  @override
  bool get isReady => _isReady;

  @override
  String? get lastError => _lastError;

  String _requiredUid() {
    final String? uid = _currentUid();
    if (!_isReady || uid == null || uid.isEmpty || uid != _activeUid) {
      throw StateError('No active authenticated Medicine user.');
    }
    return uid;
  }

  void _assertStillOwner(String uid, int generation) {
    if (_disposed ||
        generation != _generation ||
        uid != _activeUid ||
        _currentUid() != uid) {
      throw StateError('The active Medicine account changed.');
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Medicine _decodeMedicine(String docId, Map<String, dynamic> data) {
    return Medicine.fromJson({
      ...data,
      'id': (data['id'] is String && (data['id'] as String).isNotEmpty)
          ? data['id']
          : docId,
    });
  }

  Map<String, dynamic> _encodeMedicine(Medicine medicine, DateTime updatedAt) {
    final Medicine stamped = medicine.copyWith(updatedAt: updatedAt);
    return {
      'id': stamped.id,
      'name': stamped.name,
      'dose': stamped.dose,
      'frequency': stamped.frequency.name,
      'hour': stamped.hour.clamp(0, 23),
      'minute': stamped.minute.clamp(0, 59),
      'notes': stamped.notes,
      'addedAt': stamped.addedAt.toIso8601String(),
      'status': stamped.status.name,
      'lastTakenLabel': stamped.lastTakenLabel,
      'snoozedHour': stamped.snoozedHour?.clamp(0, 23),
      'snoozedMinute': stamped.snoozedMinute?.clamp(0, 59),
      'statusDate': stamped.statusDate,
      'lastTakenAt': stamped.lastTakenAt?.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  int _recordTimestampMs(Map<String, dynamic> data) {
    final Object? raw = data['updatedAt'];
    if (raw is int) return raw;
    if (raw is String) {
      final DateTime? parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed.millisecondsSinceEpoch;
    }
    if (raw is DateTime) return raw.millisecondsSinceEpoch;
    final Object? added = data['addedAt'];
    if (added is int) return added;
    if (added is String) {
      final DateTime? parsed = DateTime.tryParse(added);
      if (parsed != null) return parsed.millisecondsSinceEpoch;
    }
    return 0;
  }

  List<Medicine> _rebuildItemsFromState(UserSyncState state) {
    final List<Medicine> list = [];
    for (final MapEntry<String, Map<String, dynamic>> entry
        in state.records.entries) {
      final String id = entry.key;
      if (state.hasPendingDelete(id)) continue;
      final Medicine medicine = _decodeMedicine(id, entry.value);
      if (medicine.id.isNotEmpty) {
        list.add(medicine);
      }
    }
    return list;
  }

  void _mergeCloudSnapshot(
    UserSyncState state,
    Map<String, Map<String, dynamic>> cloudDocs,
  ) {
    // 1. Apply remote deletions only for items without pending local upserts.
    final List<String> localIds = List<String>.from(state.records.keys);
    for (final String localId in localIds) {
      if (!cloudDocs.containsKey(localId) && !state.hasPendingUpsert(localId)) {
        state.records.remove(localId);
      }
    }

    // 2. Merge remote documents without overwriting newer local edits or
    //    resurrecting tombstoned / pending-delete records.
    for (final MapEntry<String, Map<String, dynamic>> entry
        in cloudDocs.entries) {
      final String id = entry.key;
      final Map<String, dynamic> remote = entry.value;
      final int remoteTs = _recordTimestampMs(remote);

      if (state.hasPendingDelete(id)) {
        continue;
      }

      final int? tombstoneTs = state.tombstones[id];
      if (tombstoneTs != null && remoteTs <= tombstoneTs) {
        continue;
      }

      if (state.hasPendingUpsert(id)) {
        final Map<String, dynamic>? local = state.records[id];
        final int localTs = local == null ? 0 : _recordTimestampMs(local);
        if (localTs >= remoteTs) {
          continue;
        }
      }

      final Map<String, dynamic>? local = state.records[id];
      final int localTs = local == null ? -1 : _recordTimestampMs(local);
      if (remoteTs >= localTs) {
        state.records[id] = Map<String, dynamic>.from(remote);
        // If the remote explicitly has a strictly newer write than an old
        // tombstone (unlikely with random IDs), allow it to take precedence.
        if (tombstoneTs != null && remoteTs > tombstoneTs) {
          state.tombstones.remove(id);
        }
      }
    }
  }

  @override
  Future<void> bindUser(String? uid) async {
    // Avoid tearing down an already healthy binding for the same user.
    // SplashScreen, AuthScreen, and authStateChanges can all invoke bindUser
    // with the same UID in quick succession; resetting _isReady / _generation
    // during that overlap causes in-flight saves to fail with StateError.
    if (uid != null &&
        uid.isNotEmpty &&
        !_disposed &&
        _isReady &&
        _activeUid == uid &&
        _currentUid() == uid) {
      if (_syncState.pendingOps.isNotEmpty) {
        unawaited(_flushPendingOps(uid, _generation));
      }
      return;
    }

    final int generation = ++_generation;
    final StreamSubscription<Map<String, Map<String, dynamic>>>? oldSub =
        _subscription;
    _subscription = null;

    // Clear previous account state synchronously before any async I/O.
    _activeUid = null;
    _items.clear();
    _syncState = UserSyncState();
    _isReady = false;
    _lastError = null;
    _safeNotify();

    final Future<void> previousBinding = _bindingQueue;
    final Completer<void> bindingComplete = Completer<void>();
    _bindingQueue = bindingComplete.future;

    try {
      await oldSub?.cancel();
      await previousBinding;
      await _mutationQueue;
      await _syncStore.close();

      if (_disposed ||
          generation != _generation ||
          uid == null ||
          uid.isEmpty) {
        return;
      }
      if (_currentUid() != uid) {
        throw StateError(
          'Cannot bind Medicine to a different authenticated user.',
        );
      }

      await _syncStore.open(uid);
      if (_disposed || generation != _generation || _currentUid() != uid) {
        await _syncStore.close();
        return;
      }

      final UserSyncState loadedState = await _syncStore.loadState(_syncDomain);
      if (_disposed || generation != _generation || _currentUid() != uid) {
        await _syncStore.close();
        return;
      }

      // Immediately show cached UID-scoped records (respecting tombstones and
      // pending deletes) so the app works smoothly offline and on startup.
      _syncState = loadedState;
      _activeUid = uid;
      _items
        ..clear()
        ..addAll(_rebuildItemsFromState(loadedState));
      _isReady = true;
      _safeNotify();

      // Fetch initial cloud state & perform one-time safe legacy migration.
      Map<String, Map<String, dynamic>>? cloudDocs;
      bool cloudAvailable = false;
      try {
        cloudDocs = await _cloud.fetchAll(uid);
        cloudAvailable = true;
      } catch (e) {
        debugPrint('Medicine initial Firestore fetch failed: $e');
        if (generation == _generation && uid == _activeUid) {
          _lastError = 'Working offline. Medicine changes will sync later.';
        }
      }
      if (_disposed || generation != _generation || _currentUid() != uid) {
        return;
      }

      if (cloudDocs != null) {
        _mergeCloudSnapshot(_syncState, cloudDocs);
        _syncState.lastSyncedAtMs = _clock().millisecondsSinceEpoch;
      }

      // Safe one-time Hive-to-Firestore migration.
      if (!_syncState.migrationCompleted) {
        try {
          final LegacyMedicineSnapshot legacy =
              await _legacyData.readMedicines(uid);
          if (_disposed || generation != _generation || _currentUid() != uid) {
            return;
          }
          bool queuedAny = false;
          for (final Map<String, dynamic> raw in legacy.items) {
            final Medicine medicine = Medicine.fromJson(raw);
            if (medicine.id.isEmpty) continue;
            // Never resurrect deleted records.
            if (_syncState.tombstones.containsKey(medicine.id) ||
                _syncState.hasPendingDelete(medicine.id)) {
              continue;
            }
            // Never overwrite existing cloud records.
            if (cloudDocs != null && cloudDocs.containsKey(medicine.id)) {
              continue;
            }
            // Do not duplicate records already present locally.
            if (_syncState.records.containsKey(medicine.id)) {
              continue;
            }
            final DateTime stamp = medicine.updatedAt ?? medicine.addedAt;
            final Map<String, dynamic> encoded =
                _encodeMedicine(medicine, stamp);
            _syncState.enqueueUpsert(
              medicine.id,
              encoded,
              stamp.millisecondsSinceEpoch,
            );
            queuedAny = true;
          }
          if (cloudAvailable && !queuedAny) {
            _syncState.migrationCompleted = true;
          }
          await _syncStore.saveState(_syncDomain, _syncState);
          if (cloudAvailable && queuedAny) {
            final bool allFlushed = await _flushPendingOps(uid, generation);
            if (allFlushed && generation == _generation && uid == _activeUid) {
              _syncState.migrationCompleted = true;
              await _syncStore.saveState(_syncDomain, _syncState);
            }
          }
        } catch (e) {
          debugPrint('Medicine legacy migration skipped due to error: $e');
        }
      } else {
        await _syncStore.saveState(_syncDomain, _syncState);
        if (cloudAvailable && _syncState.pendingOps.isNotEmpty) {
          await _flushPendingOps(uid, generation);
        }
      }

      if (_disposed || generation != _generation || _currentUid() != uid) {
        return;
      }

      _items
        ..clear()
        ..addAll(_rebuildItemsFromState(_syncState));
      if (cloudAvailable) {
        _lastError = null;
      }
      _safeNotify();

      // Attach live Firestore listener for cross-device updates.
      _subscription = _cloud.watch(
        uid,
        onData: (Map<String, Map<String, dynamic>> docs) {
          if (_disposed || generation != _generation || _currentUid() != uid) {
            return;
          }
          unawaited(_handleRemoteSnapshot(uid, generation, docs));
        },
        onError: (Object error) {
          if (_disposed || generation != _generation || _currentUid() != uid) {
            return;
          }
          debugPrint('Medicine Firestore listener error: $error');
          _lastError = 'Medicine sync interrupted. Changes are saved locally.';
          _safeNotify();
        },
      );
    } catch (e) {
      debugPrint('Medicine bindUser failed: $e');
      if (generation == _generation) {
        _activeUid = null;
        _items.clear();
        _syncState = UserSyncState();
        _isReady = false;
        _lastError = 'Medicine data could not be loaded.';
        _safeNotify();
      }
      if (e is StateError &&
          e.message.contains('different authenticated user')) {
        rethrow;
      }
    } finally {
      bindingComplete.complete();
    }
  }

  Future<void> _handleRemoteSnapshot(
    String uid,
    int generation,
    Map<String, Map<String, dynamic>> docs,
  ) async {
    // Serialize snapshot merges with local mutations so both never mutate
    // _syncState or write to Hive concurrently.
    final Future<void> pending = _mutationQueue.then<void>((_) async {
      try {
        _assertStillOwner(uid, generation);
        final UserSyncState previousState =
            UserSyncState.fromJson(_syncState.toJson());
        _mergeCloudSnapshot(_syncState, docs);
        _syncState.lastSyncedAtMs = _clock().millisecondsSinceEpoch;
        try {
          await _syncStore.saveState(_syncDomain, _syncState);
        } catch (error, stackTrace) {
          _syncState = previousState;
          debugPrint('Medicine snapshot saveState failed: $error\n$stackTrace');
          return;
        }
        _assertStillOwner(uid, generation);
        _items
          ..clear()
          ..addAll(_rebuildItemsFromState(_syncState));
        _lastError = null;
        _safeNotify();
        if (_syncState.pendingOps.isNotEmpty) {
          unawaited(_flushPendingOps(uid, generation));
        }
      } on StateError {
        // Account changed while processing snapshot; safely discard.
      } catch (e, stackTrace) {
        debugPrint('Medicine snapshot apply failed: $e\n$stackTrace');
      }
    });
    _mutationQueue =
        pending.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    await pending;
  }

  @override
  Future<void> clearUser() async {
    final int generation = ++_generation;
    final StreamSubscription<Map<String, Map<String, dynamic>>>? oldSub =
        _subscription;
    _subscription = null;
    _activeUid = null;
    _items.clear();
    _syncState = UserSyncState();
    _isReady = false;
    _lastError = null;
    _safeNotify();

    final Future<void> previousBinding = _bindingQueue;
    final Completer<void> bindingComplete = Completer<void>();
    _bindingQueue = bindingComplete.future;
    try {
      await oldSub?.cancel();
      await previousBinding;
      await _mutationQueue;
      if (generation == _generation) {
        await _syncStore.close();
      }
    } finally {
      bindingComplete.complete();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    final StreamSubscription<Map<String, Map<String, dynamic>>>? sub =
        _subscription;
    _subscription = null;
    unawaited(sub?.cancel());
    unawaited(_syncStore.close());
    super.dispose();
  }

  /// Retries all queued offline upserts and deletes in order.
  /// Returns `true` only when every pending operation is confirmed by Firestore.
  Future<bool> _flushPendingOps(String uid, int generation) {
    final Future<void>? existing = _flushInFlight;
    if (existing != null) {
      return existing.then(
        (_) =>
            generation == _generation &&
            uid == _activeUid &&
            _syncState.pendingOps.isEmpty,
      );
    }

    bool allSucceeded = true;
    final Future<void> run = () async {
      try {
        final List<PendingSyncOp> snapshot =
            List<PendingSyncOp>.from(_syncState.pendingOps);
        for (final PendingSyncOp op in snapshot) {
          if (_disposed || generation != _generation || _currentUid() != uid) {
            allSucceeded = false;
            return;
          }
          try {
            if (op.type == SyncOpType.delete) {
              await _cloud.deleteDoc(uid, op.id);
            } else if (op.data != null) {
              await _cloud.setDoc(uid, op.id, op.data!, merge: true);
            }
            if (_disposed ||
                generation != _generation ||
                _currentUid() != uid) {
              allSucceeded = false;
              return;
            }
            // Only acknowledge once Firestore confirms the operation.
            _syncState.acknowledgeOp(op);
            await _syncStore.saveState(_syncDomain, _syncState);
          } catch (e, stackTrace) {
            if (e is FirebaseException) {
              debugPrint(
                'Medicine pending ${op.type.name} for ${op.id} deferred '
                '[${e.code}]: ${e.message}\n$stackTrace',
              );
            } else {
              debugPrint(
                'Medicine pending ${op.type.name} for ${op.id} deferred: '
                '$e\n$stackTrace',
              );
            }
            allSucceeded = false;
            if (generation == _generation && uid == _activeUid) {
              _lastError =
                  'Medicine change saved locally. Waiting to sync online.';
              _safeNotify();
            }
            // Keep remaining ops queued to preserve ordering.
            return;
          }
        }
        if (generation == _generation &&
            uid == _activeUid &&
            _syncState.pendingOps.isEmpty) {
          _lastError = null;
          _safeNotify();
        }
      } finally {
        _flushInFlight = null;
      }
    }();

    _flushInFlight = run;
    return run.then((_) => allSucceeded);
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

  Future<T> _mutate<T>({
    required T Function(List<Medicine> nextItems, DateTime now) operation,
    required void Function(UserSyncState state, DateTime now, T result)
        recordOps,
  }) {
    final String uid = _requiredUid();
    final int generation = _generation;

    final Future<T> pending = _mutationQueue.then<T>((_) async {
      _assertStillOwner(uid, generation);
      final DateTime now = _clock();
      final List<Medicine> nextItems = List<Medicine>.from(_items);
      final UserSyncState previousState =
          UserSyncState.fromJson(_syncState.toJson());
      final T result = operation(nextItems, now);

      recordOps(_syncState, now, result);
      try {
        await _syncStore.saveState(_syncDomain, _syncState);
      } catch (error, stackTrace) {
        // Keep in-memory state consistent with persisted storage on failure.
        _syncState = previousState;
        debugPrint(
          'Medicine local save failed for uid=$uid: $error\n$stackTrace',
        );
        if (generation == _generation && uid == _activeUid) {
          _lastError = 'Medicine data could not be saved locally.';
          _safeNotify();
        }
        rethrow;
      }

      _assertStillOwner(uid, generation);
      _items
        ..clear()
        ..addAll(nextItems);
      _safeNotify();

      // Sync to Firestore; failures stay durably queued for retry.
      await _flushPendingOps(uid, generation);
      return result;
    });

    _mutationQueue =
        pending.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return pending;
  }

  String _newId() =>
      'med-${_clock().microsecondsSinceEpoch}-${Random.secure().nextInt(0x7fffffff).toRadixString(16)}';

  @override
  Future<Medicine> add({
    required String name,
    required String dose,
    required MedicineFrequency frequency,
    required int hour,
    required int minute,
    String notes = '',
  }) {
    final DateTime now = _clock();
    final Medicine created = Medicine(
      id: _newId(),
      name: name.trim(),
      dose: dose.trim(),
      frequency: frequency,
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
      notes: notes.trim(),
      addedAt: now,
      status: DoseStatus.upcoming,
      updatedAt: now,
    );
    return _mutate<Medicine>(
      operation: (List<Medicine> items, DateTime _) {
        items.add(created);
        return created;
      },
      recordOps: (UserSyncState state, DateTime ts, Medicine med) {
        final Map<String, dynamic> encoded = _encodeMedicine(med, ts);
        state.enqueueUpsert(med.id, encoded, ts.millisecondsSinceEpoch);
      },
    );
  }

  @override
  Future<void> update(Medicine updated) {
    return _mutate<Medicine?>(
      operation: (List<Medicine> items, DateTime now) {
        final int index =
            items.indexWhere((Medicine medicine) => medicine.id == updated.id);
        if (index < 0) return null;
        final Medicine stamped = updated.copyWith(updatedAt: now);
        items[index] = stamped;
        return stamped;
      },
      recordOps: (UserSyncState state, DateTime ts, Medicine? med) {
        if (med == null) return;
        state.enqueueUpsert(
          med.id,
          _encodeMedicine(med, ts),
          ts.millisecondsSinceEpoch,
        );
      },
    );
  }

  @override
  Future<void> delete(String id) {
    return _mutate<void>(
      operation: (List<Medicine> items, DateTime _) {
        items.removeWhere((Medicine medicine) => medicine.id == id);
      },
      recordOps: (UserSyncState state, DateTime ts, void _) {
        state.enqueueDelete(id, ts.millisecondsSinceEpoch);
      },
    );
  }

  @override
  Future<void> markTaken(String id, {DateTime? now}) {
    return _mutate<Medicine?>(
      operation: (List<Medicine> items, DateTime clockNow) {
        final int index =
            items.indexWhere((Medicine medicine) => medicine.id == id);
        if (index < 0) return null;
        final DateTime timestamp = now ?? clockNow;
        final String timeText =
            Medicine.formatHourMinute(timestamp.hour, timestamp.minute);
        final Medicine updated = items[index].copyWith(
          status: DoseStatus.taken,
          lastTakenLabel: 'Today, $timeText',
          lastTakenAt: timestamp,
          statusDate: Medicine.dateKey(timestamp),
          updatedAt: clockNow,
          clearSnooze: true,
        );
        items[index] = updated;
        return updated;
      },
      recordOps: (UserSyncState state, DateTime ts, Medicine? med) {
        if (med == null) return;
        state.enqueueUpsert(
          med.id,
          _encodeMedicine(med, ts),
          ts.millisecondsSinceEpoch,
        );
      },
    );
  }

  @override
  Future<void> snooze(String id, {int minutes = 10}) {
    return _mutate<Medicine?>(
      operation: (List<Medicine> items, DateTime clockNow) {
        final int index =
            items.indexWhere((Medicine medicine) => medicine.id == id);
        if (index < 0) return null;
        final Medicine current = items[index].rolledOver(clockNow);
        final int rawMinutes =
            current.effectiveHour * 60 + current.effectiveMinute + minutes;
        final int totalMinutes =
            ((rawMinutes % (24 * 60)) + (24 * 60)) % (24 * 60);
        final Medicine updated = current.copyWith(
          status: DoseStatus.snoozed,
          snoozedHour: totalMinutes ~/ 60,
          snoozedMinute: totalMinutes % 60,
          statusDate: Medicine.dateKey(clockNow),
          updatedAt: clockNow,
        );
        items[index] = updated;
        return updated;
      },
      recordOps: (UserSyncState state, DateTime ts, Medicine? med) {
        if (med == null) return;
        state.enqueueUpsert(
          med.id,
          _encodeMedicine(med, ts),
          ts.millisecondsSinceEpoch,
        );
      },
    );
  }

  @override
  Future<void> skip(String id) {
    return _mutate<Medicine?>(
      operation: (List<Medicine> items, DateTime clockNow) {
        final int index =
            items.indexWhere((Medicine medicine) => medicine.id == id);
        if (index < 0) return null;
        final Medicine updated = items[index].copyWith(
          status: DoseStatus.skipped,
          statusDate: Medicine.dateKey(clockNow),
          updatedAt: clockNow,
          clearSnooze: true,
        );
        items[index] = updated;
        return updated;
      },
      recordOps: (UserSyncState state, DateTime ts, Medicine? med) {
        if (med == null) return;
        state.enqueueUpsert(
          med.id,
          _encodeMedicine(med, ts),
          ts.millisecondsSinceEpoch,
        );
      },
    );
  }
}
