import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/emergency_contact.dart';
import '../models/emergency_info.dart';

class EmergencyRepository {
  const EmergencyRepository();

  static const String _contactsKey = 'guidepath_emergency_contacts';
  static const String _infoKey = 'guidepath_emergency_info';

  Future<List<EmergencyContact>> getContacts() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_contactsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => EmergencyContact.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveContacts(List<EmergencyContact> contacts) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _contactsKey,
      jsonEncode(contacts.map((c) => c.toJson()).toList()),
    );
  }

  Future<EmergencyInfo> getEmergencyInfo() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_infoKey);
    if (raw == null || raw.isEmpty) return const EmergencyInfo();
    try {
      return EmergencyInfo.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const EmergencyInfo();
    }
  }

  Future<void> saveEmergencyInfo(EmergencyInfo info) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_infoKey, jsonEncode(info.toJson()));
  }
}
