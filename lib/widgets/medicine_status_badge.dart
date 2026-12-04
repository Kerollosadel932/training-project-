import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../data/models/medicine.dart';

class MedicineStatusBadge extends StatelessWidget {
  const MedicineStatusBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    this.borderColor,
  });

  factory MedicineStatusBadge.fromDoseStatus(DoseStatus status) {
    switch (status) {
      case DoseStatus.taken:
        return const MedicineStatusBadge(
          label: 'Taken',
          backgroundColor: AppColors.green,
          textColor: AppColors.white,
        );
      case DoseStatus.upcoming:
        return const MedicineStatusBadge(
          label: 'Upcoming',
          backgroundColor: AppColors.softYellow,
          textColor: Color(0xFF7A4F00),
          borderColor: AppColors.yellow,
        );
      case DoseStatus.snoozed:
        return const MedicineStatusBadge(
          label: 'Snoozed',
          backgroundColor: AppColors.offWhite,
          textColor: AppColors.blue,
          borderColor: AppColors.blue,
        );
      case DoseStatus.skipped:
        return const MedicineStatusBadge(
          label: 'Skipped',
          backgroundColor: AppColors.offWhite,
          textColor: AppColors.muted,
          borderColor: AppColors.borderGray,
        );
    }
  }

  final String label;
  final Color backgroundColor;
  final Color textColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1.4)
            : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
