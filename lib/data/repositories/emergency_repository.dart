import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/emergency_contact.dart';
import '../models/emergency_info.dart';

/// Repository contract for user emergency contacts and medical info.
abstract class EmergencyRepository {
  factory EmergencyRepository() = FirebaseEmergencyRepository;

  Future<List<EmergencyContact>> getContacts();
  Future<void> saveContacts(List<EmergencyContact> contacts);
  Future<void> saveContact(EmergencyContact contact);
  Future<void> deleteContact(String contactId);
  Future<EmergencyInfo> getEmergencyInfo();
  Future<void> saveEmergencyInfo(EmergencyInfo info);
  Future<void> bindUser(String? uid);
  Future<void> clearUser();
}

/// Firebase backed Emergency data. The active UID is captured for every
/// operation and used only to construct that user's own Firestore paths.
class FirebaseEmergencyRepository implements EmergencyRepository {
  FirebaseEmergencyRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestoreOverride = firestore,
        _authOverride = auth;

  final FirebaseFirestore? _firestoreOverride;
  final FirebaseAuth? _authOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  String? _activeUid;
  int _generation = 0;
  List<EmergencyContact> _contacts = [];
  EmergencyInfo _info = const EmergencyInfo();
  Object? _loadError;

  CollectionReference<Map<String, dynamic>> _contactsRef(String uid) =>
      _firestore.collection('users').doc(uid).collection('emergencyContacts');

  DocumentReference<Map<String, dynamic>> _infoRef(String uid) => _firestore
      .collection('users')
      .doc(uid)
      .collection('meta')
      .doc('emergencyInfo');

  String _requireUid() {
    final String? uid = _activeUid;
    if (uid == null || uid.isEmpty || _auth.currentUser?.uid != uid) {
      throw StateError('Emergency data is unavailable while signed out.');
    }
    if (_loadError != null) {
      throw _safeFirestoreError(_loadError!);
    }
    return uid;
  }

  @override
  Future<void> bindUser(String? uid) async {
    // Clear sensitive state before the first asynchronous operation so an
    // account switch cannot render the previous account's values meanwhile.
    _generation++;
    final int generation = _generation;
    _activeUid = uid;
    _contacts = [];
    _info = const EmergencyInfo();
    _loadError = null;
    if (uid == null || uid.isEmpty) return;
    if (_auth.currentUser?.uid != uid) {
      _activeUid = null;
      throw StateError('Emergency data is unavailable for this account.');
    }

    try {
      final List<QueryDocumentSnapshot<Map<String, dynamic>>> contacts =
          (await _contactsRef(uid).get()).docs;
      final DocumentSnapshot<Map<String, dynamic>> info =
          await _infoRef(uid).get();
      if (generation != _generation || _activeUid != uid) return;
      _contacts = contacts
          .map(
              (doc) => EmergencyContact.fromJson({...doc.data(), 'id': doc.id}))
          .toList(growable: false);
      _info = EmergencyInfo.fromJson(info.data() ?? const {});
    } on FirebaseException catch (error) {
      if (generation == _generation && _activeUid == uid) {
        _contacts = [];
        _info = const EmergencyInfo();
        _loadError = error;
      }
    }
  }

  @override
  Future<void> clearUser() async {
    _generation++;
    _activeUid = null;
    _contacts = [];
    _info = const EmergencyInfo();
    _loadError = null;
  }

  @override
  Future<List<EmergencyContact>> getContacts() async {
    _requireUid();
    return List<EmergencyContact>.unmodifiable(_contacts);
  }

  @override
  Future<void> saveContacts(List<EmergencyContact> contacts) async {
    final String uid = _requireUid();
    final WriteBatch batch = _firestore.batch();
    final CollectionReference<Map<String, dynamic>> ref = _contactsRef(uid);
    for (final EmergencyContact contact in contacts) {
      batch.set(ref.doc(contact.id), {
        'id': contact.id,
        'name': contact.name,
        'phone': contact.phone,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    if (_activeUid == uid) _contacts = List<EmergencyContact>.from(contacts);
  }

  @override
  Future<void> saveContact(EmergencyContact contact) async {
    final String uid = _requireUid();
    await _contactsRef(uid).doc(contact.id).set({
      'id': contact.id,
      'name': contact.name,
      'phone': contact.phone,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (_activeUid == uid) {
      final int index = _contacts.indexWhere((item) => item.id == contact.id);
      if (index == -1) {
        _contacts = [..._contacts, contact];
      } else {
        final List<EmergencyContact> updated = List.of(_contacts);
        updated[index] = contact;
        _contacts = updated;
      }
    }
  }

  @override
  Future<void> deleteContact(String contactId) async {
    final String uid = _requireUid();
    await _contactsRef(uid).doc(contactId).delete();
    if (_activeUid == uid) {
      _contacts = _contacts.where((item) => item.id != contactId).toList();
    }
  }

  @override
  Future<EmergencyInfo> getEmergencyInfo() async {
    _requireUid();
    return _info;
  }

  @override
  Future<void> saveEmergencyInfo(EmergencyInfo info) async {
    final String uid = _requireUid();
    await _infoRef(uid).set({
      ...info.toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (_activeUid == uid) _info = info;
  }
}

StateError _safeFirestoreError(Object error) {
  if (error is FirebaseException && error.code == 'permission-denied') {
    return StateError('You do not have permission to access Emergency data.');
  }
  if (error is FirebaseException &&
      (error.code == 'unavailable' || error.code == 'network-request-failed')) {
    return StateError('Emergency data is unavailable. Check your connection.');
  }
  return StateError('Emergency data could not be loaded. Please try again.');
}
