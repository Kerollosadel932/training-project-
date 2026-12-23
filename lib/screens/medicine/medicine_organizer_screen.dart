import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/medicine.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/medicine_status_badge.dart';
import '../../widgets/pill_back_button.dart';

class MedicineOrganizerScreen extends StatefulWidget {
  const MedicineOrganizerScreen({super.key});

  @override
  State<MedicineOrganizerScreen> createState() =>
      _MedicineOrganizerScreenState();
}

class _MedicineOrganizerScreenState extends State<MedicineOrganizerScreen> {
  String _formatTodayHeader(DateTime now) {
    const List<String> weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const List<String> months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return 'Today · ${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  Future<void> _speakSchedule(List<Medicine> medicines) async {
    if (medicines.isEmpty) {
      await AppScope.of(context).tts.speak(
            'You have no medicines scheduled today. Tap Add Medicine to add one.',
          );
      return;
    }
    final List<String> lines = [
      "Today's medicine schedule.",
      ...medicines.map((m) {
        final String notePart = m.notes.isEmpty ? '' : ', ${m.notes}';
        return '${m.name}, ${m.dose}, at ${m.formattedEffectiveTime}, status ${m.status.label}$notePart.';
      }),
    ];
    await AppScope.of(context).tts.speakLines(lines);
  }

  Future<void> _openAddMedicine() async {
    await Navigator.pushNamed(context, AppRoutes.addMedicine);
    if (mounted) setState(() {});
  }

  Future<void> _openDetails(Medicine medicine) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.medicineDetails,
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

  @override
  Widget build(BuildContext context) {
    final AppServices services = AppScope.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color cardBg = isDark ? scheme.surfaceContainer : scheme.surface;
    final Color mutedColor = scheme.onSurfaceVariant;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: ListenableBuilder(
              listenable: services.medicineRepository,
              builder: (context, _) {
                if (!services.medicineRepository.isReady) {
                  final String? error = services.medicineRepository.lastError;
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
                final List<Medicine> medicines =
                    services.medicineRepository.getAll();
                final Medicine? nextDose =
                    services.medicineRepository.getNextDose();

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
                        'Medicine Organizer',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatTodayHeader(DateTime.now()),
                        style: TextStyle(
                          fontSize: 15,
                          color: mutedColor,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildNextDoseCard(
                        nextDose,
                        isDark ? AppColors.darkPrimaryContainer : primary,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => _speakSchedule(medicines),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: scheme.surface,
                          foregroundColor: navy,
                          minimumSize: const Size.fromHeight(48),
                          shape: const StadiumBorder(),
                          side: BorderSide(color: navy, width: 1.6),
                        ),
                        child: Text(
                          "Hear today's schedule",
                          style: TextStyle(
                            color: navy,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        "Today's medicines",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (medicines.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Text(
                            'No medicines added yet. Tap + Add Medicine below to create your schedule.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: mutedColor, fontSize: 14),
                          ),
                        )
                      else
                        ...medicines.map(
                          (medicine) => _MedicineRowCard(
                            medicine: medicine,
                            navy: navy,
                            cardBg: cardBg,
                            mutedColor: mutedColor,
                            onTap: () => _openDetails(medicine),
                          ),
                        ),
                      if (services.medicineRepository.lastError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'Your last medicine change could not be saved. Please retry.',
                            style: TextStyle(color: scheme.error),
                          ),
                        ),
                      const SizedBox(height: 6),
                      ElevatedButton.icon(
                        onPressed: _openAddMedicine,
                        icon: const Icon(Icons.add, color: AppColors.navy),
                        label: const Text(
                          'Add Medicine',
                          style: TextStyle(
                            color: AppColors.navy,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.yellow,
                          foregroundColor: AppColors.navy,
                          minimumSize: const Size.fromHeight(54),
                          shape: const StadiumBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tap a medicine to see its details',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: mutedColor,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.darkSoftYellow
                              : AppColors.softYellow,
                          borderRadius: BorderRadius.circular(14),
                          border:
                              Border.all(color: AppColors.yellow, width: 1.5),
                        ),
                        child: Text(
                          'Reminders only appear inside GuidePath while you have it open. The app does not send phone notifications or alarms in the background. Do not rely on this app alone for your medicines. Ask your doctor or pharmacist.',
                          style: TextStyle(
                            color: navy,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: const AppNavBar(),
    );
  }

  Widget _buildNextDoseCard(Medicine? nextDose, Color primary) {
    if (nextDose == null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: primary,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Next dose',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            SizedBox(height: 4),
            Text(
              'No upcoming doses today',
              style: TextStyle(
                color: AppColors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    final String noteSuffix =
        nextDose.notes.isEmpty ? '' : ' · ${nextDose.notes.toLowerCase()}';
    return Semantics(
      button: true,
      label:
          'Next dose at ${nextDose.formattedEffectiveTime}: ${nextDose.name}. Tap to open reminder.',
      child: Material(
        color: primary,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openReminder(nextDose),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Next dose · ${nextDose.formattedEffectiveTime}',
                      style: TextStyle(
                        color: AppColors.white.withValues(alpha: 0.9),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Icon(
                      Icons.notifications_active_outlined,
                      color: AppColors.white,
                      size: 20,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  nextDose.name,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${nextDose.dose}$noteSuffix',
                  style: TextStyle(
                    color: AppColors.white.withValues(alpha: 0.92),
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MedicineRowCard extends StatelessWidget {
  const _MedicineRowCard({
    required this.medicine,
    required this.navy,
    required this.cardBg,
    required this.mutedColor,
    required this.onTap,
  });

  final Medicine medicine;
  final Color navy;
  final Color cardBg;
  final Color mutedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: navy, width: 1.5),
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
                      medicine.name,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${medicine.formattedEffectiveTime} · ${medicine.dose}',
                      style: TextStyle(
                        fontSize: 13,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              MedicineStatusBadge.fromDoseStatus(medicine.status),
            ],
          ),
        ),
      ),
    );
  }
}
