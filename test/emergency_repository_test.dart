import 'package:flutter_test/flutter_test.dart';
import 'package:guidepath/data/models/emergency_contact.dart';
import 'package:guidepath/data/models/emergency_info.dart';

import 'helpers/fake_emergency_repository.dart';

void main() {
  group('FakeEmergencyRepository for unit and widget tests', () {
    late FakeEmergencyRepository repository;

    setUp(() {
      repository = FakeEmergencyRepository();
    });

    test('requires a bound user for reads and writes', () async {
      await expectLater(repository.getContacts(), throwsStateError);
      await expectLater(repository.getEmergencyInfo(), throwsStateError);
      await expectLater(
        repository.saveContact(
          const EmergencyContact(id: 'contact', name: 'Name', phone: '123'),
        ),
        throwsStateError,
      );
    });

    test('isolates stored data when switching users and signing out', () async {
      await repository.bindUser('user-a');
      await repository.saveContact(
        const EmergencyContact(
          id: 'a-contact',
          name: 'User A',
          phone: '1234567',
        ),
      );
      await repository.saveEmergencyInfo(
        const EmergencyInfo(name: 'Private A'),
      );

      await repository.bindUser('user-b');
      expect(await repository.getContacts(), isEmpty);
      expect((await repository.getEmergencyInfo()).name, isEmpty);

      await repository.saveContact(
        const EmergencyContact(
          id: 'b-contact',
          name: 'User B',
          phone: '7654321',
        ),
      );
      await repository.clearUser();
      await expectLater(repository.getContacts(), throwsStateError);

      await repository.bindUser('user-a');
      expect((await repository.getContacts()).single.name, 'User A');
      expect((await repository.getEmergencyInfo()).name, 'Private A');
    });
  });
}
