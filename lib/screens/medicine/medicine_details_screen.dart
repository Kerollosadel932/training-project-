import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/medicine.dart';
import '../../widgets/medicine_status_badge.dart';
import '../../widgets/pill_back_button.dart';

class MedicineDetailsScreen extends StatefulWidget {
  const MedicineDetailsScreen({super.key, this.medicineId});

  final String? medicineId;

  @override
  State<MedicineDetailsScreen> createState() => _MedicineDetailsScreenState();
}

class _MedicineDetailsScreenState extends State<MedicineDetailsScreen> {
  Future<void> _speakDetails(Medicine medicine) async {
    final String instructions =
        medicine.notes.isEmpty ? 'No special instructions' : medicine.notes;
    final String lastTaken = medicine.lastTakenLabel ?? 'Not taken yet';
    await AppScope.of(context).tts.speak(
          '${medicine.name}, ${medicine.dose}. '
          'Schedule: ${medicine.scheduleSummary}. '
          'Instructions: $instructions. '
          'Next dose: ${_nextDoseText(medicine)}. '
          'Last taken: $lastTaken.',
        );
  }

  String _nextDoseText(Medicine medicine) {
    switch (medicine.status) {
      case DoseStatus.taken:
        return 'Completed today (${medicine.formattedTime})';
      case DoseStatus.skipped:
        return 'Skipped today (${medicine.formattedTime})';
      case DoseStatus.snoozed:
        return 'Snoozed until ${medicine.formattedEffectiveTime}';
      case DoseStatus.upcoming:
        return 'Today, ${medicine.formattedEffectiveTime}';
    }
  }

  Future<void> _openEdit(Medicine medicine) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.addMedicine,
      arguments: medicine.id,
    );
    if (mounted) setState(() {});
  }

  Future<void> _openReminder(Medicine medicine) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.medicineReminder,
      arguments: medicine.id,
    );
    if (mounted) setState(() {});
  }

  Future<void> _deleteMedicine(Medicine medicine) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Medicine?'),
        content: Text('Remove "${medicine.name}" from your schedule?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.red,
              foregroundColor: AppColors.white,
              minimumSize: const Size(88, 42),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AppScope.of(context).medicineRepository.delete(medicine.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
              content:
                  Text('Medicine could not be deleted. Please try again.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? id = widget.medicineId;
    final medicineRepo = AppScope.of(context).medicineRepository;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final Color onPrimary = scheme.onPrimary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color cardBg = isDark ? scheme.surfaceContainer : scheme.surface;
    final Color mutedColor = scheme.onSurfaceVariant;
    final Color emergencyRed = isDark ? AppColors.darkRed : AppColors.red;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: ListenableBuilder(
              listenable: medicineRepo,
              builder: (context, _) {
                if (!medicineRepo.isReady) {
                  final String? error = medicineRepo.lastError;
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: error == null
                          ? const CircularProgressIndicator()
                          : Text(
                              'Medicine data could not be loaded. Please sign in again or try later.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: scheme.error),
                            ),
                    ),
                  );
                }
                final Medicine? medicine =
                    id == null ? null : medicineRepo.getById(id);

                if (medicine == null) {
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const PillBackButton(),
                        const SizedBox(height: 24),
                        Text(
                          'Medicine not found.',
                          style: TextStyle(fontSize: 18, color: navy),
                        ),
                      ],
                    ),
                  );
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: PillBackButton(),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Medicine Details',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: primary, width: 1.5),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    medicine.name,
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: navy,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    medicine.dose,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: navy,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Added ${Medicine.formatDate(medicine.addedAt)}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: mutedColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const MedicineStatusBadge(
                              label: 'Active',
                              backgroundColor: AppColors.green,
                              textColor: AppColors.white,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton(
                        onPressed: () => _speakDetails(medicine),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primary,
                          foregroundColor: onPrimary,
                          minimumSize: const Size.fromHeight(50),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          'Hear medicine details',
                          style: TextStyle(
                            color: onPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _DetailInfoCard(
                        label: 'Schedule',
                        value: medicine.scheduleSummary,
                        navy: navy,
                        primary: primary,
                        cardBg: cardBg,
                        mutedColor: mutedColor,
                      ),
                      _DetailInfoCard(
                        label: 'Instructions',
                        value: medicine.notes.isEmpty
                            ? 'No special instructions'
                            : medicine.notes,
                        navy: navy,
                        primary: primary,
                        cardBg: cardBg,
                        mutedColor: mutedColor,
                      ),
                      _DetailInfoCard(
                        label: 'Next dose',
                        value: _nextDoseText(medicine),
                        navy: navy,
                        primary: primary,
                        cardBg: cardBg,
                        mutedColor: mutedColor,
                        trailing: Icon(
                          Icons.notifications_active_outlined,
                          color: primary,
                          size: 20,
                        ),
                        onTap: () => _openReminder(medicine),
                      ),
                      _DetailInfoCard(
                        label: 'Last taken',
                        value: medicine.lastTakenLabel ?? 'Not taken yet',
                        navy: navy,
                        primary: primary,
                        cardBg: cardBg,
                        mutedColor: mutedColor,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _openEdit(medicine),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: scheme.surface,
                                minimumSize: const Size.fromHeight(48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                shape: const StadiumBorder(),
                                side: BorderSide(color: primary, width: 1.6),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Edit',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    color: primary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _deleteMedicine(medicine),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: scheme.surface,
                                minimumSize: const Size.fromHeight(48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                shape: const StadiumBorder(),
                                side: BorderSide(
                                  color: emergencyRed,
                                  width: 1.6,
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Delete',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    color: emergencyRed,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailInfoCard extends StatelessWidget {
  const _DetailInfoCard({
    required this.label,
    required this.value,
    required this.navy,
    required this.primary,
    required this.cardBg,
    required this.mutedColor,
    this.trailing,
    this.onTap,
  });

  final String label;
  final String value;
  final Color navy;
  final Color primary;
  final Color cardBg;
  final Color mutedColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: primary, width: 1.4),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: mutedColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}
