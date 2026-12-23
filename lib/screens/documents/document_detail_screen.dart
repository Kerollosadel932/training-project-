import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../data/models/scanned_document.dart';
import '../../data/models/auth_user.dart';
import '../../widgets/pill_back_button.dart';

class DocumentDetailScreen extends StatefulWidget {
  const DocumentDetailScreen({super.key, this.documentId});

  final String? documentId;

  @override
  State<DocumentDetailScreen> createState() => _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends State<DocumentDetailScreen> {
  final ImagePicker _picker = ImagePicker();
  ScannedDocument? _document;
  bool _loading = true;
  String? _error;
  String? _uid;
  StreamSubscription<AuthUser?>? _authSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final services = AppScope.of(context);
      _authSubscription = services.auth.authStateChanges.listen(_onUserChanged);
      _load();
    });
  }

  Future<void> _onUserChanged(AuthUser? user) async {
    final String? uid = user?.id;
    if (uid == _uid) return;
    _uid = uid;
    final repository = AppScope.of(context).documentRepository;
    setState(() {
      _document = null;
      _loading = true;
      _error = null;
    });
    try {
      if (uid == null) {
        await repository.clearUser();
      } else {
        await repository.bindUser(uid);
      }
      if (mounted && uid != null) await _load();
      if (mounted && uid == null) setState(() => _loading = false);
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Document could not be loaded. Please try again.';
        });
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final String? id = widget.documentId;
    if (id == null || id.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      final ScannedDocument? doc =
          await AppScope.of(context).documentRepository.getDocumentById(id);
      if (!mounted) return;
      setState(() {
        _document = doc;
        _error = null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _document = null;
        _error = 'Document could not be loaded. Please try again.';
        _loading = false;
      });
    }
  }

  Future<void> _save(ScannedDocument updated) async {
    try {
      await AppScope.of(context).documentRepository.updateDocument(updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Document changes could not be saved.')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _document = updated);
  }

  Future<void> _renameDocument() async {
    final ScannedDocument? doc = _document;
    if (doc == null) return;
    final String? newName = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDocumentDialog(initialName: doc.name),
    );
    if (newName == null || !mounted) return;
    await _save(doc.copyWith(name: newName));
  }

  Future<void> _deleteDocument() async {
    final ScannedDocument? doc = _document;
    if (doc == null) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Document?'),
        content: Text('Delete "${doc.name}" and all its pages?'),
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
      await AppScope.of(context).documentRepository.deleteDocument(doc.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Document could not be deleted.')),
        );
      }
      return;
    }
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _addPage() async {
    final ScannedDocument? doc = _document;
    if (doc == null) return;
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Scan with Camera'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose Image File'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1400,
        imageQuality: 80,
      );
      if (file == null || !mounted) return;
      final Uint8List bytes = await file.readAsBytes();
      if (!mounted) return;
      final DocumentPage page =
          await AppScope.of(context).documentRepository.addPage(doc.id, bytes);
      if (!mounted) return;
      setState(() {
        _document = doc.copyWith(pages: [...doc.pages, page]);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add page: $e')),
      );
    }
  }

  Future<void> _movePage(int index, int delta) async {
    final ScannedDocument? doc = _document;
    if (doc == null) return;
    final int target = index + delta;
    if (target < 0 || target >= doc.pages.length) return;
    final List<DocumentPage> next = List<DocumentPage>.from(doc.pages);
    final DocumentPage moved = next.removeAt(index);
    next.insert(target, moved);
    await _save(doc.copyWith(pages: next));
  }

  Future<void> _rotatePage(int index) async {
    final ScannedDocument? doc = _document;
    if (doc == null) return;
    final List<DocumentPage> next = List<DocumentPage>.from(doc.pages);
    final DocumentPage current = next[index];
    next[index] = current.copyWith(
        rotationQuarterTurns: current.rotationQuarterTurns + 1);
    await _save(doc.copyWith(pages: next));
  }

  Future<void> _deletePage(int index) async {
    final ScannedDocument? doc = _document;
    if (doc == null) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete page?'),
        content: Text('Remove Page ${index + 1} from ${doc.name}?'),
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
    final List<DocumentPage> next = List<DocumentPage>.from(doc.pages)
      ..removeAt(index);
    await _save(doc.copyWith(pages: next));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color cardBg = isDark ? scheme.surfaceContainer : scheme.surface;
    final Color subtleBg =
        isDark ? scheme.surfaceContainerHighest : scheme.surfaceContainer;
    final Color emergencyRed = isDark ? AppColors.darkRed : AppColors.red;
    final ScannedDocument? doc = _document;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : doc == null
                    ? Center(
                        child: Text(_error ?? 'Document not found.'),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: PillBackButton(),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: primary, width: 1.8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    '${doc.name} · ${doc.pages.length} ${doc.pages.length == 1 ? 'page' : 'pages'}',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: navy,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _renameDocument,
                                          style: OutlinedButton.styleFrom(
                                            minimumSize:
                                                const Size.fromHeight(44),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                            shape: const StadiumBorder(),
                                            side: BorderSide(
                                              color: primary,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              'Rename',
                                              textAlign: TextAlign.center,
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                color: primary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _deleteDocument,
                                          style: OutlinedButton.styleFrom(
                                            minimumSize:
                                                const Size.fromHeight(44),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                            shape: const StadiumBorder(),
                                            side: BorderSide(
                                              color: emergencyRed,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              'Delete Document',
                                              textAlign: TextAlign.center,
                                              maxLines: 1,
                                              softWrap: false,
                                              style: TextStyle(
                                                color: emergencyRed,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  if (doc.pages.isEmpty)
                                    Container(
                                      padding: const EdgeInsets.all(18),
                                      decoration: BoxDecoration(
                                        color: subtleBg,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        'No pages in this document yet. Tap + Add Page below.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            color: scheme.onSurfaceVariant),
                                      ),
                                    )
                                  else
                                    ...List.generate(doc.pages.length, (index) {
                                      final DocumentPage page =
                                          doc.pages[index];
                                      return Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 10),
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: cardBg,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: primary,
                                            width: 1.3,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  width: 44,
                                                  height: 52,
                                                  clipBehavior: Clip.antiAlias,
                                                  decoration: BoxDecoration(
                                                    color: subtleBg,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                    border: Border.all(
                                                      color:
                                                          scheme.outlineVariant,
                                                    ),
                                                  ),
                                                  child: !page.hasImage
                                                      ? Icon(
                                                          Icons
                                                              .description_outlined,
                                                          color: primary,
                                                        )
                                                      : RotatedBox(
                                                          quarterTurns: page
                                                              .rotationQuarterTurns,
                                                          child: page
                                                                  .hasNetworkImage
                                                              ? Image.network(
                                                                  page.imageUrl!,
                                                                  fit: BoxFit
                                                                      .cover,
                                                                  loadingBuilder:
                                                                      (
                                                                    _,
                                                                    child,
                                                                    progress,
                                                                  ) {
                                                                    if (progress ==
                                                                        null) {
                                                                      return child;
                                                                    }
                                                                    return const Center(
                                                                      child:
                                                                          SizedBox(
                                                                        width:
                                                                            18,
                                                                        height:
                                                                            18,
                                                                        child: CircularProgressIndicator(
                                                                            strokeWidth:
                                                                                2),
                                                                      ),
                                                                    );
                                                                  },
                                                                  errorBuilder:
                                                                      (
                                                                    _,
                                                                    __,
                                                                    ___,
                                                                  ) =>
                                                                          Icon(
                                                                    Icons
                                                                        .description_outlined,
                                                                    color:
                                                                        primary,
                                                                  ),
                                                                )
                                                              : Image.memory(
                                                                  page.bytes,
                                                                  fit: BoxFit
                                                                      .cover,
                                                                  errorBuilder:
                                                                      (
                                                                    _,
                                                                    __,
                                                                    ___,
                                                                  ) =>
                                                                          Icon(
                                                                    Icons
                                                                        .description_outlined,
                                                                    color:
                                                                        primary,
                                                                  ),
                                                                ),
                                                        ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    'Page ${index + 1}',
                                                    style: TextStyle(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: navy,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                _pageChip(
                                                  context,
                                                  label: 'Up',
                                                  color: primary,
                                                  onPressed: index > 0
                                                      ? () =>
                                                          _movePage(index, -1)
                                                      : null,
                                                ),
                                                _pageChip(
                                                  context,
                                                  label: 'Down',
                                                  color: primary,
                                                  onPressed: index <
                                                          doc.pages.length - 1
                                                      ? () =>
                                                          _movePage(index, 1)
                                                      : null,
                                                ),
                                                _pageChip(
                                                  context,
                                                  label: 'Rotate',
                                                  color: primary,
                                                  onPressed: () =>
                                                      _rotatePage(index),
                                                ),
                                                _pageChip(
                                                  context,
                                                  label: 'Delete',
                                                  color: emergencyRed,
                                                  onPressed: () =>
                                                      _deletePage(index),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
                                  const SizedBox(height: 6),
                                  ElevatedButton.icon(
                                    onPressed: _addPage,
                                    icon: const Icon(
                                      Icons.add,
                                      color: AppColors.navy,
                                    ),
                                    label: const Text(
                                      'Add Page',
                                      style: TextStyle(
                                        color: AppColors.navy,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 17,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.yellow,
                                      minimumSize: const Size.fromHeight(50),
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
          ),
        ),
      ),
    );
  }

  Widget _pageChip(
    BuildContext context, {
    required String label,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        side: BorderSide(
          color: onPressed == null ? scheme.outlineVariant : color,
          width: 1.3,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: onPressed == null ? scheme.onSurfaceVariant : color,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _RenameDocumentDialog extends StatefulWidget {
  const _RenameDocumentDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameDocumentDialog> createState() => _RenameDocumentDialogState();
}

class _RenameDocumentDialogState extends State<_RenameDocumentDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename Document'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _ctrl,
          decoration: const InputDecoration(
            labelText: 'Document name',
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          validator: (v) => Validators.nonEmpty(v, 'document name'),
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
            Navigator.pop(context, _ctrl.text.trim());
          },
          style: ElevatedButton.styleFrom(minimumSize: const Size(88, 42)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
