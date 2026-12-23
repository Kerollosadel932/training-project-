import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Abstraction over a single UID-scoped Cloud Firestore subcollection
/// (`users/{uid}/{collectionName}`).
abstract class CloudCollection {
  Future<Map<String, Map<String, dynamic>>> fetchAll(String uid);
  Future<void> setDoc(
    String uid,
    String docId,
    Map<String, dynamic> data, {
    bool merge = false,
  });
  Future<void> deleteDoc(String uid, String docId);
  StreamSubscription<Map<String, Map<String, dynamic>>> watch(
    String uid, {
    required void Function(Map<String, Map<String, dynamic>> docs) onData,
    required void Function(Object error) onError,
  });
}

/// Production [CloudCollection] backed by Cloud Firestore under
/// `users/{uid}/{collectionName}`.
class FirestoreCloudCollection implements CloudCollection {
  FirestoreCloudCollection({
    required this.collectionName,
    FirebaseFirestore? firestore,
  }) : _firestoreOverride = firestore;

  final String collectionName;
  final FirebaseFirestore? _firestoreOverride;

  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _ref(String uid) {
    if (uid.isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'UID must not be empty.');
    }
    return _firestore.collection('users').doc(uid).collection(collectionName);
  }

  static Map<String, dynamic> normalizeFirestoreMap(Map<String, dynamic> raw) {
    final Map<String, dynamic> normalized = {};
    for (final MapEntry<String, dynamic> entry in raw.entries) {
      final dynamic value = entry.value;
      if (value is Timestamp) {
        normalized[entry.key] = value.toDate().toIso8601String();
      } else {
        normalized[entry.key] = value;
      }
    }
    return normalized;
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(String uid) async {
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _ref(uid).get();
    return {
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snapshot.docs)
        doc.id: normalizeFirestoreMap(doc.data()),
    };
  }

  @override
  Future<void> setDoc(
    String uid,
    String docId,
    Map<String, dynamic> data, {
    bool merge = false,
  }) async {
    await _ref(uid).doc(docId).set(data, SetOptions(merge: merge));
  }

  @override
  Future<void> deleteDoc(String uid, String docId) async {
    await _ref(uid).doc(docId).delete();
  }

  @override
  StreamSubscription<Map<String, Map<String, dynamic>>> watch(
    String uid, {
    required void Function(Map<String, Map<String, dynamic>> docs) onData,
    required void Function(Object error) onError,
  }) {
    return _ref(uid)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snapshot) => {
              for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
                  in snapshot.docs)
                doc.id: normalizeFirestoreMap(doc.data()),
            })
        .listen(onData, onError: onError);
  }
}
