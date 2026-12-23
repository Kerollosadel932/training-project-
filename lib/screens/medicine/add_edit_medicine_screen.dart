import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../data/models/medicine.dart';
import '../../data/models/ocr_result.dart';
import '../../data/repositories/medicine_repository.dart';
import '../../widgets/camera_capture_view.dart';
import '../../widgets/pill_back_button.dart';

class AddEditMedicineScreen extends StatefulWidget {
  const AddEditMedicineScreen({super.key, this.medicineId});

  final String? medicineId;

  @override
  State<AddEditMedicineScreen> createState() => _AddEditMedicineScreenState();
}

class _AddEditMedicineScreenState extends State<AddEditMedicineScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _doseController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  Medicine? _editingMedicine;
  MedicineFrequency _frequency = MedicineFrequency.onceDaily;
  int _hour = 13;
  int _minute = 0;
  bool _initialized = false;
  bool _scanning = false;
  bool _saving = false;
  MedicineRepository? _listenedRepository;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repository = AppScope.of(context).medicineRepository;
    if (!identical(repository, _listenedRepository)) {
      _listenedRepository?.removeListener(_onRepositoryChanged);
      _listenedRepository = repository;
      repository.addListener(_onRepositoryChanged);
    }
    _initializeFromRepository();
  }

  void _onRepositoryChanged() {
    if (!mounted) return;
    if (!_initialized) _initializeFromRepository();
    if (mounted) setState(() {});
  }

  void _initializeFromRepository() {
    final MedicineRepository? repository = _listenedRepository;
    if (repository == null) return;
    if (_initialized || !repository.isReady) return;
    _initialized = true;
    final String? id = widget.medicineId;
    if (id != null && id.isNotEmpty) {
      final Medicine? existing =
          AppScope.of(context).medicineRepository.getById(id);
      if (existing != null) {
        _editingMedicine = existing;
        _nameController.text = existing.name;
        _doseController.text = existing.dose;
        _notesController.text = existing.notes;
        _frequency = existing.frequency;
        _hour = existing.hour;
        _minute = existing.minute;
      }
    }
  }

  @override
  void dispose() {
    _listenedRepository?.removeListener(_onRepositoryChanged);
    _nameController.dispose();
    _doseController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _adjustTime(int deltaMinutes) {
    final int total = (_hour * 60 + _minute + deltaMinutes) % (24 * 60);
    final int normalized = total < 0 ? total + 24 * 60 : total;
    setState(() {
      _hour = normalized ~/ 60;
      _minute = normalized % 60;
    });
  }

  Future<void> _pickTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _hour = picked.hour;
      _minute = picked.minute;
    });
  }

  Future<void> _scanMedicineLabel() async {
    final Uint8List? bytes = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute<Uint8List>(
        builder: (scanContext) => CameraCaptureView(
          title: 'Scan Medicine Label',
          viewportInstruction: 'Point camera at medicine box',
          captureInstruction: 'Tap Capture Text to read the medicine label.',
          captureButtonLabel: 'Capture Label',
          captureIcon: Icons.document_scanner_outlined,
          showDashedFrame: true,
          onImageCaptured: (Uint8List captured) =>
              Navigator.pop(scanContext, captured),
        ),
      ),
    );
    if (bytes == null || !mounted) return;

    setState(() => _scanning = true);
    final AppServices services = AppScope.of(context);
    final String lang = services.settings?.lang ?? 'en';
    final OcrResult ocr =
        await services.ocr.recognizeText(bytes, languageCode: lang);
    if (!mounted) return;
    setState(() => _scanning = false);

    if (!ocr.hasText) {
      final String msg = ocr.errorMessage ??
          'Could not read text from the medicine label. Please enter details manually.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
      await services.tts.speak(msg);
      return;
    }

    setState(() {
      _nameController.text = ocr.lines.first;
      if (ocr.lines.length >= 2) {
        _doseController.text = ocr.lines[1];
      }
      if (ocr.lines.length >= 3) {
        _notesController.text = ocr.lines.skip(2).join(' · ');
      }
    });
    await services.tts.speak('Scanned label: ${ocr.fullText}');
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    final AppServices services = AppScope.of(context);
    final repository = services.medicineRepository;
    if (!repository.isReady ||
        (widget.medicineId != null && _editingMedicine == null)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
              content: Text(
                  'Medicine data is not ready. Please return and try again.')),
        );
      return;
    }

    setState(() => _saving = true);
    try {
      if (_editingMedicine == null) {
        await repository.add(
          name: _nameController.text,
          dose: _doseController.text,
          frequency: _frequency,
          hour: _hour,
          minute: _minute,
          notes: _notesController.text,
        );
      } else {
        await repository.update(
          _editingMedicine!.copyWith(
            name: _nameController.text.trim(),
            dose: _doseController.text.trim(),
            frequency: _frequency,
            hour: _hour,
            minute: _minute,
            notes: _notesController.text.trim(),
            clearSnooze: true,
          ),
        );
      }
    } catch (error, stackTrace) {
      debugPrint(
        'AddEditMedicineScreen._save failed '
        '(editing=${_editingMedicine != null}): $error\n$stackTrace',
      );
      if (!mounted) return;
      final String message = error is StateError
          ? 'Your account session changed. Please return and try again.'
          : 'Medicine could not be saved. Please try again.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      return;
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
              _editingMedicine == null ? 'Medicine saved' : 'Medicine updated'),
        ),
      );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final repository = AppScope.of(context).medicineRepository;
    if (!repository.isReady) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: PillBackButton(),
                ),
              ),
              Expanded(
                child: Center(
                  child: repository.lastError == null
                      ? const CircularProgressIndicator()
                      : const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Medicine data could not be loaded. Please sign in again or try later.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final Color onPrimary = scheme.onPrimary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color cardBg = isDark ? scheme.surfaceContainer : scheme.surface;
    final Color mutedColor = scheme.onSurfaceVariant;
    final bool isEditing = _editingMedicine != null;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: PillBackButton(),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isEditing ? 'Edit Medicine' : 'Add Medicine',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _scanning ? null : _scanMedicineLabel,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.yellow,
                        foregroundColor: AppColors.navy,
                        minimumSize: const Size.fromHeight(52),
                        shape: const StadiumBorder(),
                      ),
                      child: _scanning
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: AppColors.navy,
                              ),
                            )
                          : const Text(
                              'Scan Medicine Label',
                              style: TextStyle(
                                color: AppColors.navy,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Point the camera at the box and hear the details',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: mutedColor, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'or enter manually',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: mutedColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _fieldLabel('Medicine name', navy),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _nameController,
                      textInputAction: TextInputAction.next,
                      decoration: _inputDecoration(
                          'e.g. Vitamin D', navy, primary, cardBg),
                      validator: (v) => Validators.nonEmpty(v, 'medicine name'),
                    ),
                    const SizedBox(height: 12),
                    _fieldLabel('Dose', navy),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _doseController,
                      textInputAction: TextInputAction.next,
                      decoration: _inputDecoration(
                        'e.g. 1000 IU · 1 capsule',
                        navy,
                        primary,
                        cardBg,
                      ),
                      validator: (v) => Validators.nonEmpty(v, 'dose'),
                    ),
                    const SizedBox(height: 12),
                    _fieldLabel('How often', navy),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: navy, width: 1.5),
                      ),
                      child: Row(
                        children: MedicineFrequency.values.map((freq) {
                          final bool selected = _frequency == freq;
                          return Expanded(
                            child: Semantics(
                              button: true,
                              selected: selected,
                              label: freq.label,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(26),
                                onTap: () => setState(() => _frequency = freq),
                                child: Container(
                                  height: 44,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color:
                                        selected ? primary : Colors.transparent,
                                    borderRadius: BorderRadius.circular(26),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        freq.label,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: TextStyle(
                                          color: selected ? onPrimary : navy,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _fieldLabel('Reminder time', navy),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _TimeStepButton(
                          icon: Icons.remove,
                          label: 'Decrease reminder time',
                          color: primary,
                          backgroundColor: cardBg,
                          onTap: () => _adjustTime(-15),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _pickTime,
                            child: Container(
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: navy, width: 1.5),
                              ),
                              child: Text(
                                Medicine.formatHourMinute(_hour, _minute),
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: navy,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _TimeStepButton(
                          icon: Icons.add,
                          label: 'Increase reminder time',
                          color: primary,
                          backgroundColor: cardBg,
                          onTap: () => _adjustTime(15),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _fieldLabel('Notes (optional)', navy),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _notesController,
                      textInputAction: TextInputAction.done,
                      decoration: _inputDecoration(
                        'e.g. Take with lunch',
                        navy,
                        primary,
                        cardBg,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: OutlinedButton(
                            onPressed: () => Navigator.maybePop(context),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: scheme.surface,
                              foregroundColor: navy,
                              minimumSize: const Size.fromHeight(50),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              shape: const StadiumBorder(),
                              side: BorderSide(color: navy, width: 1.5),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Cancel',
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: navy,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: ElevatedButton(
                            onPressed: _saving ? null : _save,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.yellow,
                              foregroundColor: AppColors.navy,
                              minimumSize: const Size.fromHeight(50),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Save Medicine',
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(String label, Color navy) => Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: navy,
        ),
      );

  InputDecoration _inputDecoration(
    String hint,
    Color navy,
    Color primary,
    Color fillColor,
  ) {
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: navy, width: 1.5),
    );
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      enabledBorder: border,
      border: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: primary, width: 2),
      ),
    );
  }
}

class _TimeStepButton extends StatelessWidget {
  const _TimeStepButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.backgroundColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color backgroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color, width: 1.6),
          ),
          child: Icon(icon, color: color, size: 24),
        ),
      ),
    );
  }
}
