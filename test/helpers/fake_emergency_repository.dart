import 'package:guidepath/data/models/emergency_contact.dart';
import 'package:guidepath/data/models/emergency_info.dart';
import 'package:guidepath/data/repositories/emergency_repository.dart';

class FakeEmergencyRepository implements EmergencyRepository {
  final Map<String, List<EmergencyContact>> _contactsByUid = {};
  final Map<String, EmergencyInfo> _infoByUid = {};
  String? _activeUid;
  List<EmergencyContact> _contacts = [];
  EmergencyInfo _info = const EmergencyInfo();

  String get _requireUid {
    final String? uid = _activeUid;
    if (uid == null || uid.isEmpty) {
      throw StateError('Emergency data is unavailable while signed out.');
    }
    return uid;
  }

  @override
  Future<void> bindUser(String? uid) async {
    _activeUid = uid;
    _contacts = uid == null ? [] : List.of(_contactsByUid[uid] ?? const []);
    _info = uid == null
        ? const EmergencyInfo()
        : _infoByUid[uid] ?? const EmergencyInfo();
  }

  @override
  Future<void> clearUser() async {
    _activeUid = null;
    _contacts = [];
    _info = const EmergencyInfo();
  }

  @override
  Future<List<EmergencyContact>> getContacts() async {
    _requireUid;
    return List<EmergencyContact>.unmodifiable(_contacts);
  }

  @override
  Future<EmergencyInfo> getEmergencyInfo() async {
    _requireUid;
    return _info;
  }

  @override
  Future<void> saveContacts(List<EmergencyContact> value) async {
    final String uid = _requireUid;
    _contacts = List.of(value);
    _contactsByUid[uid] = List.of(value);
  }

  @override
  Future<void> saveContact(EmergencyContact contact) async {
    final String uid = _requireUid;
    _contacts.removeWhere((item) => item.id == contact.id);
    _contacts.add(contact);
    _contactsByUid[uid] = List.of(_contacts);
  }

  @override
  Future<void> deleteContact(String contactId) async {
    final String uid = _requireUid;
    _contacts.removeWhere((item) => item.id == contactId);
    _contactsByUid[uid] = List.of(_contacts);
  }

  @override
  Future<void> saveEmergencyInfo(EmergencyInfo value) async {
    final String uid = _requireUid;
    _info = value;
    _infoByUid[uid] = value;
  }
}
