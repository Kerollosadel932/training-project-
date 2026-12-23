import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../data/models/auth_user.dart';
import '../../data/models/emergency_contact.dart';
import '../../data/models/emergency_info.dart';
import '../../services/emergency_service.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/pill_back_button.dart';

class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  List<EmergencyContact> _contacts = [];
  EmergencyInfo _info = const EmergencyInfo();
  bool _loading = true;
  String? _dataError;
  StreamSubscription<AuthUser?>? _authSubscription;
  String? _screenUid;
  bool _showSosConfirm = false;
  bool _sendingSos = false;
  String? _sosStatusMessage;
  bool _sosDispatched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final AppServices services = AppScope.of(context);
      _authSubscription = services.auth.authStateChanges.listen(_onAuthChanged);
      _loadData();
    });
  }

  Future<void> _onAuthChanged(AuthUser? user) async {
    final String? uid = user?.id;
    if (uid == _screenUid) return;
    _screenUid = uid;
    final AppServices services = AppScope.of(context);
    setState(() {
      _contacts = [];
      _info = const EmergencyInfo();
      _dataError = null;
      _loading = true;
    });
    if (uid == null) {
      await services.emergencyRepository.clearUser();
    } else {
      await services.emergencyRepository.bindUser(uid);
    }
    if (mounted && uid != null) await _loadData();
    if (mounted && uid == null) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    final AppServices services = AppScope.of(context);
    try {
      final List<EmergencyContact> contacts =
          await services.emergencyRepository.getContacts();
      final EmergencyInfo info =
          await services.emergencyRepository.getEmergencyInfo();
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        _info = info;
        _dataError = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _contacts = [];
        _info = const EmergencyInfo();
        _dataError = error is StateError
            ? error.message.toString()
            : 'Emergency data could not be loaded. Please try again.';
        _loading = false;
      });
    }
  }

  void _showSaveError(Object error) {
    if (!mounted) return;
    final String message = error is StateError
        ? error.message.toString()
        : 'Emergency data could not be saved. Please try again.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmSos() async {
    setState(() {
      _sendingSos = true;
      _sosStatusMessage = null;
    });
    final AppServices services = AppScope.of(context);
    final SosDispatchResult result =
        await services.emergencyService.sendSosAlert(
      contacts: _contacts,
      info: _info,
    );
    if (!mounted) return;
    setState(() {
      _sendingSos = false;
      _showSosConfirm = false;
      _sosDispatched = result.dispatched;
      _sosStatusMessage = result.message;
    });
    await services.tts.speak(result.message);
  }

  Future<void> _openContactDialog({EmergencyContact? existing}) async {
    final EmergencyContact? saved = await showDialog<EmergencyContact>(
      context: context,
      builder: (_) => _ContactDialog(existing: existing),
    );
    if (saved == null || !mounted) return;
    final List<EmergencyContact> next = List<EmergencyContact>.from(_contacts);
    if (existing == null) {
      next.add(saved);
    } else {
      final int idx = next.indexWhere((c) => c.id == existing.id);
      if (idx != -1) next[idx] = saved;
    }
    try {
      await AppScope.of(context).emergencyRepository.saveContact(saved);
    } catch (error) {
      _showSaveError(error);
      return;
    }
    if (!mounted) return;
    setState(() => _contacts = next);
  }

  Future<void> _deleteContact(EmergencyContact contact) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text(
          'Remove ${contact.name} (${contact.phone}) from your emergency contacts?',
        ),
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
    final List<EmergencyContact> next =
        _contacts.where((c) => c.id != contact.id).toList();
    try {
      await AppScope.of(context).emergencyRepository.deleteContact(contact.id);
    } catch (error) {
      _showSaveError(error);
      return;
    }
    if (!mounted) return;
    setState(() => _contacts = next);
  }

  Future<void> _editEmergencyInfo() async {
    final EmergencyInfo? updated = await showDialog<EmergencyInfo>(
      context: context,
      builder: (_) => _EmergencyInfoDialog(initialInfo: _info),
    );
    if (updated == null || !mounted) return;
    try {
      await AppScope.of(context).emergencyRepository.saveEmergencyInfo(updated);
    } catch (error) {
      _showSaveError(error);
      return;
    }
    if (!mounted) return;
    setState(() => _info = updated);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color emergencyRed = isDark ? AppColors.darkRed : AppColors.red;
    final Color emergencySoftRed =
        isDark ? AppColors.darkSoftRed : AppColors.softRed;
    final Color cardBg = isDark ? scheme.surfaceContainer : scheme.surface;
    final Color mutedColor = scheme.onSurfaceVariant;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_dataError != null)
                          Semantics(
                            liveRegion: true,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                _dataError!,
                                style: TextStyle(color: scheme.error),
                              ),
                            ),
                          ),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: PillBackButton(),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Emergency Assistance',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 20,
                          ),
                          decoration: BoxDecoration(
                            color: emergencySoftRed,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: emergencyRed, width: 2),
                          ),
                          child: Column(
                            children: [
                              Semantics(
                                button: true,
                                label: 'SOS. Tap SOS to request emergency help',
                                child: InkWell(
                                  onTap: () => setState(() {
                                    _showSosConfirm = true;
                                    _sosStatusMessage = null;
                                  }),
                                  customBorder: const CircleBorder(),
                                  child: Container(
                                    width: 112,
                                    height: 112,
                                    alignment: Alignment.center,
                                    decoration: const BoxDecoration(
                                      color: AppColors.red,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Text(
                                      'SOS',
                                      style: TextStyle(
                                        color: AppColors.white,
                                        fontSize: 36,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Tap SOS to request emergency help',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: emergencyRed,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'You will be asked to confirm first',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: mutedColor,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_showSosConfirm) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: emergencyRed,
                                width: 1.8,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Send emergency alert now?',
                                  style: TextStyle(
                                    color: emergencyRed,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Your contacts will be notified.',
                                  style: TextStyle(color: navy, fontSize: 14),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: _sendingSos
                                            ? null
                                            : () => setState(
                                                  () => _showSosConfirm = false,
                                                ),
                                        style: OutlinedButton.styleFrom(
                                          minimumSize:
                                              const Size.fromHeight(46),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          shape: const StadiumBorder(),
                                          side: BorderSide(
                                            color: navy,
                                            width: 1.5,
                                          ),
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
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed:
                                            _sendingSos ? null : _confirmSos,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.red,
                                          foregroundColor: AppColors.white,
                                          minimumSize:
                                              const Size.fromHeight(46),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          shape: const StadiumBorder(),
                                        ),
                                        child: _sendingSos
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: AppColors.white,
                                                ),
                                              )
                                            : const FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  'Confirm',
                                                  textAlign: TextAlign.center,
                                                  maxLines: 1,
                                                  softWrap: false,
                                                  style: TextStyle(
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
                          ),
                        ],
                        if (_sosStatusMessage != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: _sosDispatched
                                  ? (isDark
                                      ? AppColors.darkSoftGreen
                                      : AppColors.softGreen)
                                  : (isDark
                                      ? AppColors.darkSoftYellow
                                      : AppColors.softYellow),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _sosDispatched
                                    ? (isDark
                                        ? AppColors.darkGreen
                                        : AppColors.green)
                                    : AppColors.yellow,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              _sosStatusMessage!,
                              style: TextStyle(
                                color: navy,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Text(
                          'Emergency Contacts',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (_contacts.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Text(
                              'No emergency contacts saved yet. Tap + Add Contact to add one.',
                              style: TextStyle(color: mutedColor),
                            ),
                          )
                        else
                          ..._contacts.map(
                            (contact) => Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: navy,
                                  width: 1.4,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          contact.name,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: navy,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          contact.phone,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: mutedColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: () =>
                                        _openContactDialog(existing: contact),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 36),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      shape: const StadiumBorder(),
                                      side: BorderSide(
                                        color: primary,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      'Edit',
                                      style: TextStyle(
                                        color: primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed: () => _deleteContact(contact),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 36),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      shape: const StadiumBorder(),
                                      side: BorderSide(
                                        color: emergencyRed,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      'Delete',
                                      style: TextStyle(
                                        color: emergencyRed,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        ElevatedButton.icon(
                          onPressed: () => _openContactDialog(),
                          icon: const Icon(Icons.add, color: AppColors.navy),
                          label: const Text(
                            'Add Contact',
                            style: TextStyle(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.yellow,
                            minimumSize: const Size.fromHeight(52),
                            shape: const StadiumBorder(),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Emergency Information',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: navy,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: _editEmergencyInfo,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                shape: const StadiumBorder(),
                                side: BorderSide(color: primary, width: 1.5),
                              ),
                              child: Text(
                                'Edit',
                                style: TextStyle(
                                  color: primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: primary, width: 1.4),
                          ),
                          child: _info.isEmpty
                              ? Text(
                                  'No emergency information saved yet. Tap Edit to add your medical details and note.',
                                  style: TextStyle(color: mutedColor),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (_info.name.isNotEmpty)
                                      _infoLine('Name: ${_info.name}', navy),
                                    if (_info.phone.isNotEmpty)
                                      _infoLine('Phone: ${_info.phone}', navy),
                                    if (_info.bloodType.isNotEmpty ||
                                        _info.allergy.isNotEmpty)
                                      _infoLine(
                                        [
                                          if (_info.bloodType.isNotEmpty)
                                            'Blood type: ${_info.bloodType}',
                                          if (_info.allergy.isNotEmpty)
                                            'Allergy: ${_info.allergy}',
                                        ].join(' · '),
                                        navy,
                                      ),
                                    if (_info.note.isNotEmpty)
                                      _infoLine('Note: ${_info.note}', navy),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
      bottomNavigationBar: const AppNavBar(),
    );
  }

  Widget _infoLine(String text, Color navy) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          text,
          style: TextStyle(fontSize: 15, color: navy, height: 1.35),
        ),
      );
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog({this.existing});

  final EmergencyContact? existing;

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _phoneCtrl =
      TextEditingController(text: widget.existing?.phone ?? '');

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Contact' : 'Edit Contact'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameCtrl,
              inputFormatters: [LengthLimitingTextInputFormatter(120)],
              decoration: const InputDecoration(
                labelText: 'Contact name',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              validator: (v) => Validators.nonEmpty(v, 'contact name'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneCtrl,
              inputFormatters: [LengthLimitingTextInputFormatter(30)],
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone number',
                hintText: '+20 100 123 4567',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              validator: Validators.phone,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              EmergencyContact(
                id: widget.existing?.id ??
                    DateTime.now().microsecondsSinceEpoch.toString(),
                name: _nameCtrl.text.trim(),
                phone: _phoneCtrl.text.trim(),
              ),
            );
          },
          style: ElevatedButton.styleFrom(minimumSize: const Size(88, 42)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EmergencyInfoDialog extends StatefulWidget {
  const _EmergencyInfoDialog({required this.initialInfo});

  final EmergencyInfo initialInfo;

  @override
  State<_EmergencyInfoDialog> createState() => _EmergencyInfoDialogState();
}

class _EmergencyInfoDialogState extends State<_EmergencyInfoDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.initialInfo.name);
  late final TextEditingController _phoneCtrl =
      TextEditingController(text: widget.initialInfo.phone);
  late final TextEditingController _bloodCtrl =
      TextEditingController(text: widget.initialInfo.bloodType);
  late final TextEditingController _allergyCtrl =
      TextEditingController(text: widget.initialInfo.allergy);
  late final TextEditingController _noteCtrl =
      TextEditingController(text: widget.initialInfo.note);

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _bloodCtrl.dispose();
    _allergyCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Emergency Information'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtrl,
                inputFormatters: [LengthLimitingTextInputFormatter(120)],
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneCtrl,
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Your phone',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? null
                    : Validators.phone(v),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _bloodCtrl,
                inputFormatters: [LengthLimitingTextInputFormatter(16)],
                decoration: const InputDecoration(
                  labelText: 'Blood type (e.g. O+)',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _allergyCtrl,
                inputFormatters: [LengthLimitingTextInputFormatter(300)],
                decoration: const InputDecoration(
                  labelText: 'Allergies',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _noteCtrl,
                inputFormatters: [LengthLimitingTextInputFormatter(500)],
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Emergency note',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              EmergencyInfo(
                name: _nameCtrl.text.trim(),
                phone: _phoneCtrl.text.trim(),
                bloodType: _bloodCtrl.text.trim(),
                allergy: _allergyCtrl.text.trim(),
                note: _noteCtrl.text.trim(),
              ),
            );
          },
          style: ElevatedButton.styleFrom(minimumSize: const Size(88, 42)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
