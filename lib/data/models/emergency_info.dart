class EmergencyInfo {
  const EmergencyInfo({
    this.name = '',
    this.phone = '',
    this.bloodType = '',
    this.allergy = '',
    this.note = '',
  });

  final String name;
  final String phone;
  final String bloodType;
  final String allergy;
  final String note;

  bool get isEmpty =>
      name.trim().isEmpty &&
      phone.trim().isEmpty &&
      bloodType.trim().isEmpty &&
      allergy.trim().isEmpty &&
      note.trim().isEmpty;

  EmergencyInfo copyWith({
    String? name,
    String? phone,
    String? bloodType,
    String? allergy,
    String? note,
  }) =>
      EmergencyInfo(
        name: name ?? this.name,
        phone: phone ?? this.phone,
        bloodType: bloodType ?? this.bloodType,
        allergy: allergy ?? this.allergy,
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'phone': phone,
        'bloodType': bloodType,
        'allergy': allergy,
        'note': note,
      };

  factory EmergencyInfo.fromJson(Map<String, dynamic> json) => EmergencyInfo(
        name: json['name'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        bloodType: json['bloodType'] as String? ?? '',
        allergy: json['allergy'] as String? ?? '',
        note: json['note'] as String? ?? '',
      );
}
