import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:dio/dio.dart';

import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import '../screens/gallery_tab.dart' show cloudinaryCloudName, cloudinaryUploadPreset;

/// Embedded materials section for a task. Shows existing material requests,
/// allows requesting new materials, and lets assignees mark as delivered with receipt.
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
      final res = await apiClient.get('/materials/requests?taskId=${widget.taskId}');
      if (mounted) {
        final list = res.data is List ? res.data as List : [];
        setState(() {
          _materialRequests = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching materials for task ${widget.taskId}: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openRequestSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : null,
      builder: (_) => TaskMaterialRequestSheet(
        taskId: widget.taskId,
        taskTitle: widget.taskTitle,
        projectId: widget.projectId,
        flatId: widget.flatId,
        areaName: widget.areaName,
        onSubmitted: _fetchMaterials,
      ),
    );
  }

  void _openDeliverySheet(Map<String, dynamic> request) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : null,
      builder: (_) => TaskMaterialDeliverySheet(
        request: request,
        onDelivered: _fetchMaterials,
      ),
    );
  }

  void _viewReceipt(Map<String, dynamic> request) {
    showDialog(
      context: context,
      builder: (_) => ReceiptPreviewDialog(request: request),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.8) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.inventory_2_rounded, size: 16, color: AppTheme.accent),
                  const SizedBox(width: 6),
                  Text(
                    'Materials for Task (${_materialRequests.length})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              if (widget.isAssigneeOrManager)
                InkWell(
                  onTap: _openRequestSheet,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 14, color: AppTheme.primary),
                        const SizedBox(width: 2),
                        Text(
                          'Request Material',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),

          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else if (_materialRequests.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No materials requested yet for this task.',
                style: TextStyle(fontSize: 11, color: isDark ? Colors.white38 : Colors.black45),
              ),
            )
          else ...[
            const SizedBox(height: 8),
            ..._materialRequests.map((req) {
              return _buildMaterialItemTile(req, isDark);
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildMaterialItemTile(Map<String, dynamic> req, bool isDark) {
    final itemName = (req['item_name'] ?? 'Material').toString();
    final quantity = req['quantity']?.toString() ?? '1';
    final unit = (req['unit'] ?? 'units').toString();
    final status = (req['status'] ?? 'pending').toString().toLowerCase();
    final isDelivered = status == 'delivered';
    final isOrdered = status == 'ordered';
    final isApproved = status == 'approved';
    final receiptUrl = req['receipt_url']?.toString();
    final hasReceipt = receiptUrl != null && receiptUrl.isNotEmpty;

    Color statusColor;
    String statusLabel;
    IconData statusIcon;

    switch (status) {
      case 'delivered':
        statusColor = AppTheme.success;
        statusLabel = 'Delivered';
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'ordered':
        statusColor = Colors.purple;
        statusLabel = 'Order Placed';
        statusIcon = Icons.local_shipping_rounded;
        break;
      case 'approved':
        statusColor = Colors.blue;
        statusLabel = 'Approved';
        statusIcon = Icons.thumb_up_rounded;
        break;
      case 'rejected':
        statusColor = Colors.redAccent;
        statusLabel = 'Rejected';
        statusIcon = Icons.cancel_rounded;
        break;
      default:
        statusColor = Colors.amber.shade800;
        statusLabel = 'Pending Order';
        statusIcon = Icons.schedule_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDelivered ? AppTheme.success.withValues(alpha: 0.3) : (isDark ? Colors.white12 : Colors.black12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$itemName ($quantity $unit)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 11, color: statusColor),
                    const SizedBox(width: 3),
                    Text(
                      statusLabel,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (isDelivered) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.inventory_2_outlined, size: 10, color: AppTheme.success),
                  const SizedBox(width: 4),
                  Text(
                    'Stock page auto-updated (+$quantity $unit)',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppTheme.success),
                  ),
                ],
              ),
            ),
          ],

          if (req['notes'] != null && (req['notes'] as String).trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              'Note: ${req['notes']}',
              style: TextStyle(fontSize: 10, color: isDark ? Colors.white60 : Colors.black54),
            ),
          ],

          const SizedBox(height: 6),

          // Action Row: Mark as Delivered button or View Receipt
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if ((isOrdered || isApproved) && widget.isAssigneeOrManager) ...[
                OutlinedButton.icon(
                  onPressed: () => _openDeliverySheet(req),
                  icon: const Icon(Icons.mark_email_read_rounded, size: 13),
                  label: const Text('Mark Delivered & Upload Receipt', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: const Size(0, 28),
                    foregroundColor: AppTheme.success,
                    side: BorderSide(color: AppTheme.success.withValues(alpha: 0.5)),
                  ),
                ),
              ] else if (isDelivered) ...[
                if (hasReceipt)
                  TextButton.icon(
                    onPressed: () => _viewReceipt(req),
                    icon: const Icon(Icons.receipt_long_rounded, size: 13, color: Colors.blueAccent),
                    label: const Text('View Delivery Receipt', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      minimumSize: const Size(0, 24),
                    ),
                  )
                else
                  Text(
                    'Delivered on site',
                    style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : Colors.black54),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet to request materials for a task.
class TaskMaterialRequestSheet extends StatefulWidget {
  final String taskId;
  final String taskTitle;
  final String projectId;
  final String? flatId;
  final String? areaName;
  final VoidCallback onSubmitted;

  const TaskMaterialRequestSheet({
    super.key,
    required this.taskId,
    required this.taskTitle,
    required this.projectId,
    this.flatId,
    this.areaName,
    required this.onSubmitted,
  });

  @override
  State<TaskMaterialRequestSheet> createState() => _TaskMaterialRequestSheetState();
}

class _TaskMaterialRequestSheetState extends State<TaskMaterialRequestSheet> {
  final _itemNameController = TextEditingController();
  final _quantityController = TextEditingController(text: '10');
  final _notesController = TextEditingController();

  String _selectedCategory = 'Cement & Aggregates';
  String _selectedUnit = 'Bags';
  String _selectedUrgency = 'medium';
  DateTime? _requiredBy = DateTime.now().add(const Duration(days: 2));
  bool _isSubmitting = false;

  Timer? _debounceTimer;
  bool _isAiMatching = false;
  Map<String, dynamic>? _aiMatchResult;
  String? _resolvedSkuId;

  final List<String> _categories = [
    'Cement & Aggregates',
    'Steel & Rebar',
    'Bricks & Blocks',
    'Plumbing & Pipes',
    'Electrical & Wiring',
    'Marble & Tiles',
    'Paint & Chemicals',
    'Carpentry & Hardware',
    'Safety & Tools',
    'General Supplies',
  ];

  final List<String> _units = [
    'Bags',
    'Tons',
    'Pieces',
    'Sq. Ft.',
    'Meters',
    'Liters',
    'Boxes',
    'Trucks',
  ];

  @override
  void initState() {
    super.initState();
    _itemNameController.addListener(_onItemNameChanged);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _itemNameController.removeListener(_onItemNameChanged);
    _itemNameController.dispose();
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onItemNameChanged() {
    final trimmed = _itemNameController.text.trim();
    _debounceTimer?.cancel();

    if (trimmed.length < 2) {
      if (_aiMatchResult != null || _resolvedSkuId != null || _isAiMatching) {
        setState(() {
          _aiMatchResult = null;
          _resolvedSkuId = null;
          _isAiMatching = false;
        });
      }
      return;
    }

    setState(() => _isAiMatching = true);
    _debounceTimer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final res = await apiClient.post('/materials/ai-match', data: {
          'text': trimmed,
          'projectId': widget.projectId,
          'category': _selectedCategory,
          'unit': _selectedUnit,
        });

        if (!mounted) return;
        final data = res.data != null ? Map<String, dynamic>.from(res.data as Map) : null;
        setState(() {
          _isAiMatching = false;
          _aiMatchResult = data;
          if (data != null && data['sku'] != null) {
            _resolvedSkuId = data['sku']['id']?.toString();

            // Auto-align category
            final skuCat = data['sku']['category']?.toString();
            if (skuCat != null) {
              final catMatch = _categories.firstWhere(
                (c) => c.toLowerCase().contains(skuCat.toLowerCase()) || skuCat.toLowerCase().contains(c.toLowerCase()),
                orElse: () => _selectedCategory,
              );
              _selectedCategory = catMatch;
            }

            // Auto-align unit
            final skuUnit = (data['extractedUnit'] ?? data['sku']['default_unit'])?.toString();
            if (skuUnit != null) {
              final unitMatch = _units.firstWhere(
                (u) => u.toLowerCase() == skuUnit.toLowerCase() || u.toLowerCase().contains(skuUnit.toLowerCase()),
                orElse: () => _selectedUnit,
              );
              _selectedUnit = unitMatch;
            }

            // Auto-fill quantity if extracted and user hasn't explicitly customized
            if (data['extractedQuantity'] != null) {
              _quantityController.text = data['extractedQuantity'].toString();
            }
          }
        });
      } catch (e) {
        debugPrint('AI Material match error: $e');
        if (mounted) setState(() => _isAiMatching = false);
      }
    });
  }

  Color _getStockStatusColor(String? status) {
    switch (status) {
      case 'healthy':
        return const Color(0xFF16A34A);
      case 'low_stock':
        return const Color(0xFFD97706);
      case 'out_of_stock':
        return const Color(0xFFDC2626);
      default:
        return Colors.blue;
    }
  }

  Future<void> _submitRequest() async {
    final itemName = _itemNameController.text.trim();
    if (itemName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter the Material Item Name')),
      );
      return;
    }

    final quantity = double.tryParse(_quantityController.text.trim()) ?? 1.0;

    setState(() => _isSubmitting = true);

    try {
      await apiClient.post('/materials/requests', data: {
        'taskId': widget.taskId,
        'taskTitle': widget.taskTitle,
        'projectId': widget.projectId,
        'flatId': widget.flatId,
        'areaName': widget.areaName,
        'materialSkuId': _resolvedSkuId ?? _aiMatchResult?['sku']?['id'],
        'itemName': itemName,
        'category': _selectedCategory,
        'quantity': quantity,
        'unit': _selectedUnit,
        'urgency': _selectedUrgency,
        'requiredBy': _requiredBy?.toIso8601String(),
        'notes': _notesController.text.trim(),
      });

      widget.onSubmitted();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Material request for "$itemName" submitted successfully!')),
        );
      }
    } catch (e) {
      debugPrint('Error creating material request: $e');
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit material request: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final content = Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.inventory_2_rounded, size: 20, color: AppTheme.accent),
                const SizedBox(width: 8),
                const Text('Request Material for Task', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'For: ${widget.taskTitle}',
              style: TextStyle(fontSize: 12, color: AppTheme.primary, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 14),

            // Material Name
            TextField(
              controller: _itemNameController,
              decoration: InputDecoration(
                labelText: 'Material / Item Name *',
                hintText: 'e.g. 50 bags ACC Cement, 12mm TMT Steel, Asian Paints Apex',
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
              ),
            ),

            // AI Material Agent Live Status Card
            if (_isAiMatching) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.blue),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'AI Agent analyzing material text & site stock ledger...',
                        style: TextStyle(fontSize: 11, color: Colors.blue, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_aiMatchResult != null && _aiMatchResult!['sku'] != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.auto_awesome, size: 14, color: Colors.blue),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _aiMatchResult!['isNew'] == true
                                ? 'AI Agent: Novel Material (Auto-registers SKU)'
                                : 'AI Agent: Matched to Stock Catalog',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: _getStockStatusColor(_aiMatchResult!['stockStatus']).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Site Stock: ${_aiMatchResult!['currentSiteStock'] ?? 0} ${_aiMatchResult!['sku']['default_unit'] ?? ''}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: _getStockStatusColor(_aiMatchResult!['stockStatus']),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Catalog Item: ${_aiMatchResult!['sku']['name']} (${_aiMatchResult!['sku']['category']})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (_aiMatchResult!['reasoning'] != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        _aiMatchResult!['reasoning'],
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.white60 : Colors.black54,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.sync_alt_rounded, size: 11, color: Colors.green.shade700),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Will automatically increment site stock ledger when marked delivered.',
                            style: TextStyle(fontSize: 9.5, color: Colors.green.shade700, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),

            // Category Dropdown
            DropdownButtonFormField<String>(
              key: ValueKey('category_$_selectedCategory'),
              initialValue: _selectedCategory,
              decoration: InputDecoration(
                labelText: 'Category',
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedCategory = v);
              },
            ),
            const SizedBox(height: 12),

            // Quantity and Unit
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _quantityController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Desired Quantity *',
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('unit_$_selectedUnit'),
                    initialValue: _selectedUnit,
                    decoration: InputDecoration(
                      labelText: 'Unit',
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u, style: const TextStyle(fontSize: 13)))).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedUnit = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Urgency and Required Date
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _selectedUrgency,
                    decoration: InputDecoration(
                      labelText: 'Urgency',
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'low', child: Text('Low')),
                      DropdownMenuItem(value: 'medium', child: Text('Medium')),
                      DropdownMenuItem(value: 'high', child: Text('High')),
                      DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedUrgency = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      _requiredBy == null ? 'Needed By' : DateFormat('MMM d').format(_requiredBy!),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _requiredBy ?? DateTime.now().add(const Duration(days: 2)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 90)),
                        );
                        if (picked != null) setState(() => _requiredBy = picked);
                      },
                      child: const Text('Change'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Notes
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Notes / Reason (Optional)',
                hintText: 'e.g. For column casting tomorrow morning',
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 20),

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(
                onPressed: _isSubmitting ? null : _submitRequest,
                child: _isSubmitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Submit Material Request', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );

    if (isWindowsDesktop) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
            child: content,
          ),
        ),
      );
    }
    return content;
  }
}

/// Delivery and Receipt Upload Sheet when materials arrive.
class TaskMaterialDeliverySheet extends StatefulWidget {
  final Map<String, dynamic> request;
  final VoidCallback onDelivered;

  const TaskMaterialDeliverySheet({
    super.key,
    required this.request,
    required this.onDelivered,
  });

  @override
  State<TaskMaterialDeliverySheet> createState() => _TaskMaterialDeliverySheetState();
}

class _TaskMaterialDeliverySheetState extends State<TaskMaterialDeliverySheet> {
  final _receiptNoteController = TextEditingController();
  File? _selectedReceiptFile;
  bool _isUploading = false;
  double _uploadProgress = 0.0;

  @override
  void dispose() {
    _receiptNoteController.dispose();
    super.dispose();
  }

  Future<void> _pickReceipt(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source, imageQuality: 85);
      if (picked != null) {
        setState(() {
          _selectedReceiptFile = File(picked.path);
        });
      }
    } catch (e) {
      debugPrint('Error picking receipt image: $e');
    }
  }

  Future<void> _submitDelivery() async {
    final requestId = (widget.request['id'] ?? widget.request['_id']).toString();
    setState(() {
      _isUploading = true;
      _uploadProgress = 0.2;
    });

    String? receiptUrl;

    // 1. Upload receipt to Cloudinary if a photo was picked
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
        setState(() => _uploadProgress = 0.7);
      } catch (err) {
        debugPrint('Cloudinary upload error, using direct server buffer upload: $err');
      }
    }

    // 2. Post delivery status to backend
    try {
      if (receiptUrl != null) {
        await apiClient.post('/materials/requests/$requestId/deliver', data: {
          'receiptUrl': receiptUrl,
          'receiptNote': _receiptNoteController.text.trim(),
        });
      } else if (_selectedReceiptFile != null) {
        // Direct multipart upload fallback
        final formData = FormData.fromMap({
          'receiptNote': _receiptNoteController.text.trim(),
          'file': await MultipartFile.fromFile(_selectedReceiptFile!.path),
        });
        await apiClient.post('/materials/requests/$requestId/deliver', data: formData);
      } else {
        await apiClient.post('/materials/requests/$requestId/deliver', data: {
          'receiptNote': _receiptNoteController.text.trim(),
        });
      }

      widget.onDelivered();
      if (mounted) {
        final itemName = widget.request['item_name'] ?? 'Material';
        final qty = widget.request['quantity'] ?? '1';
        final unit = widget.request['unit'] ?? 'units';

        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '✓ Delivery confirmed! Stock page automatically updated (+ $qty $unit for $itemName)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error marking delivery: $e');
      if (mounted) {
        setState(() => _isUploading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to confirm delivery: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemName = widget.request['item_name'] ?? 'Material';
    final qty = widget.request['quantity'] ?? '1';
    final unit = widget.request['unit'] ?? 'units';

    final content = Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_shipping_rounded, size: 22, color: AppTheme.success),
                const SizedBox(width: 8),
                const Text('Mark Material as Delivered', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Item: $itemName • $qty $unit',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.primary),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF16A34A).withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, size: 14, color: Color(0xFF16A34A)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'AI Agent will automatically increment on-site stock by $qty $unit upon delivery confirmation.',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF16A34A)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Receipt Photo Picker
            const Text('Delivery Receipt / Challan Photo *', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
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
                    icon: const CircleAvatar(
                      backgroundColor: Colors.black54,
                      radius: 14,
                      child: Icon(Icons.close, size: 16, color: Colors.white),
                    ),
                    onPressed: () => setState(() => _selectedReceiptFile = null),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickReceipt(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_rounded, size: 16),
                    label: const Text('Take Photo', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickReceipt(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_rounded, size: 16),
                    label: const Text('Upload File', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Receipt Notes / Challan Number
            TextField(
              controller: _receiptNoteController,
              decoration: InputDecoration(
                labelText: 'Delivery Notes / Challan # (Optional)',
                hintText: 'e.g. Challan #CH-9921 received in good condition',
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),

            if (_isUploading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _uploadProgress > 0 ? _uploadProgress : null),
              const SizedBox(height: 4),
              const Center(
                child: Text('Uploading receipt and updating records...', style: TextStyle(fontSize: 11)),
              ),
            ],

            const SizedBox(height: 20),

            // Confirm Button
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                onPressed: _isUploading ? null : _submitDelivery,
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Confirm Delivery & Save Receipt', style: TextStyle(fontWeight: FontWeight.bold)),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
              ),
            ),
          ],
        ),
      ),
    );

    if (isWindowsDesktop) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
            child: content,
          ),
        ),
      );
    }
    return content;
  }
}

/// Dialog to view a delivery receipt photo and details.
class ReceiptPreviewDialog extends StatelessWidget {
  final Map<String, dynamic> request;

  const ReceiptPreviewDialog({super.key, required this.request});

  @override
  Widget build(BuildContext context) {
    final itemName = request['item_name'] ?? 'Material';
    final qty = request['quantity'] ?? '1';
    final unit = request['unit'] ?? 'units';
    final receiptUrl = request['receipt_url']?.toString() ?? '';
    final receiptNote = request['receipt_note']?.toString();
    final deliveredBy = request['deliveredBy']?['name']?.toString() ?? 'Site Staff';
    DateTime? deliveredAt;
    if (request['delivered_at'] != null) {
      try {
        deliveredAt = DateTime.parse(request['delivered_at'].toString());
      } catch (_) {}
    }

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.receipt_long_rounded, color: Colors.blueAccent),
          const SizedBox(width: 8),
          const Text('Delivery Receipt', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$itemName • $qty $unit', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              if (deliveredAt != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Delivered on ${DateFormat('MMM d, yyyy • h:mm a').format(deliveredAt)} by $deliveredBy',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
              if (receiptNote != null && receiptNote.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('Notes: $receiptNote', style: const TextStyle(fontSize: 12)),
                ),
              ],
              const SizedBox(height: 12),
              if (receiptUrl.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: receiptUrl.startsWith('http')
                      ? Image.network(
                          receiptUrl,
                          fit: BoxFit.contain,
                          loadingBuilder: (_, child, progress) {
                            if (progress == null) return child;
                            return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
                          },
                          errorBuilder: (context, error, stackTrace) => const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: Text('Receipt image preview unavailable')),
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.all(20),
                          alignment: Alignment.center,
                          child: const Text('Local receipt document saved on server.'),
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
