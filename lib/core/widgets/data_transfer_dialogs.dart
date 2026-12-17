import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/error_state.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/data/services/data_export_service.dart';
import 'package:bookkeeping_app/domain/entities/data_transfer.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_opener.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';

String? _inferMimeTypeFromName(String? fileName) {
  final lower = fileName?.trim().toLowerCase();
  if (lower == null || lower.isEmpty) return null;
  if (lower.endsWith('.json')) return 'application/json';
  if (lower.endsWith('.md') || lower.endsWith('.markdown')) {
    return 'text/markdown';
  }
  if (lower.endsWith('.csv')) return 'text/csv';
  return null;
}

void showExportCompletionSnackBar(
  BuildContext context, {
  required String message,
  String? filePath,
  String? mimeType,
  int fileCount = 1,
  required ExportOpener opener,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final normalizedPath = filePath?.trim();
  final showLinks =
      normalizedPath != null && normalizedPath.isNotEmpty && opener.isSupported;
  final openLabel = fileCount > 1
      ? AppStrings.openFirstFileAction
      : AppStrings.openFileAction;

  Future<void> triggerOpenAction(Future<OpenResult> Function() action) async {
    final openResult = await action();
    if (!messenger.mounted || openResult.success) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(openResult.message)));
  }

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: showLinks
            ? const Duration(seconds: 7)
            : const Duration(seconds: 4),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            if (showLinks) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    key: const Key('export_notif_open_button'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      foregroundColor: Theme.of(context)
                          .colorScheme
                          .inversePrimary,
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    onPressed: () => triggerOpenAction(
                      () => opener.openDocument(
                        normalizedPath,
                        mimeType: mimeType,
                      ),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text(openLabel),
                  ),
                  TextButton.icon(
                    key: const Key('export_notif_show_folder_button'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      foregroundColor: Theme.of(context)
                          .colorScheme
                          .inversePrimary,
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    onPressed: () => triggerOpenAction(
                      () => opener.showInFolder(normalizedPath),
                    ),
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: const Text(AppStrings.showInFolderAction),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
}

String formatImportSummaryMessage(ImportSummary summary) {
  final friendWord = summary.friendsAdded == 1 ? 'friend' : 'friends';
  final mergedPart = summary.friendsMerged > 0
      ? ' (${summary.friendsMerged} merged)'
      : '';
  final txWord = summary.transactionsAdded == 1
      ? 'transaction'
      : 'transactions';
  final skippedPart = summary.transactionsSkipped > 0
      ? ' (${summary.transactionsSkipped} skipped)'
      : '';
  return 'Imported ${summary.friendsAdded} $friendWord$mergedPart and '
      '${summary.transactionsAdded} $txWord$skippedPart.';
}

Future<void> showExportPreviewDialog(
  BuildContext context, {
  required String title,
  String? subtitle,
  required String content,
  String? fileName,
  String saveButtonLabel = 'Save File',
  required Future<ExportResult> Function() onSaveFile,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => ExportPreviewDialog(
      title: title,
      subtitle: subtitle,
      content: content,
      fileName: fileName,
      saveButtonLabel: saveButtonLabel,
      onSaveFile: onSaveFile,
    ),
  );
}

Future<void> showFriendExportSheet(
  BuildContext context, {
  required Friend friend,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FriendExportSheet(friend: friend),
  );
}

Future<ImportSummary?> showImportDataDialog(
  BuildContext context, {
  Friend? targetFriend,
}) {
  return showDialog<ImportSummary>(
    context: context,
    builder: (_) => ImportDataDialog(targetFriend: targetFriend),
  );
}

class ExportPreviewDialog extends ConsumerStatefulWidget {
  final String title;
  final String? subtitle;
  final String content;
  final String? fileName;
  final String saveButtonLabel;
  final Future<ExportResult> Function() onSaveFile;

  const ExportPreviewDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.content,
    this.fileName,
    this.saveButtonLabel = 'Save File',
    required this.onSaveFile,
  });

  @override
  ConsumerState<ExportPreviewDialog> createState() =>
      _ExportPreviewDialogState();
}

class _ExportPreviewDialogState extends ConsumerState<ExportPreviewDialog> {
  bool _isSaving = false;
  String? _statusMessage;
  bool _isError = false;
  String? _savedFilePath;

  Future<void> _copyText() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.content));
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Copied to clipboard';
        _isError = false;
        _savedFilePath = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Failed to copy text: $e';
        _isError = true;
        _savedFilePath = null;
      });
    }
  }

  Future<void> _saveFile() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _statusMessage = null;
      _isError = false;
      _savedFilePath = null;
    });

    try {
      final result = await widget.onSaveFile();
      if (!mounted) return;
      setState(() {
        _isError = !result.success;
        _savedFilePath = result.success ? result.filePath : null;
        _statusMessage = result.message.trim().isNotEmpty
            ? result.message
            : (result.success
                  ? AppStrings.exportSuccess
                  : AppStrings.exportFailure);
      });
    } on Failure catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _savedFilePath = null;
        _statusMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _savedFilePath = null;
        _statusMessage = AppStrings.exportFailure;
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final opener = ref.watch(exportOpenerProvider);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.description_outlined,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary(context),
                            ),
                          ),
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle!,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary(context),
                              ),
                            ),
                          ],
                          if (widget.fileName != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              widget.fileName!,
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: 'monospace',
                                color: AppColors.textSecondary(context),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('export_preview_close_button'),
                      tooltip: 'Close',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _MonospacePreviewBox(
                  textKey: const Key('export_preview_text'),
                  content: widget.content,
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 12),
                  _StatusBanner(
                    bannerKey: const Key('export_preview_status_banner'),
                    message: _statusMessage!,
                    isError: _isError,
                    filePath: _isError ? null : _savedFilePath,
                    mimeType:
                        _inferMimeTypeFromName(widget.fileName) ??
                        _inferMimeTypeFromName(_savedFilePath),
                    opener: opener,
                  ),
                ],
                const SizedBox(height: 16),
                _ResponsiveActionPair(
                  first: AppButton(
                    key: const Key('export_preview_copy_button'),
                    label: 'Copy Text',
                    icon: Icons.copy_rounded,
                    variant: AppButtonVariant.outline,
                    onPressed: _isSaving ? null : _copyText,
                  ),
                  second: AppButton(
                    key: const Key('export_preview_save_button'),
                    label: widget.saveButtonLabel,
                    icon: Icons.save_alt_rounded,
                    isLoading: _isSaving,
                    onPressed: _saveFile,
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

class FriendExportSheet extends ConsumerStatefulWidget {
  final Friend friend;

  const FriendExportSheet({super.key, required this.friend});

  @override
  ConsumerState<FriendExportSheet> createState() => _FriendExportSheetState();
}

class _FriendExportSheetState extends ConsumerState<FriendExportSheet> {
  DataTransferFormat _selectedFormat = DataTransferFormat.json;
  bool _isSaving = false;
  String? _statusMessage;
  bool _isError = false;
  String? _savedFilePath;
  String? _savedMimeType;

  String _generatePreview(
    DataExportService exportService,
    List<Transaction> allTxs,
    UserPreferences prefs,
  ) {
    switch (_selectedFormat) {
      case DataTransferFormat.json:
        return exportService.generateFriendBackupJson(
          friend: widget.friend,
          transactions: allTxs,
        );
      case DataTransferFormat.markdown:
        return exportService.generateTabulatedMarkdown(
          friends: [widget.friend],
          transactions: allTxs,
          scopeFriend: widget.friend,
          currencyCode: prefs.currencyCode,
          currencySymbol: prefs.currencySymbol,
        );
      case DataTransferFormat.csv:
        final files = exportService.generatePerIndividualCsvs(
          friends: [widget.friend],
          transactions: allTxs,
          scopeFriend: widget.friend,
          currencyCode: prefs.currencyCode,
          currencySymbol: prefs.currencySymbol,
        );
        return files.isEmpty ? '' : files.first.content;
      case DataTransferFormat.auto:
        return '';
    }
  }

  String _suggestedFileLabel() {
    switch (_selectedFormat) {
      case DataTransferFormat.json:
        return 'Friend backup (.json)';
      case DataTransferFormat.markdown:
        return 'Tabulated Markdown (.md)';
      case DataTransferFormat.csv:
        return DataExportService.buildIndividualCsvFileName(widget.friend);
      case DataTransferFormat.auto:
        return '';
    }
  }

  Future<void> _copyPreview(String preview) async {
    try {
      await Clipboard.setData(ClipboardData(text: preview));
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Copied to clipboard';
        _isError = false;
        _savedFilePath = null;
        _savedMimeType = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Failed to copy text: $e';
        _isError = true;
        _savedFilePath = null;
        _savedMimeType = null;
      });
    }
  }

  Future<void> _saveExport(
    DataExportService exportService,
    List<Transaction> allTxs,
    UserPreferences prefs,
  ) async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _statusMessage = null;
      _isError = false;
      _savedFilePath = null;
      _savedMimeType = null;
    });

    try {
      switch (_selectedFormat) {
        case DataTransferFormat.json:
          final result = await exportService.exportFriendBackupJson(
            friend: widget.friend,
            transactions: allTxs,
          );
          if (!mounted) return;
          setState(() {
            _isError = !result.success;
            _savedFilePath = result.success ? result.filePath : null;
            _savedMimeType = result.success ? 'application/json' : null;
            _statusMessage = result.message.trim().isNotEmpty
                ? result.message
                : (result.success
                      ? AppStrings.exportSuccess
                      : AppStrings.exportFailure);
          });
          break;
        case DataTransferFormat.markdown:
          final result = await exportService.exportTabulatedMarkdown(
            friends: [widget.friend],
            transactions: allTxs,
            scopeFriend: widget.friend,
            currencyCode: prefs.currencyCode,
            currencySymbol: prefs.currencySymbol,
          );
          if (!mounted) return;
          setState(() {
            _isError = !result.success;
            _savedFilePath = result.success ? result.filePath : null;
            _savedMimeType = result.success ? 'text/markdown' : null;
            _statusMessage = result.message.trim().isNotEmpty
                ? result.message
                : (result.success
                      ? AppStrings.exportSuccess
                      : AppStrings.exportFailure);
          });
          break;
        case DataTransferFormat.csv:
          final batch = await exportService.exportPerIndividualCsvs(
            friends: [widget.friend],
            transactions: allTxs,
            scopeFriend: widget.friend,
            currencyCode: prefs.currencyCode,
            currencySymbol: prefs.currencySymbol,
          );
          if (!mounted) return;
          setState(() {
            _isError = !batch.success;
            _savedFilePath = batch.success && batch.files.isNotEmpty
                ? batch.files.first.filePath
                : null;
            _savedMimeType = batch.success && batch.files.isNotEmpty
                ? 'text/csv'
                : null;
            _statusMessage = batch.message.trim().isNotEmpty
                ? batch.message
                : (batch.success
                      ? AppStrings.exportSuccess
                      : AppStrings.exportFailure);
          });
          break;
        case DataTransferFormat.auto:
          break;
      }
    } on Failure catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _savedFilePath = null;
        _savedMimeType = null;
        _statusMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _savedFilePath = null;
        _savedMimeType = null;
        _statusMessage = AppStrings.exportFailure;
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(allTransactionsProvider);
    final prefs = ref.watch(preferencesStateProvider);
    final exportService = ref.watch(dataExportServiceProvider);
    final opener = ref.watch(exportOpenerProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.file_upload_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.exportFriendData,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        Text(
                          widget.friend.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('friend_export_close_button'),
                    tooltip: 'Close',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Export Format',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary(context),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FormatChoiceChip(
                    chipKey: const Key('friend_export_format_json'),
                    label: 'JSON',
                    selected: _selectedFormat == DataTransferFormat.json,
                    onSelected: () => setState(() {
                      _selectedFormat = DataTransferFormat.json;
                      _statusMessage = null;
                      _savedFilePath = null;
                      _savedMimeType = null;
                    }),
                  ),
                  _FormatChoiceChip(
                    chipKey: const Key('friend_export_format_markdown'),
                    label: 'Tabulated Markdown',
                    selected: _selectedFormat == DataTransferFormat.markdown,
                    onSelected: () => setState(() {
                      _selectedFormat = DataTransferFormat.markdown;
                      _statusMessage = null;
                      _savedFilePath = null;
                      _savedMimeType = null;
                    }),
                  ),
                  _FormatChoiceChip(
                    chipKey: const Key('friend_export_format_csv'),
                    label: 'CSV (Individual)',
                    selected: _selectedFormat == DataTransferFormat.csv,
                    onSelected: () => setState(() {
                      _selectedFormat = DataTransferFormat.csv;
                      _statusMessage = null;
                      _savedFilePath = null;
                      _savedMimeType = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _suggestedFileLabel(),
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: _selectedFormat == DataTransferFormat.csv
                      ? 'monospace'
                      : null,
                  color: AppColors.textSecondary(context),
                ),
              ),
              const SizedBox(height: 8),
              transactionsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: LoadingState(message: 'Preparing export preview...'),
                ),
                error: (err, _) => ErrorState(
                  message: 'Could not load transactions: $err',
                  onRetry: () => ref.invalidate(allTransactionsProvider),
                ),
                data: (allTxs) {
                  final preview = _generatePreview(
                    exportService,
                    allTxs,
                    prefs,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _MonospacePreviewBox(
                        textKey: const Key('friend_export_preview_text'),
                        content: preview,
                        maxHeight: 220,
                      ),
                      if (_statusMessage != null) ...[
                        const SizedBox(height: 12),
                        _StatusBanner(
                          bannerKey: const Key('friend_export_status_banner'),
                          message: _statusMessage!,
                          isError: _isError,
                          filePath: _isError ? null : _savedFilePath,
                          mimeType: _savedMimeType,
                          opener: opener,
                        ),
                      ],
                      const SizedBox(height: 16),
                      _ResponsiveActionPair(
                        first: AppButton(
                          key: const Key('friend_export_copy_button'),
                          label: 'Copy Text',
                          icon: Icons.copy_rounded,
                          variant: AppButtonVariant.outline,
                          onPressed: _isSaving
                              ? null
                              : () => _copyPreview(preview),
                        ),
                        second: AppButton(
                          key: const Key('friend_export_save_button'),
                          label: 'Save File',
                          icon: Icons.save_alt_rounded,
                          isLoading: _isSaving,
                          onPressed: () =>
                              _saveExport(exportService, allTxs, prefs),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _ImportInputMode { pasteText, loadFiles }

class ImportDataDialog extends ConsumerStatefulWidget {
  final Friend? targetFriend;

  const ImportDataDialog({super.key, this.targetFriend});

  @override
  ConsumerState<ImportDataDialog> createState() => _ImportDataDialogState();
}

class _ImportDataDialogState extends ConsumerState<ImportDataDialog> {
  DataTransferFormat _selectedFormat = DataTransferFormat.auto;
  _ImportInputMode _inputMode = _ImportInputMode.pasteText;

  final TextEditingController _contentController = TextEditingController();
  final TextEditingController _pathController = TextEditingController();

  final List<ImportedFilePayload> _stagedCsvParts = [];
  List<ImportedFilePayload> _savedExports = [];
  final Set<int> _selectedSavedIndices = {};
  final List<ImportedFilePayload> _loadedFiles = [];

  bool _isLoadingSaved = false;
  bool _isLoadingPath = false;
  bool _isPickingFiles = false;
  bool _isImporting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _contentController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  bool get _supportsMultiCsvParts =>
      _selectedFormat == DataTransferFormat.csv ||
      _selectedFormat == DataTransferFormat.auto;

  List<String> _allowedExtensionsFor(DataTransferFormat format) {
    switch (format) {
      case DataTransferFormat.auto:
        return const ['json', 'md', 'markdown', 'csv'];
      case DataTransferFormat.json:
        return const ['json'];
      case DataTransferFormat.markdown:
        return const ['md', 'markdown'];
      case DataTransferFormat.csv:
        return const ['csv'];
    }
  }

  String _defaultPastedFileName() {
    switch (_selectedFormat) {
      case DataTransferFormat.auto:
        return 'pasted.txt';
      case DataTransferFormat.json:
        return 'pasted.json';
      case DataTransferFormat.markdown:
        return 'pasted.md';
      case DataTransferFormat.csv:
        return 'pasted.csv';
    }
  }

  bool get _hasSubmittableInput {
    if (_inputMode == _ImportInputMode.pasteText) {
      final hasText = _contentController.text.trim().isNotEmpty;
      final hasStaged = _supportsMultiCsvParts && _stagedCsvParts.isNotEmpty;
      return hasText || hasStaged;
    }
    return _selectedSavedIndices.isNotEmpty || _loadedFiles.isNotEmpty;
  }

  Future<void> _loadSavedExports() async {
    if (kIsWeb || _isLoadingSaved) return;
    setState(() {
      _isLoadingSaved = true;
      _errorMessage = null;
    });

    try {
      final reader = ref.read(importReaderProvider);
      final files = await reader.listSavedExportFiles(
        allowedExtensions: _allowedExtensionsFor(_selectedFormat),
      );
      if (!mounted) return;
      setState(() {
        _savedExports = files;
        _selectedSavedIndices.clear();
      });
    } on Failure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Failed to list saved export files: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingSaved = false);
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text;
      if (text == null || text.trim().isEmpty) {
        setState(() => _errorMessage = 'Clipboard is empty');
        return;
      }
      setState(() {
        _contentController.text = text;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Failed to read clipboard: $e');
    }
  }

  void _stageCurrentCsvPart() {
    final trimmed = _contentController.text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _errorMessage = 'Enter or paste CSV content before adding another file';
      });
      return;
    }
    final nextIndex = _stagedCsvParts.length + 1;
    setState(() {
      _stagedCsvParts.add(
        ImportedFilePayload(
          fileName: 'pasted_part_$nextIndex.csv',
          content: trimmed,
        ),
      );
      _contentController.clear();
      _errorMessage = null;
    });
  }

  Future<void> _pickFilesWeb() async {
    if (_isPickingFiles) return;
    setState(() {
      _isPickingFiles = true;
      _errorMessage = null;
    });

    try {
      final reader = ref.read(importReaderProvider);
      final picked = await reader.pickImportFiles(
        allowedExtensions: _allowedExtensionsFor(_selectedFormat),
        allowMultiple: true,
      );
      if (!mounted) return;
      if (picked != null && picked.isNotEmpty) {
        setState(() {
          for (final file in picked) {
            if (!_loadedFiles.contains(file)) {
              _loadedFiles.add(file);
            }
          }
        });
      }
    } on Failure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Failed to pick files: $e');
    } finally {
      if (mounted) {
        setState(() => _isPickingFiles = false);
      }
    }
  }

  Future<void> _loadFilesFromPath() async {
    if (_isLoadingPath) return;
    final raw = _pathController.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorMessage = 'Enter one or more file paths to load');
      return;
    }

    final paths = raw
        .split(RegExp(r'[\r\n,]+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (paths.isEmpty) {
      setState(() => _errorMessage = 'Enter one or more valid file paths');
      return;
    }

    setState(() {
      _isLoadingPath = true;
      _errorMessage = null;
    });

    try {
      final reader = ref.read(importReaderProvider);
      final loaded = await reader.readFilesFromPaths(paths);
      if (!mounted) return;
      setState(() {
        for (final file in loaded) {
          if (!_loadedFiles.contains(file)) {
            _loadedFiles.add(file);
          }
        }
        _pathController.clear();
      });
    } on Failure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Failed to load file path(s): $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingPath = false);
      }
    }
  }

  List<ImportedFilePayload> _collectPayloadsForSubmit() {
    if (_inputMode == _ImportInputMode.pasteText) {
      final payloads = <ImportedFilePayload>[];
      if (_supportsMultiCsvParts && _stagedCsvParts.isNotEmpty) {
        payloads.addAll(_stagedCsvParts);
      }
      final activeText = _contentController.text.trim();
      if (activeText.isNotEmpty) {
        if (payloads.isNotEmpty) {
          payloads.add(
            ImportedFilePayload(
              fileName: 'pasted_part_${payloads.length + 1}.csv',
              content: activeText,
            ),
          );
        } else {
          payloads.add(
            ImportedFilePayload(
              fileName: _defaultPastedFileName(),
              content: activeText,
            ),
          );
        }
      }
      return payloads;
    }

    final payloads = <ImportedFilePayload>[];
    final sortedIndices = _selectedSavedIndices.toList()..sort();
    for (final idx in sortedIndices) {
      if (idx >= 0 && idx < _savedExports.length) {
        payloads.add(_savedExports[idx]);
      }
    }
    payloads.addAll(_loadedFiles);
    return payloads;
  }

  Future<void> _submitImport() async {
    if (_isImporting || !_hasSubmittableInput) return;

    final payloads = _collectPayloadsForSubmit();
    if (payloads.isEmpty) {
      setState(() => _errorMessage = 'No import data provided');
      return;
    }

    setState(() {
      _isImporting = true;
      _errorMessage = null;
    });

    try {
      final importService = ref.read(dataImportServiceProvider);
      final friendsRepo = ref.read(friendsRepositoryProvider);
      final transactionsRepo = ref.read(transactionsRepositoryProvider);

      final summary = await importService.importPayloads(
        files: payloads,
        format: _selectedFormat,
        friendsRepo: friendsRepo,
        transactionsRepo: transactionsRepo,
        targetFriendId: widget.targetFriend?.id,
      );

      ref.invalidate(friendsListProvider);
      ref.invalidate(allTransactionsProvider);

      if (mounted) {
        Navigator.of(context).pop(summary);
      }
    } on ValidationFailure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } on StorageFailure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } on NotFoundFailure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } on DuplicateFailure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } on Failure catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = '${AppStrings.importFailure} ($e)');
    } finally {
      if (mounted) {
        setState(() => _isImporting = false);
      }
    }
  }

  void _selectFormat(DataTransferFormat format) {
    if (_selectedFormat == format) return;
    setState(() {
      _selectedFormat = format;
      _errorMessage = null;
    });
    if (_inputMode == _ImportInputMode.loadFiles && !kIsWeb) {
      _loadSavedExports();
    }
  }

  void _switchInputMode(_ImportInputMode mode) {
    if (_inputMode == mode) return;
    setState(() {
      _inputMode = mode;
      _errorMessage = null;
    });
    if (mode == _ImportInputMode.loadFiles && !kIsWeb) {
      _loadSavedExports();
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetFriend = widget.targetFriend;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.file_download_outlined,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            targetFriend != null
                                ? AppStrings.importFriendData
                                : AppStrings.importDataTitle,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            targetFriend != null
                                ? 'Merge records for ${targetFriend.name} without overwriting existing data.'
                                : AppStrings.importDataSubtitle,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('import_close_button'),
                      tooltip: 'Close',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: _isImporting
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Format',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FormatChoiceChip(
                      chipKey: const Key('import_format_auto'),
                      label: 'Auto',
                      selected: _selectedFormat == DataTransferFormat.auto,
                      onSelected: () => _selectFormat(DataTransferFormat.auto),
                    ),
                    _FormatChoiceChip(
                      chipKey: const Key('import_format_json'),
                      label: 'JSON',
                      selected: _selectedFormat == DataTransferFormat.json,
                      onSelected: () => _selectFormat(DataTransferFormat.json),
                    ),
                    _FormatChoiceChip(
                      chipKey: const Key('import_format_markdown'),
                      label: 'Markdown',
                      selected: _selectedFormat == DataTransferFormat.markdown,
                      onSelected: () =>
                          _selectFormat(DataTransferFormat.markdown),
                    ),
                    _FormatChoiceChip(
                      chipKey: const Key('import_format_csv'),
                      label: 'CSV',
                      selected: _selectedFormat == DataTransferFormat.csv,
                      onSelected: () => _selectFormat(DataTransferFormat.csv),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _ResponsiveActionPair(
                  first: _ModeToggleButton(
                    buttonKey: const Key('import_mode_paste_button'),
                    label: 'Paste Text',
                    icon: Icons.content_paste_rounded,
                    selected: _inputMode == _ImportInputMode.pasteText,
                    onPressed: () =>
                        _switchInputMode(_ImportInputMode.pasteText),
                  ),
                  second: _ModeToggleButton(
                    buttonKey: const Key('import_mode_files_button'),
                    label: 'Load Files',
                    icon: Icons.folder_open_rounded,
                    selected: _inputMode == _ImportInputMode.loadFiles,
                    onPressed: () =>
                        _switchInputMode(_ImportInputMode.loadFiles),
                  ),
                ),
                const SizedBox(height: 14),
                if (_inputMode == _ImportInputMode.pasteText)
                  _buildPasteSection(context)
                else
                  _buildFilesSection(context),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  _StatusBanner(
                    bannerKey: const Key('import_error_banner'),
                    message: _errorMessage!,
                    isError: true,
                  ),
                ],
                const SizedBox(height: 16),
                _ResponsiveActionPair(
                  first: AppButton(
                    key: const Key('import_cancel_button'),
                    label: AppStrings.cancel,
                    variant: AppButtonVariant.secondary,
                    onPressed: _isImporting
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                  second: AppButton(
                    key: const Key('import_submit_button'),
                    label: 'Import & Merge',
                    icon: Icons.merge_type_rounded,
                    isLoading: _isImporting,
                    onPressed: _hasSubmittableInput ? _submitImport : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPasteSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              _supportsMultiCsvParts
                  ? 'Paste JSON, Markdown, or CSV'
                  : 'Paste ${_selectedFormat.name.toUpperCase()} content',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary(context),
              ),
            ),
            TextButton.icon(
              key: const Key('import_paste_clipboard_button'),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: _isImporting ? null : _pasteFromClipboard,
              icon: const Icon(Icons.paste_rounded, size: 18),
              label: const Text('Paste'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextFormField(
          key: const Key('import_content_field'),
          controller: _contentController,
          minLines: 4,
          maxLines: 7,
          enabled: !_isImporting,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
          decoration: InputDecoration(
            hintText: _supportsMultiCsvParts
                ? 'Paste exported JSON, tabulated Markdown, or CSV here...'
                : 'Paste exported content here...',
            alignLabelWithHint: true,
          ),
          onChanged: (_) {
            if (_errorMessage != null) {
              setState(() => _errorMessage = null);
            } else {
              setState(() {});
            }
          },
        ),
        if (_supportsMultiCsvParts) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('import_add_csv_part_button'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            onPressed: _isImporting ? null : _stageCurrentCsvPart,
            icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
            label: const Text('Add Another CSV File'),
          ),
          if (_stagedCsvParts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Staged CSV Parts (${_stagedCsvParts.length})',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary(context),
              ),
            ),
            const SizedBox(height: 6),
            ...List.generate(_stagedCsvParts.length, (index) {
              final part = _stagedCsvParts[index];
              final lineCount = part.content
                  .trim()
                  .split(RegExp(r'\r\n|\n|\r'))
                  .length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _FileBadgeRow(
                  removeButtonKey: Key('import_remove_csv_part_$index'),
                  title: part.fileName,
                  subtitle: '$lineCount line${lineCount == 1 ? '' : 's'}',
                  onRemove: _isImporting
                      ? null
                      : () => setState(() => _stagedCsvParts.removeAt(index)),
                ),
              );
            }),
          ],
        ],
      ],
    );
  }

  Widget _buildFilesSection(BuildContext context) {
    if (kIsWeb) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            key: const Key('import_pick_files_button'),
            label: 'Choose File(s)',
            icon: Icons.upload_file_rounded,
            variant: AppButtonVariant.outline,
            isLoading: _isPickingFiles,
            onPressed: _isImporting ? null : _pickFilesWeb,
          ),
          if (_loadedFiles.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...List.generate(_loadedFiles.length, (index) {
              final file = _loadedFiles[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _FileBadgeRow(
                  removeButtonKey: Key('import_remove_loaded_file_$index'),
                  title: file.fileName,
                  subtitle: '${file.content.length} chars',
                  onRemove: _isImporting
                      ? null
                      : () => setState(() => _loadedFiles.removeAt(index)),
                ),
              );
            }),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Saved Exports',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary(context),
                ),
              ),
            ),
            IconButton(
              key: const Key('import_refresh_saved_button'),
              tooltip: 'Refresh saved exports',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: (_isLoadingSaved || _isImporting)
                  ? null
                  : _loadSavedExports,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        ),
        if (_isLoadingSaved)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: LoadingState(message: 'Scanning saved exports...'),
          )
        else if (_savedExports.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.neutralSurface(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.cardBorder(context)),
            ),
            child: Text(
              'No saved export files found for this format.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary(context),
              ),
            ),
          )
        else
          Material(
            color: AppColors.neutralSurface(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: AppColors.cardBorder(context)),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 190),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _savedExports.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: AppColors.cardBorder(context)),
                itemBuilder: (context, index) {
                  final file = _savedExports[index];
                  final isSelected = _selectedSavedIndices.contains(index);
                  return CheckboxListTile(
                    key: Key('import_saved_file_$index'),
                    value: isSelected,
                    enabled: !_isImporting,
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    title: Text(
                      file.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${file.content.length} chars',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                    onChanged: (checked) {
                      setState(() {
                        if (checked ?? false) {
                          _selectedSavedIndices.add(index);
                        } else {
                          _selectedSavedIndices.remove(index);
                        }
                        _errorMessage = null;
                      });
                    },
                  );
                },
              ),
            ),
          ),
        const SizedBox(height: 14),
        Text(
          'Or Load File Path(s)',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary(context),
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          key: const Key('import_file_path_field'),
          controller: _pathController,
          enabled: !_isImporting && !_isLoadingPath,
          minLines: 1,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: '/path/to/export.csv (comma or newline separated)',
            prefixIcon: Icon(Icons.insert_drive_file_outlined),
          ),
        ),
        const SizedBox(height: 8),
        AppButton(
          key: const Key('import_load_path_button'),
          label: 'Load Path',
          icon: Icons.file_open_outlined,
          variant: AppButtonVariant.outline,
          isLoading: _isLoadingPath,
          onPressed: _isImporting ? null : _loadFilesFromPath,
        ),
        if (_loadedFiles.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Loaded Files (${_loadedFiles.length})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary(context),
            ),
          ),
          const SizedBox(height: 6),
          ...List.generate(_loadedFiles.length, (index) {
            final file = _loadedFiles[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _FileBadgeRow(
                removeButtonKey: Key('import_remove_loaded_file_$index'),
                title: file.fileName,
                subtitle: '${file.content.length} chars',
                onRemove: _isImporting
                    ? null
                    : () => setState(() => _loadedFiles.removeAt(index)),
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _MonospacePreviewBox extends StatelessWidget {
  final Key textKey;
  final String content;
  final double maxHeight;

  const _MonospacePreviewBox({
    required this.textKey,
    required this.content,
    this.maxHeight = 260,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.neutralSurface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder(context)),
      ),
      padding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 100, maxHeight: maxHeight),
        child: Scrollbar(
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(
                content,
                key: textKey,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.45,
                  color: AppColors.textPrimary(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatefulWidget {
  final Key bannerKey;
  final String message;
  final bool isError;
  final String? filePath;
  final String? mimeType;
  final ExportOpener? opener;

  const _StatusBanner({
    required this.bannerKey,
    required this.message,
    required this.isError,
    this.filePath,
    this.mimeType,
    this.opener,
  });

  @override
  State<_StatusBanner> createState() => _StatusBannerState();
}

class _StatusBannerState extends State<_StatusBanner> {
  String? _openError;

  @override
  void didUpdateWidget(covariant _StatusBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message ||
        oldWidget.filePath != widget.filePath ||
        oldWidget.isError != widget.isError) {
      _openError = null;
    }
  }

  Future<void> _runOpenerAction(Future<OpenResult> Function() action) async {
    final result = await action();
    if (!mounted) return;
    setState(() {
      _openError = result.success ? null : result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.isError
        ? AppColors.debtSurface(context)
        : AppColors.creditSurface(context);
    final fg = widget.isError
        ? AppColors.debtForeground(context)
        : AppColors.creditForeground(context);
    final path = widget.filePath?.trim();
    final opener = widget.opener;
    final showActions =
        !widget.isError &&
        path != null &&
        path.isNotEmpty &&
        opener != null &&
        opener.isSupported;

    return Container(
      key: widget.bannerKey,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                widget.isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline,
                size: 18,
                color: fg,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.message,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
          if (showActions) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  key: const Key('export_banner_open_button'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    foregroundColor: fg,
                    side: BorderSide(color: fg.withValues(alpha: 0.45)),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  onPressed: () => _runOpenerAction(
                    () => opener.openDocument(path, mimeType: widget.mimeType),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text(AppStrings.openFileAction),
                ),
                OutlinedButton.icon(
                  key: const Key('export_banner_show_folder_button'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    foregroundColor: fg,
                    side: BorderSide(color: fg.withValues(alpha: 0.45)),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  onPressed: () =>
                      _runOpenerAction(() => opener.showInFolder(path)),
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: const Text(AppStrings.showInFolderAction),
                ),
              ],
            ),
          ],
          if (_openError != null) ...[
            const SizedBox(height: 6),
            Text(
              _openError!,
              key: const Key('export_banner_open_error_text'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.debtForeground(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FormatChoiceChip extends StatelessWidget {
  final Key chipKey;
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  const _FormatChoiceChip({
    required this.chipKey,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: ChoiceChip(
        key: chipKey,
        label: Text(label),
        selected: selected,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        onSelected: (_) => onSelected(),
      ),
    );
  }
}

class _ModeToggleButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  const _ModeToggleButton({
    required this.buttonKey,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return AppButton(
      key: buttonKey,
      label: label,
      icon: icon,
      variant: selected ? AppButtonVariant.primary : AppButtonVariant.secondary,
      onPressed: onPressed,
    );
  }
}

class _FileBadgeRow extends StatelessWidget {
  final Key removeButtonKey;
  final String title;
  final String subtitle;
  final VoidCallback? onRemove;

  const _FileBadgeRow({
    required this.removeButtonKey,
    required this.title,
    required this.subtitle,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 4, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: AppColors.neutralSurface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder(context)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.description_outlined,
            size: 18,
            color: AppColors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: removeButtonKey,
            tooltip: 'Remove $title',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: onRemove,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: AppColors.textSecondary(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResponsiveActionPair extends StatelessWidget {
  final Widget first;
  final Widget second;

  const _ResponsiveActionPair({required this.first, required this.second});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 300) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 10), second],
          );
        }
        return Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}
