import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/medicine.dart';
import '../../widgets/pill_back_button.dart';

class MedicineReminderScreen extends StatefulWidget {
  const MedicineReminderScreen({super.key, this.medicineId});

  final String? medicineId;

  @override
  State<MedicineReminderScreen> createState() => _MedicineReminderScreenState();
}

class _MedicineReminderScreenState extends State<MedicineReminderScreen> {
  Medicine? _resolveMedicine(BuildContext context) {
    final repo = AppScope.of(context).medicineRepository;
    if (widget.medicineId != null && widget.medicineId!.isNotEmpty) {
      return repo.getById(widget.medicineId!);
    }
    return repo.getNextDose();
  }

  Future<void> _speakReminder(Medicine medicine) async {
    final String notes = medicine.notes.isEmpty ? '' : ', ${medicine.notes}';
    await AppScope.of(context).tts.speak(
          'Time for your medicine. ${medicine.name}, ${medicine.dose}, '
          'at ${medicine.formattedEffectiveTime}$notes.',
        );
  }

  Future<void> _markAsTaken(Medicine medicine) async {
    try {
      await AppScope.of(context).medicineRepository.markTaken(medicine.id);
    } catch (_) {
      _showActionError();
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${medicine.name} marked as taken')),
      );
    Navigator.pop(context);
  }

  Future<void> _snooze10Minutes(Medicine medicine) async {
    try {
      await AppScope.of(context)
          .medicineRepository
          .snooze(medicine.id, minutes: 10);
    } catch (_) {
      _showActionError();
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${medicine.name} snoozed for 10 minutes')),
      );
    Navigator.pop(context);
  }

  Future<void> _skipDose(Medicine medicine) async {
    try {
      await AppScope.of(context).medicineRepository.skip(medicine.id);
    } catch (_) {
      _showActionError();
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${medicine.name} dose skipped')),
      );
    Navigator.pop(context);
  }

  void _showActionError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
            content: Text(
                'Medicine reminder could not be updated. Please try again.')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final medicineRepo = AppScope.of(context).medicineRepository;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color mutedColor = scheme.onSurfaceVariant;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          unawaited(AppScope.maybeOf(context)?.tts.stop());
        }
      },
      child: Scaffold(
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
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PillBackButton(),
                          const SizedBox(height: 24),
                          if (error == null)
                            const Center(child: CircularProgressIndicator())
                          else
                            Text(
                              'Medicine data could not be loaded. Please sign in again or try later.',
                              style: TextStyle(color: scheme.error),
                            ),
                        ],
                      ),
                    );
                  }
                  final Medicine? medicine = _resolveMedicine(context);
                  if (medicine == null) {
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PillBackButton(),
                          const SizedBox(height: 24),
                          Text(
                            'No active medicine reminder.',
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
                        Align(
                          alignment: Alignment.centerLeft,
                          child: PillBackButton(
                            onPressed: () async {
                              await AppScope.of(context).tts.stop();
                              if (context.mounted) Navigator.maybePop(context);
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: Container(
                            width: 112,
                            height: 112,
                            decoration: BoxDecoration(
                              color: AppColors.yellow,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFD68F00),
                                width: 3,
                              ),
                            ),
                            child: Center(
                              child: Container(
                                width: 64,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: AppColors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: AppColors.navy,
                                    width: 2.5,
                                  ),
                                ),
                                child: Center(
                                  child: Container(
                                    width: 2.5,
                                    height: 28,
                                    color: AppColors.navy,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            color: AppColors.yellow,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFD68F00),
                              width: 3,
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 64,
                              height: 32,
                              decoration: BoxDecoration(
                                color: AppColors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: AppColors.navy,
                                  width: 2.5,
                                ),
                              ),
                              child: Center(
                                child: Container(
                                  width: 2.5,
                                  height: 28,
                                  color: AppColors.navy,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Time for your medicine',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: primary, width: 1.5),
                        ),
                        child: Column(
                          children: [
                            Text(
                              medicine.name,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: navy,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              medicine.dose,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: navy,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              medicine.notes.isEmpty
                                  ? medicine.formattedEffectiveTime
                                  : '${medicine.formattedEffectiveTime} · ${medicine.notes.toLowerCase()}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                color: mutedColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: () => _speakReminder(medicine),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: scheme.surface,
                          foregroundColor: navy,
                          minimumSize: const Size.fromHeight(48),
                          shape: const StadiumBorder(),
                          side: BorderSide(color: navy, width: 1.6),
                        ),
                        child: Text(
                          'Hear reminder again',
                          style: TextStyle(
                            color: navy,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () => _markAsTaken(medicine),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.green,
                          foregroundColor: AppColors.white,
                          minimumSize: const Size.fromHeight(54),
                          shape: const StadiumBorder(),
                        ),
                        child: const Text(
                          'Mark as Taken',
                          style: TextStyle(
                            color: AppColors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _snooze10Minutes(medicine),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: scheme.surface,
                                minimumSize: const Size.fromHeight(48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                shape: const StadiumBorder(),
                                side: BorderSide(color: primary, width: 1.6),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Snooze 10 min',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    color: primary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _skipDose(medicine),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: scheme.surface,
                                minimumSize: const Size.fromHeight(48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                shape: const StadiumBorder(),
                                side: BorderSide(color: primary, width: 1.6),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Skip dose',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    color: primary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.textCapture,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkSoftYellow
                                : AppColors.softYellow,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.yellow,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            'Not sure which medicine this is? Scan its label before taking it.',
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
      ),
    ),
    );
  }
}
