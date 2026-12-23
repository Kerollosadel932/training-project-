import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:guidepath/data/models/medicine.dart';
import 'package:guidepath/data/repositories/medicine_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late String? activeUid;
  late LocalMedicineRepository repository;
  int testIndex = 0;
  DateTime nowValue = DateTime(2026, 12, 19, 12, 0);

  LocalMedicineRepository createRepository({
    Future<void> Function(Box<Map>, Map<String, dynamic>)? writeRecord,
  }) =>
      LocalMedicineRepository(
        currentUid: () => activeUid,
        initializeDatabase: () async {},
        writeRecord: writeRecord,
        clock: () => nowValue,
      );

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('guidepath-medicine-test-');
    final Directory database =
        Directory('${root.path}${Platform.pathSeparator}database');
    await database.create(recursive: true);
    Hive.init(database.path);
  });

  setUp(() async {
    nowValue = DateTime(2026, 12, 19, 12, 0);
    activeUid = 'medicine-user-${testIndex++}';
    repository = createRepository();
    await repository.bindUser(activeUid);
  });

  tearDown(() async {
    await repository.clearUser();
  });

  tearDownAll(() async {
    await Hive.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('creates, reads, updates, and deletes medicine records', () async {
    expect(repository.getAll(), isEmpty);
    final Medicine created = await repository.add(
      name: 'Vitamin D',
      dose: '1000 IU',
      frequency: MedicineFrequency.onceDaily,
      hour: 8,
      minute: 15,
      notes: 'With breakfast',
    );
    expect(repository.getById(created.id)?.name, 'Vitamin D');
    expect(repository.getAll(), hasLength(1));

    await repository.update(created.copyWith(name: 'Vitamin D3', hour: 9));
    expect(repository.getById(created.id)?.name, 'Vitamin D3');
    expect(repository.getById(created.id)?.hour, 9);

    await repository.delete(created.id);
    expect(repository.getById(created.id), isNull);
    expect(repository.getAll(), isEmpty);
  });

  test('medicines persist after repository recreation', () async {
    final Medicine created = await repository.add(
      name: 'Prescription A',
      dose: '1 tablet',
      frequency: MedicineFrequency.twiceDaily,
      hour: 7,
      minute: 30,
    );
    await repository.clearUser();
    repository = createRepository();
    await repository.bindUser(activeUid);

    expect(repository.getAll(), hasLength(1));
    expect(repository.getById(created.id)?.name, 'Prescription A');
    expect(repository.getById(created.id)?.frequency,
        MedicineFrequency.twiceDaily);
  });

  test('separates medicine data between UIDs and on account switching',
      () async {
    final Medicine userA = await repository.add(
      name: 'A medicine',
      dose: 'one',
      frequency: MedicineFrequency.onceDaily,
      hour: 8,
      minute: 0,
    );

    activeUid = 'medicine-user-b-$testIndex';
    expect(() => repository.getAll(), throwsStateError);
    await repository.bindUser(activeUid);
    expect(repository.getAll(), isEmpty);
    final Medicine userB = await repository.add(
      name: 'B medicine',
      dose: 'two',
      frequency: MedicineFrequency.onceDaily,
      hour: 9,
      minute: 0,
    );

    activeUid = 'medicine-user-${testIndex - 1}';
    await repository.bindUser(activeUid);
    expect(repository.getAll().map((Medicine medicine) => medicine.id),
        [userA.id]);
    expect(repository.getById(userB.id), isNull);
  });

  test('sign-out clears cached medicines and prevents further reads or writes',
      () async {
    await repository.add(
      name: 'Sensitive medicine',
      dose: 'one',
      frequency: MedicineFrequency.onceDaily,
      hour: 8,
      minute: 0,
    );
    activeUid = null;
    await repository.clearUser();

    expect(repository.isReady, isFalse);
    expect(() => repository.getAll(), throwsStateError);
    expect(
      () => repository.add(
        name: 'Unauthenticated',
        dose: 'one',
        frequency: MedicineFrequency.onceDaily,
        hour: 8,
        minute: 0,
      ),
      throwsStateError,
    );
  });

  test('rejects missing and mismatched authenticated UIDs', () async {
    final LocalMedicineRepository invalid = createRepository();
    await expectLater(invalid.bindUser(null), completes);
    expect(() => invalid.getAll(), throwsStateError);
    await expectLater(invalid.bindUser('another-user'), throwsStateError);
    expect(invalid.isReady, isFalse);
    await invalid.clearUser();
  });

  test('persists reminder updates, snooze time, taken time, and skipped status',
      () async {
    final Medicine created = await repository.add(
      name: 'Reminder test',
      dose: '1 capsule',
      frequency: MedicineFrequency.onceDaily,
      hour: 23,
      minute: 55,
    );
    await repository.snooze(created.id, minutes: 10);
    expect(repository.getById(created.id)?.status, DoseStatus.snoozed);
    expect(repository.getById(created.id)?.formattedEffectiveTime, '12:05 AM');

    await repository.clearUser();
    repository = createRepository();
    await repository.bindUser(activeUid);
    expect(repository.getById(created.id)?.status, DoseStatus.snoozed);
    expect(repository.getById(created.id)?.formattedEffectiveTime, '12:05 AM');

    await repository.markTaken(created.id, now: DateTime(2026, 12, 19, 12, 0));
    expect(repository.getById(created.id)?.status, DoseStatus.taken);
    expect(repository.getById(created.id)?.lastTakenLabel, 'Today, 12:00 PM');
    expect(repository.getById(created.id)?.snoozedHour, isNull);

    await repository.skip(created.id);
    expect(repository.getById(created.id)?.status, DoseStatus.skipped);
  });

  test('surfaces Hive write failures without changing cached records',
      () async {
    final String uid = 'write-failure-user-$testIndex';
    activeUid = uid;
    final LocalMedicineRepository failing = createRepository(
      writeRecord: (box, record) async {
        throw const FileSystemException('simulated Hive write failure');
      },
    );
    await failing.bindUser(uid);
    await expectLater(
      failing.add(
        name: 'Should not appear',
        dose: 'one',
        frequency: MedicineFrequency.onceDaily,
        hour: 8,
        minute: 0,
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(failing.getAll(), isEmpty);
    expect(failing.lastError, isNotNull);
    await failing.clearUser();
  });

  test('reports database initialization errors as an unavailable repository',
      () async {
    final LocalMedicineRepository failing = LocalMedicineRepository(
      currentUid: () => activeUid,
      initializeDatabase: () async {
        throw const FileSystemException(
            'simulated database initialization failure');
      },
    );
    await failing.bindUser(activeUid);
    expect(failing.isReady, isFalse);
    expect(failing.lastError, isNotNull);
    expect(() => failing.getAll(), throwsStateError);
  });

  test('a taken, skipped or snoozed dose returns to upcoming the next day',
      () async {
    final Medicine taken = await repository.add(
      name: 'Vitamin D',
      dose: '1000 IU',
      frequency: MedicineFrequency.onceDaily,
      hour: 8,
      minute: 0,
    );
    final Medicine skipped = await repository.add(
      name: 'Iron',
      dose: '30 mg',
      frequency: MedicineFrequency.onceDaily,
      hour: 9,
      minute: 0,
    );
    final Medicine snoozed = await repository.add(
      name: 'Omega 3',
      dose: '1 g',
      frequency: MedicineFrequency.onceDaily,
      hour: 10,
      minute: 0,
    );
    await repository.markTaken(taken.id, now: nowValue);
    await repository.skip(skipped.id);
    await repository.snooze(snoozed.id, minutes: 10);

    expect(repository.getById(taken.id)?.status, DoseStatus.taken);
    expect(repository.getById(skipped.id)?.status, DoseStatus.skipped);
    expect(repository.getById(snoozed.id)?.status, DoseStatus.snoozed);

    nowValue = DateTime(2026, 12, 20, 7, 30);

    expect(repository.getById(taken.id)?.status, DoseStatus.upcoming);
    expect(repository.getById(skipped.id)?.status, DoseStatus.upcoming);
    expect(repository.getById(snoozed.id)?.status, DoseStatus.upcoming);
    expect(repository.getById(snoozed.id)?.formattedEffectiveTime, '10:00 AM');
    expect(repository.getById(taken.id)?.lastTakenLabel, 'Yesterday, 12:00 PM');
    expect(
      repository.getAll().every((m) => m.status == DoseStatus.upcoming),
      isTrue,
    );
    expect(repository.getNextDose()?.name, 'Vitamin D');
  });

  test('status and last-taken time survive a restart and still roll over',
      () async {
    final Medicine created = await repository.add(
      name: 'Metformin',
      dose: '500 mg',
      frequency: MedicineFrequency.onceDaily,
      hour: 8,
      minute: 0,
    );
    await repository.markTaken(created.id, now: nowValue);

    await repository.clearUser();
    repository = createRepository();
    await repository.bindUser(activeUid);

    expect(repository.getById(created.id)?.status, DoseStatus.taken);
    expect(repository.getById(created.id)?.lastTakenLabel, 'Today, 12:00 PM');

    nowValue = DateTime(2026, 12, 22, 8, 0);
    expect(repository.getById(created.id)?.status, DoseStatus.upcoming);
    expect(repository.getById(created.id)?.lastTakenLabel,
        'Dec 19, 2026, 12:00 PM');
  });
}
