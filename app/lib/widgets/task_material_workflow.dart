import 'dart:io';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import 'app_text_field.dart';
import 'materials/material_sheets.dart' show showRequestMaterialSheet;
import 'photo_upload_sheet.dart'
    show cloudinaryCloudName, cloudinaryUploadPreset;

/// Embedded materials section for [TaskDetailSheet] (never mounted inside list rows).
class TaskMaterialsSection extends StatefulWidget {
  final String taskId;
  final String taskTitle;
  final String projectId;
  final String? flatId;
  final String? areaName;
  final bool isAssigneeOrManager;

  const TaskMaterialsSection({
    super.key,
    required this.taskId,
    required this.taskTitle,
    required this.projectId,
    this.flatId,
    this.areaName,
    this.isAssigneeOrManager = true,
  });

  @override
  State<TaskMaterialsSection> createState() => _TaskMaterialsSectionState();
}

class _TaskMaterialsSectionState extends State<TaskMaterialsSection> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _materialRequests = [];

  @override
  void initState() {
    super.initState();
    _fetchMaterials();
  }

  Future<void> _fetchMaterials() async {
    try {
      final res = await apiClient.get(
        '/materials/requests?taskId=${widget.taskId}',
      );
      if (mounted) {
        final list = res.data is List ? res.data as List : const [];
        setState(() {
          _materialRequests = list
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching materials for task ${widget.taskId}: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openRequestSheet() {
    showRequestMaterialSheet(
      context: context,
      projectId: widget.projectId,
      taskId: widget.taskId,
      taskTitle: widget.taskTitle,
      flatId: widget.flatId,
      areaName: widget.areaName,
      onSaved: _fetchMaterials,
    );
  }

  void _openDeliverySheet(Map<String, dynamic> request) {
    AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 540,
      builder: (_) => TaskMaterialDeliverySheet(
        request: request,
        onDelivered: _fetchMaterials,
      ),
    );
  }

  void _viewReceipt(Map<String, dynamic> request) {
    showDialog<void>(
      context: context,
      builder: (_) => ReceiptPreviewDialog(request: request),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: AppTheme.cardDecoration(
        context,
        color: AppTheme.secondarySurfaceColor(context),
        radius: 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${l.materialsTitle} (${_materialRequests.length})',
                  style: AppTheme.tabular(
                    Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (widget.isAssigneeOrManager)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: _openRequestSheet,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l.requestMaterialBtn),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_materialRequests.isEmpty)
            Text(
              l.noOrdersYet,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            )
          else
            ..._materialRequests.map((req) => _buildMaterialItemTile(req)),
        ],
      ),
    );
  }

  Widget _buildMaterialItemTile(Map<String, dynamic> req) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final itemName = (req['item_name'] ?? l.materialsTitle).toString();
    final quantity = req['quantity']?.toString() ?? '1';
    final unit = (req['unit'] ?? '').toString();
    final status = (req['status'] ?? 'pending').toString().toLowerCase();
    final receiptUrl = (req['receipt_url'] ?? '').toString().trim();

    final (statusColor, statusLabel) = switch (status) {
      'delivered' => (AppTheme.statusSuccess(context), l.deliveredStatus),
      'ordered' => (cs.primary, l.orderedStatus),
      'approved' => (cs.primary, l.approvedStatus),
      'rejected' => (AppTheme.statusDanger(context), l.rejectedStatus),
      _ => (AppTheme.statusWarning(context), l.pendingStatus),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: AppTheme.cardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$itemName ($quantity $unit)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if ((req['notes'] ?? '').toString().trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              req['notes'].toString().trim(),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ],
          if (widget.isAssigneeOrManager &&
              (status == 'approved' || status == 'ordered')) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: () => _openDeliverySheet(req),
              icon: const Icon(Icons.local_shipping_outlined, size: 18),
              label: Text(l.receiveDeliveryBtn),
            ),
          ] else if (status == 'delivered' && receiptUrl.isNotEmpty) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => _viewReceipt(req),
              icon: const Icon(Icons.lock_outline_rounded, size: 17),
              label: Text(l.viewInvoiceBtn),
            ),
          ] else if (widget.isAssigneeOrManager &&
              status == 'delivered' &&
              receiptUrl.isEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: () => _openDeliverySheet(req),
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: Text(l.invoiceMissingLabel),
            ),
          ],
        ],
      ),
    );
  }
}

/// Records material delivery for an approved/ordered task material request.
class TaskMaterialDeliverySheet extends StatefulWidget {
  final Map<String, dynamic> request;
  final VoidCallback onDelivered;

  const TaskMaterialDeliverySheet({
    super.key,
    required this.request,
    required this.onDelivered,
  });

  @override
  State<TaskMaterialDeliverySheet> createState() =>
      _TaskMaterialDeliverySheetState();
}

class _TaskMaterialDeliverySheetState extends State<TaskMaterialDeliverySheet> {
  final _receiptNoteController = TextEditingController();
  File? _selectedReceiptFile;
  bool _isUploading = false;
  String? _errorText;

  bool get _supportsCamera => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void dispose() {
    _receiptNoteController.dispose();
    super.dispose();
  }

  Future<void> _pickReceipt(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() => _selectedReceiptFile = File(picked.path));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorText = AppLocalizations.of(context)!.couldNotOpenFile,
        );
      }
    }
  }

  Future<void> _submitDelivery() async {
    final l = AppLocalizations.of(context)!;
    final requestId = (widget.request['id'] ?? widget.request['_id'])
        .toString();
    setState(() {
      _isUploading = true;
      _errorText = null;
    });

    String? receiptUrl;
    if (_selectedReceiptFile != null) {
      try {
        final cloudinary = CloudinaryPublic(
          cloudinaryCloudName,
          cloudinaryUploadPreset,
          cache: false,
        );
        final response = await cloudinary.uploadFile(
          CloudinaryFile.fromFile(
            _selectedReceiptFile!.path,
            resourceType: CloudinaryResourceType.Image,
            folder: 'site_receipts',
          ),
        );
        receiptUrl = response.secureUrl;
      } catch (_) {}
    }

    try {
      final dynamic res;
      if (receiptUrl != null) {
        res = await apiClient.post(
          '/materials/requests/$requestId/deliver',
          data: {
            'receiptUrl': receiptUrl,
            'receiptNote': _receiptNoteController.text.trim(),
          },
        );
      } else if (_selectedReceiptFile != null) {
        final formData = FormData.fromMap({
          'receiptNote': _receiptNoteController.text.trim(),
          'file': await MultipartFile.fromFile(_selectedReceiptFile!.path),
        });
        res = await apiClient.post(
          '/materials/requests/$requestId/deliver',
          data: formData,
        );
      } else {
        res = await apiClient.post(
          '/materials/requests/$requestId/deliver',
          data: {'receiptNote': _receiptNoteController.text.trim()},
        );
      }

      final updatedOrder = res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : <String, dynamic>{
              ...widget.request,
              'status': 'delivered',
              'receipt_url': ?receiptUrl,
              if (_receiptNoteController.text.trim().isNotEmpty)
                'receipt_note': _receiptNoteController.text.trim(),
            };

      widget.onDelivered();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, updatedOrder);
      messenger.showSnackBar(
        SnackBar(
          content: Text(l.deliveryRecordedSuccess),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _errorText = extractErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final itemName = (widget.request['item_name'] ?? '').toString();
    final qty = widget.request['quantity']?.toString() ?? '1';
    final unit = (widget.request['unit'] ?? '').toString();

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.receiveDeliveryBtn,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '$itemName · $qty $unit',
                      style: AppTheme.tabular(
                        TextStyle(fontSize: 13, color: cs.primary),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.close_rounded),
                onPressed: _isUploading ? null : () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_errorText != null) ...[
            Text(_errorText!, style: TextStyle(color: cs.error)),
            const SizedBox(height: 8),
          ],
          Text(
            l.billPhotoLabel,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(
            l.uploadInvoiceToLockHint,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          if (_selectedReceiptFile != null) ...[
            Stack(
              alignment: Alignment.topRight,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    _selectedReceiptFile!,
                    height: 160,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _selectedReceiptFile = null),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              if (_supportsCamera) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: _isUploading
                        ? null
                        : () => _pickReceipt(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(l.takePhotoCamera),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: _isUploading
                      ? null
                      : () => _pickReceipt(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(l.chooseFromGallery),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l.notesLabel,
            hint: l.notesHint,
            controller: _receiptNoteController,
            maxLines: 2,
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _isUploading ? null : _submitDelivery,
            child: _isUploading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(l.confirmReceivedBtn),
          ),
        ],
      ),
    );
  }
}

/// Dialog showing a recorded delivery receipt photo and details.
class ReceiptPreviewDialog extends StatelessWidget {
  final Map<String, dynamic> request;

  const ReceiptPreviewDialog({super.key, required this.request});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final itemName = (request['item_name'] ?? '').toString();
    final qty = request['quantity']?.toString() ?? '1';
    final unit = (request['unit'] ?? '').toString();
    final receiptUrl = request['receipt_url']?.toString() ?? '';
    final receiptNote = request['receipt_note']?.toString().trim() ?? '';
    final deliveredBy =
        request['deliveredBy']?['name']?.toString() ?? l.unknownUser;
    final deliveredAt = DateTime.tryParse(
      (request['delivered_at'] ?? '').toString(),
    );

    return AlertDialog(
      title: Text(l.billPhotoLabel),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$itemName · $qty $unit',
                style: AppTheme.tabular(
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              if (deliveredAt != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${DateFormat('dd MMM yyyy · h:mm a').format(deliveredAt.toLocal())} · $deliveredBy',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
              if (receiptNote.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(receiptNote),
              ],
              if (receiptUrl.isNotEmpty && receiptUrl.startsWith('http')) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    receiptUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Text(l.couldNotOpenFile),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.closeBtn),
        ),
      ],
    );
  }
}
