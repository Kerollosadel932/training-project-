import 'package:flutter_test/flutter_test.dart';
import 'package:guidepath/data/models/emergency_info.dart';
import 'package:guidepath/services/emergency_service.dart';

void main() {
  const EmergencyService service = EmergencyService();

  group('SOS alert', () {
    test('does nothing and explains when there are no contacts', () async {
      final SosDispatchResult result = await service.sendSosAlert(
        contacts: const [],
        info: const EmergencyInfo(name: 'Sam'),
      );

      expect(result.dispatched, isFalse);
      expect(result.message, contains('no emergency contacts'));
    });

    test('sms link percent-encodes spaces instead of using plus signs', () {
      final Uri uri = EmergencyService.buildSmsUri(
        '+201001234567,+201112223334',
        'SOS! I need help. Name: Sam',
      );

      expect(uri.scheme, 'sms');
      expect(uri.path, '+201001234567,+201112223334');
      final String text = uri.toString();
      expect(text, contains('body=SOS!%20I%20need%20help.%20Name%3A%20Sam'));
      expect(text, isNot(contains('body=SOS!+')));
    });

    test('message includes only the details the user filled in', () {
      final String full = service.buildSosMessage(const EmergencyInfo(
        name: 'Sam',
        phone: '0100',
        bloodType: 'O+',
        allergy: 'Penicillin',
        note: 'Asthma',
      ));
      expect(full, startsWith('SOS! I need emergency assistance.'));
      expect(full, contains('Name: Sam'));
      expect(full, contains('Blood type: O+'));
      expect(full, contains('Allergy: Penicillin'));
      expect(full, contains('Note: Asthma'));

      final String minimal = service.buildSosMessage(const EmergencyInfo());
      expect(minimal, 'SOS! I need emergency assistance.');
    });
  });
}
