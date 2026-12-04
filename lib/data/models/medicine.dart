enum MedicineFrequency {
  onceDaily('Once daily'),
  twiceDaily('Twice daily'),
  threeTimes('3 times');

  const MedicineFrequency(this.label);
  final String label;
}

enum DoseStatus {
  taken('Taken'),
  upcoming('Upcoming'),
  snoozed('Snoozed'),
  skipped('Skipped');

  const DoseStatus(this.label);
  final String label;
}

class Medicine {
  const Medicine({
    required this.id,
    required this.name,
    required this.dose,
    required this.frequency,
    required this.hour,
    required this.minute,
    this.notes = '',
    required this.addedAt,
    this.status = DoseStatus.upcoming,
    this.lastTakenLabel,
    this.snoozedHour,
    this.snoozedMinute,
  });

  final String id;
  final String name;
  final String dose;
  final MedicineFrequency frequency;
  final int hour;
  final int minute;
  final String notes;
  final DateTime addedAt;
  final DoseStatus status;
  final String? lastTakenLabel;
  final int? snoozedHour;
  final int? snoozedMinute;

  int get effectiveHour =>
      status == DoseStatus.snoozed && snoozedHour != null ? snoozedHour! : hour;

  int get effectiveMinute =>
      status == DoseStatus.snoozed && snoozedMinute != null
          ? snoozedMinute!
          : minute;

  String get formattedTime => formatHourMinute(hour, minute);

  String get formattedEffectiveTime =>
      formatHourMinute(effectiveHour, effectiveMinute);

  String get scheduleSummary => '${frequency.label} · $formattedTime';

  String get titleWithDose => '$name $dose'.trim();

  static String formatHourMinute(int hour, int minute) {
    final int normalizedHour = hour % 24;
    final String period = normalizedHour >= 12 ? 'PM' : 'AM';
    final int displayHour =
        normalizedHour % 12 == 0 ? 12 : normalizedHour % 12;
    final String paddedMinute = minute.toString().padLeft(2, '0');
    return '$displayHour:$paddedMinute $period';
  }

  static String formatDate(DateTime date) {
    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  Medicine copyWith({
    String? name,
    String? dose,
    MedicineFrequency? frequency,
    int? hour,
    int? minute,
    String? notes,
    DoseStatus? status,
    String? lastTakenLabel,
    int? snoozedHour,
    int? snoozedMinute,
    bool clearSnooze = false,
  }) {
    return Medicine(
      id: id,
      name: name ?? this.name,
      dose: dose ?? this.dose,
      frequency: frequency ?? this.frequency,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      notes: notes ?? this.notes,
      addedAt: addedAt,
      status: status ?? this.status,
      lastTakenLabel: lastTakenLabel ?? this.lastTakenLabel,
      snoozedHour: clearSnooze ? null : (snoozedHour ?? this.snoozedHour),
      snoozedMinute: clearSnooze ? null : (snoozedMinute ?? this.snoozedMinute),
    );
  }
}
