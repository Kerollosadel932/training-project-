import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/app_services.dart';
import '../../core/constants/app_dimens.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../data/models/scanned_document.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/pill_back_button.dart';

class DocumentManagerScreen extends StatefulWidget {
  const DocumentManagerScreen({super.key});

  @override
  State<DocumentManagerScreen> createState() => _DocumentManagerScreenState();
}

class _DocumentManagerScreenState extends State<DocumentManagerScreen> {
  final ImagePicker _picker = ImagePicker();
  List<ScannedDocument> _documents = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDocuments());
  }

  Future<void> _loadDocuments() async {
    final List<ScannedDocument> docs =
        await AppScope.of(context).documentRepository.getDocuments();
    if (!mounted) return;
    setState(() {
      _documents = docs;
      _loading = false;
    });
  }

  Future<void> _addNewDocument() async {
    final ({String name, Uint8List? bytes})? draft =
        await showDialog<({String name, Uint8List? bytes})>(
      context: context,
      builder: (_) => _NewDocumentDialog(picker: _picker),
    );
    if (draft == null || !mounted) return;

    final List<DocumentPage> initialPages = draft.bytes == null
        ? []
        : [
            DocumentPage(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              imageBase64: base64Encode(draft.bytes!),
              addedAt: DateTime.now(),
            ),
          ];

    final ScannedDocument created =
        await AppScope.of(context).documentRepository.createDocument(
              name: draft.name,
              initialPages: initialPages,
            );
    if (!mounted) return;
    await _loadDocuments();
    if (!mounted) return;
    await Navigator.pushNamed(
      context,
      AppRoutes.documentDetail,
      arguments: created.id,
    );
    if (mounted) _loadDocuments();
  }

  Future<void> _openDocument(ScannedDocument doc) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.documentDetail,
      arguments: doc.id,
    );
    if (mounted) _loadDocuments();
  }

  String _formatDate(DateTime date) {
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

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final bool isDark = theme.brightness == Brightness.dark;
    final Color cardBg = isDark ? scheme.surfaceContainer : scheme.surface;
    final Color mutedColor = scheme.onSurfaceVariant;
    final int count = _documents.length;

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
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: PillBackButton(),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Document Manager',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$count ${count == 1 ? 'document' : 'documents'} saved',
                          style: TextStyle(
                            fontSize: 15,
                            color: mutedColor,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed: _addNewDocument,
                          icon: const Icon(Icons.add, color: AppColors.navy),
                          label: const Text(
                            'Add New Document',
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
                        const SizedBox(height: 16),
                        if (_documents.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 28,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: scheme.outlineVariant,
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  'No documents yet',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: navy,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Tap Add New Document to scan your first page.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: mutedColor,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ..._documents.map((doc) {
                            final int pages = doc.pages.length;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: navy, width: 1.5),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => _openDocument(doc),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 54,
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? scheme.surfaceContainerHighest
                                              : scheme.surfaceContainer,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: primary,
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.description_outlined,
                                          color: primary,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              doc.name,
                                              style: TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.w700,
                                                color: navy,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '$pages ${pages == 1 ? 'page' : 'pages'} · Added ${_formatDate(doc.createdAt)}',
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: mutedColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        'Open ›',
                                        style: TextStyle(
                                          color: primary,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
          ),
        ),
      ),
      bottomNavigationBar: const AppNavBar(),
    );
  }
}

class _NewDocumentDialog extends StatefulWidget {
  const _NewDocumentDialog({required this.picker});

  final ImagePicker picker;

  @override
  State<_NewDocumentDialog> createState() => _NewDocumentDialogState();
}

class _NewDocumentDialogState extends State<_NewDocumentDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtrl = TextEditingController();
  Uint8List? _pickedBytes;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add New Document'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Document name',
                hintText: 'e.g. Electricity Bill',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              validator: (v) => Validators.nonEmpty(v, 'document name'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final XFile? file = await widget.picker.pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1400,
                  imageQuality: 80,
                );
                if (file == null || !mounted) return;
                final Uint8List bytes = await file.readAsBytes();
                setState(() => _pickedBytes = bytes);
              },
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(
                _pickedBytes == null
                    ? 'Scan / Choose First Page (Optional)'
                    : 'Page attached (${(_pickedBytes!.length / 1024).round()} KB)',
              ),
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
              (name: _nameCtrl.text.trim(), bytes: _pickedBytes),
            );
          },
          style: ElevatedButton.styleFrom(minimumSize: const Size(88, 42)),
          child: const Text('Create'),
        ),
      ],
    );
  }
}
