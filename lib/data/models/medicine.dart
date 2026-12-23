enum MedicineFrequency {
  onceDaily('Once daily'),
  twiceDaily('Twice daily'),
  threeTimes('3 times');

  const MedicineFrequency(this.label);
  final String label;

  static MedicineFrequency fromName(String? raw) {
    for (final MedicineFrequency value in MedicineFrequency.values) {
      if (value.name == raw) return value;
    }
    return MedicineFrequency.onceDaily;
  }
}

enum DoseStatus {
  taken('Taken'),
  upcoming('Upcoming'),
  snoozed('Snoozed'),
  skipped('Skipped');

  const DoseStatus(this.label);
  final String label;

  static DoseStatus fromName(String? raw) {
    for (final DoseStatus value in DoseStatus.values) {
      if (value.name == raw) return value;
    }
    return DoseStatus.upcoming;
  }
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
    this.statusDate,
    this.lastTakenAt,
    this.updatedAt,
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

  /// Local calendar day (`yyyy-MM-dd`) on which [status] was last set. Records
  /// saved before this field existed have none and are never rolled over.
  final String? statusDate;

  /// When the dose was last marked taken.
  final DateTime? lastTakenAt;

  /// When this medicine record was last modified (used for cloud sync ordering).
  final DateTime? updatedAt;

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

  /// Local calendar-day key such as `2026-12-21`.
  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// Describes when a dose was taken relative to [now].
  static String lastTakenText(DateTime taken, DateTime now) {
    final String time = formatHourMinute(taken.hour, taken.minute);
    final int days = DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(taken.year, taken.month, taken.day))
        .inDays;
    if (days == 0) return 'Today, $time';
    if (days == 1) return 'Yesterday, $time';
    return '${formatDate(taken)}, $time';
  }

  /// The dose as it should be shown at [now]: a status set on an earlier day
  /// returns to upcoming, and the "last taken" label is recomputed.
  Medicine rolledOver(DateTime now) {
    Medicine result = this;
    final String? setOn = statusDate;
    if (setOn != null &&
        setOn != dateKey(now) &&
        status != DoseStatus.upcoming) {
      result = result.copyWith(status: DoseStatus.upcoming, clearSnooze: true);
    }
    final DateTime? taken = lastTakenAt;
    if (taken != null) {
      final String label = lastTakenText(taken, now);
      if (label != result.lastTakenLabel) {
        result = result.copyWith(lastTakenLabel: label);
      }
    }
    return result;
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
    String? statusDate,
    DateTime? lastTakenAt,
    DateTime? updatedAt,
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
      statusDate: statusDate ?? this.statusDate,
      lastTakenAt: lastTakenAt ?? this.lastTakenAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'dose': dose,
        'frequency': frequency.name,
        'hour': hour.clamp(0, 23),
        'minute': minute.clamp(0, 59),
        'notes': notes,
        'addedAt': addedAt.toIso8601String(),
        'status': status.name,
        'lastTakenLabel': lastTakenLabel,
        'snoozedHour': snoozedHour?.clamp(0, 23),
        'snoozedMinute': snoozedMinute?.clamp(0, 59),
        'statusDate': statusDate,
        'lastTakenAt': lastTakenAt?.toIso8601String(),
        if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
      };

  factory Medicine.fromJson(Map<String, dynamic> json) {
    final Object? rawAddedAt = json['addedAt'];
    final DateTime parsedAddedAt;
    if (rawAddedAt is DateTime) {
      parsedAddedAt = rawAddedAt;
    } else if (rawAddedAt is int) {
      parsedAddedAt = DateTime.fromMillisecondsSinceEpoch(rawAddedAt);
    } else if (rawAddedAt is String) {
      parsedAddedAt = DateTime.tryParse(rawAddedAt) ?? DateTime.now();
    } else {
      parsedAddedAt = DateTime.now();
    }

    final int? rawSnoozedHour = (json['snoozedHour'] as num?)?.toInt();
    final int? rawSnoozedMinute = (json['snoozedMinute'] as num?)?.toInt();

    return Medicine(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      dose: json['dose'] as String? ?? '',
      frequency: MedicineFrequency.fromName(json['frequency'] as String?),
      hour: ((json['hour'] as num?)?.toInt() ?? 0).clamp(0, 23),
      minute: ((json['minute'] as num?)?.toInt() ?? 0).clamp(0, 59),
      notes: json['notes'] as String? ?? '',
      addedAt: parsedAddedAt,
      status: DoseStatus.fromName(json['status'] as String?),
      lastTakenLabel: json['lastTakenLabel'] as String?,
      snoozedHour: rawSnoozedHour?.clamp(0, 23),
      snoozedMinute: rawSnoozedMinute?.clamp(0, 59),
      statusDate: json['statusDate'] as String?,
      lastTakenAt: json['lastTakenAt'] is String
          ? DateTime.tryParse(json['lastTakenAt'] as String)
          : null,
      updatedAt: _parseOptionalDateTime(json['updatedAt']),
    );
  }

  static DateTime? _parseOptionalDateTime(Object? raw) {
    if (raw is DateTime) return raw;
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }
}
