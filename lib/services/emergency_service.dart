import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models/emergency_contact.dart';
import '../data/models/emergency_info.dart';

class SosDispatchResult {
  const SosDispatchResult({
    required this.dispatched,
    required this.message,
  });

  final bool dispatched;
  final String message;
}

class EmergencyService {
  const EmergencyService();

  Future<SosDispatchResult> sendSosAlert({
    required List<EmergencyContact> contacts,
    required EmergencyInfo info,
  }) async {
    if (contacts.isEmpty) {
      return const SosDispatchResult(
        dispatched: false,
        message:
            'Alert not sent: no emergency contacts are saved. Add at least one contact first.',
      );
    }

    if (kIsWeb) {
      final String contactList =
          contacts.map((c) => '${c.name} (${c.phone})').join(', ');
      return SosDispatchResult(
        dispatched: false,
        message:
            'Alert was NOT sent automatically because direct SMS/telephony alerts are not supported in Chrome Web. '
            'Please call or message your contacts directly: $contactList',
      );
    }

    final String recipients = contacts
        .map((c) => c.phone.replaceAll(RegExp(r'\s+'), ''))
        .where((p) => p.isNotEmpty)
        .join(',');
    final String body = _buildSosMessage(info);
    final Uri smsUri = buildSmsUri(recipients, body);

    try {
      if (await canLaunchUrl(smsUri)) {
        final bool launched = await launchUrl(smsUri);
        if (launched) {
          return const SosDispatchResult(
            dispatched: true,
            message:
                'Opened your SMS app with emergency contacts and details pre-filled. Confirm sending in Messages.',
          );
        }
      }
    } catch (_) {}

    return const SosDispatchResult(
      dispatched: false,
      message:
          'Alert was NOT sent: this device has no SMS handler or telephony permissions available.',
    );
  }

  /// Builds the `sms:` link. The body is percent-encoded (spaces as `%20`)
  /// because `Uri.queryParameters` would encode spaces as `+`, which many
  /// Android SMS apps display literally.
  @visibleForTesting
  static Uri buildSmsUri(String recipients, String body) => Uri(
        scheme: 'sms',
        path: recipients,
        query: 'body=${Uri.encodeComponent(body)}',
      );

  @visibleForTesting
  String buildSosMessage(EmergencyInfo info) => _buildSosMessage(info);

  String _buildSosMessage(EmergencyInfo info) {
    final List<String> parts = ['SOS! I need emergency assistance.'];
    if (info.name.trim().isNotEmpty) parts.add('Name: ${info.name.trim()}');
    if (info.phone.trim().isNotEmpty) parts.add('Phone: ${info.phone.trim()}');
    if (info.bloodType.trim().isNotEmpty) {
      parts.add('Blood type: ${info.bloodType.trim()}');
    }
    if (info.allergy.trim().isNotEmpty) {
      parts.add('Allergy: ${info.allergy.trim()}');
    }
    if (info.note.trim().isNotEmpty) parts.add('Note: ${info.note.trim()}');
    return parts.join(' ');
  }
}
