// Emulator integration tests. Run on an Android/iOS device or simulator with
// the Firebase Auth (9099) and Firestore (8080) emulators running. These tests
// intentionally live outside test/ because Firebase's native platform
// channels are unavailable to ordinary flutter test unit tests.
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:guidepath/data/models/emergency_contact.dart';
import 'package:guidepath/data/models/emergency_info.dart';
import 'package:guidepath/data/repositories/emergency_repository.dart';
import 'package:guidepath/firebase_options.dart';

const String _configuredEmulatorHost = String.fromEnvironment(
  'FIREBASE_EMULATOR_HOST',
  defaultValue: '',
);

String get _emulatorHost {
  if (_configuredEmulatorHost.isNotEmpty) return _configuredEmulatorHost;
  return Platform.isAndroid ? '10.0.2.2' : '127.0.0.1';
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late FirebaseAuth auth;
  late FirebaseFirestore firestore;

  setUpAll(() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    auth = FirebaseAuth.instance;
    firestore = FirebaseFirestore.instance;
    await auth.useAuthEmulator(_emulatorHost, 9099);
    firestore.useFirestoreEmulator(_emulatorHost, 8080);
  });

  Future<UserCredential> createUser(String suffix) =>
      auth.createUserWithEmailAndPassword(
        email:
            'emergency-$suffix-${DateTime.now().microsecondsSinceEpoch}@example.test',
        password: 'Password123!',
      );

  setUp(() async {
    await auth.signOut();
  });

  testWidgets('User B cannot see User A Emergency data', (_) async {
    final UserCredential a = await createUser('isolation-a');
    final FirebaseEmergencyRepository userARepository =
        FirebaseEmergencyRepository(auth: auth, firestore: firestore);
    await userARepository.bindUser(a.user!.uid);
    await userARepository.saveContact(
      const EmergencyContact(
        id: 'a-contact',
        name: 'A contact',
        phone: '1234567',
      ),
    );
    await auth.signOut();

    final UserCredential b = await createUser('isolation-b');
    final FirebaseEmergencyRepository userBRepository =
        FirebaseEmergencyRepository(auth: auth, firestore: firestore);
    await userBRepository.bindUser(b.user!.uid);
    expect(await userBRepository.getContacts(), isEmpty);
  });

  testWidgets('account switching clears previous in-memory data', (_) async {
    final UserCredential a = await createUser('switch-a');
    final FirebaseEmergencyRepository repository =
        FirebaseEmergencyRepository(auth: auth, firestore: firestore);
    await repository.bindUser(a.user!.uid);
    await repository.saveContact(
      const EmergencyContact(
        id: 'switch-contact',
        name: 'A',
        phone: '1234567',
      ),
    );
    await auth.signOut();

    final UserCredential b = await createUser('switch-b');
    await repository.bindUser(b.user!.uid);
    expect(await repository.getContacts(), isEmpty);
  });

  testWidgets('sign-out clears sensitive in-memory data', (_) async {
    final UserCredential user = await createUser('signout');
    final FirebaseEmergencyRepository repository =
        FirebaseEmergencyRepository(auth: auth, firestore: firestore);
    await repository.bindUser(user.user!.uid);
    await repository.saveEmergencyInfo(
      const EmergencyInfo(name: 'Private name', allergy: 'Private allergy'),
    );
    await repository.clearUser();
    await expectLater(repository.getEmergencyInfo(), throwsStateError);
    await expectLater(repository.getContacts(), throwsStateError);
  });

  testWidgets('repository recreation reloads signed-in user data', (_) async {
    final UserCredential user = await createUser('restart');
    final FirebaseEmergencyRepository first =
        FirebaseEmergencyRepository(auth: auth, firestore: firestore);
    await first.bindUser(user.user!.uid);
    await first.saveEmergencyInfo(const EmergencyInfo(bloodType: 'O+'));
    await first.saveContact(
      const EmergencyContact(
        id: 'restart-contact',
        name: 'Saved',
        phone: '1234567',
      ),
    );

    final FirebaseEmergencyRepository restarted =
        FirebaseEmergencyRepository(auth: auth, firestore: firestore);
    await restarted.bindUser(user.user!.uid);
    expect((await restarted.getEmergencyInfo()).bloodType, 'O+');
    expect((await restarted.getContacts()).single.name, 'Saved');
  });

  testWidgets('cross-UID bind is rejected and repository fails closed',
      (_) async {
    final UserCredential a = await createUser('permission-a');
    await createUser('permission-b');
    final FirebaseEmergencyRepository repository =
        FirebaseEmergencyRepository(auth: auth, firestore: firestore);
    await expectLater(
      repository.bindUser(a.user!.uid),
      throwsA(isA<StateError>()),
    );
    await expectLater(repository.getContacts(), throwsStateError);
    await expectLater(
      firestore
          .collection('users')
          .doc(a.user!.uid)
          .collection('emergencyContacts')
          .get(),
      throwsA(isA<FirebaseException>()),
    );
  });
}
