import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';

import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/task_material_workflow.dart';
import '../widgets/visual_material_chip_grid.dart';
import '../widgets/stepper_counter_tile.dart';
import 'gallery_tab.dart' show cloudinaryCloudName, cloudinaryUploadPreset;

class MaterialRequestsScreen extends ConsumerStatefulWidget {
  final String projectId;
  const MaterialRequestsScreen({super.key, required this.projectId});

  @override
  ConsumerState<MaterialRequestsScreen> createState() => _MaterialRequestsScreenState();
}

class _MaterialRequestsScreenState extends ConsumerState<MaterialRequestsScreen> {
  // Sub-tabs: 0 = Stock (Have It), 1 = Orders (Need It), 2 = Invoices & Vendors (Got It)
  int _tabIndex = 0;
  int _vaultSubTab = 0; // 0 = Invoice Vault, 1 = Vendor Directory

  bool _isLoading = true;
  List<Map<String, dynamic>> _inventory = [];
  List<Map<String, dynamic>> _catalog = [];
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _transfers = [];
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _vendors = [];
  List<Map<String, dynamic>> _flats = [];
  List<Map<String, dynamic>> _projects = [];

  // Filter states
  String _stockFilter = 'all'; // all, healthy, low_stock, out_of_stock
  String _statusFilter = 'all'; // all, pending, approved, ordered, delivered
  String _invoiceFilter = 'all'; // all, pending, paid, disputed
  String _vendorCategoryFilter = 'all';
  final TextEditingController _vendorSearchController = TextEditingController();
  String _vendorSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  @override
  void dispose() {
    _vendorSearchController.dispose();
    super.dispose();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final res = await Future.wait([
        apiClient.get('/materials/inventory?projectId=${widget.projectId}').catchError((_) => apiClient.get('/materials/inventory?projectId=${widget.projectId}')),
        apiClient.get('/materials/catalog').catchError((_) => apiClient.get('/materials/catalog')),
        apiClient.get('/materials/requests?projectId=${widget.projectId}'),
        apiClient.get('/materials/transfers?projectId=${widget.projectId}').catchError((_) => apiClient.get('/materials/transfers')),
        apiClient.get('/materials/invoices?projectId=${widget.projectId}').catchError((_) => apiClient.get('/materials/invoices')),
        apiClient.get('/materials/vendors'),
        apiClient.get('/flats?projectId=${widget.projectId}'),
        apiClient.get('/projects'),
      ]);

      if (mounted) {
        setState(() {
          _inventory = (res[0].data as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
          _catalog = (res[1].data as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
          _requests = (res[2].data as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
          _transfers = (res[3].data as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
          _invoices = (res[4].data as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
          _vendors = (res[5].data as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
          _flats = (res[6].data as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
          _projects = (res[7].data as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading materials hub data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Helper Actions ──

  Future<void> _updateRequestStatus(String requestId, String newStatus) async {
    try {
      await apiClient.patch('/materials/requests/$requestId/status', data: {'status': newStatus});
      _fetchData();
    } catch (e) {
      debugPrint('Error updating request status: $e');
    }
  }

  Future<void> _confirmTransferReceipt(String transferId) async {
    try {
      await apiClient.patch('/materials/transfers/$transferId/confirm-receipt');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Material transfer received and added to site inventory!'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
      _fetchData();
    } catch (e) {
      debugPrint('Error confirming transfer receipt: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to confirm receipt: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _sharePo(Map<String, dynamic> req) async {
    final poNumber = req['po_number'] ?? 'PO-${req['id']}';
    final itemName = req['item_name'] ?? 'Materials';
    final qty = req['quantity'] ?? '';
    final unit = req['unit'] ?? 'units';
    final vendorName = req['vendor_name'] ?? req['vendor']?['name'] ?? 'Vendor';
    final notes = req['notes'] != null ? '\nNotes: ${req['notes']}' : '';
    final poUrl = req['po_pdf_url'] ?? '/materials/requests/${req['id']}/po-pdf';

    final text = '📋 *PURCHASE ORDER: $poNumber*\n'
        'To: $vendorName\n'
        'Item: $itemName\n'
        'Quantity: $qty $unit\n'
        'Status: Approved for Delivery$notes\n'
        'View / Download PO PDF: $poUrl\n\n'
        '— Sent via SiteSync Construction ERP';

    await Share.share(text, subject: 'Purchase Order $poNumber');
  }

  Future<void> _callPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$cleaned');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot initiate call to $phone')),
      );
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d]'), '');
    final uri = Uri.parse('https://wa.me/$cleaned');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot open WhatsApp for $phone')),
      );
    }
  }

  Future<String?> _uploadImageToCloudinary(File file, String folder) async {
    try {
      final cloudinary = CloudinaryPublic(cloudinaryCloudName, cloudinaryUploadPreset, cache: false);
      final res = await cloudinary.uploadFile(
        CloudinaryFile.fromFile(
          file.path,
          resourceType: CloudinaryResourceType.Image,
          folder: folder,
        ),
      );
      return res.secureUrl;
    } catch (e) {
      debugPrint('Cloudinary upload error: $e');
      return null;
    }
  }

  // ── Modals & Sheets ──

  // 0. Add New Material Sheet
  void _showAddMaterialSheet() {
    final nameController = TextEditingController();
    final rateController = TextEditingController();
    final initialQtyController = TextEditingController(text: '0');
    final thresholdController = TextEditingController(text: '10');
    String selectedCategory = 'Cement & Concrete';
    String selectedUnit = 'Bags';
    bool isSubmitting = false;

    final categories = [
      'Cement & Concrete',
      'Steel & Rebar',
      'Bricks & Blocks',
      'Sand & Aggregates',
      'Plumbing & Pipes',
      'Electrical & Cables',
      'Tiles & Marble',
      'Paints & Primers',
      'Wood & Timber',
      'Hardware & Fasteners',
      'General Supplies',
    ];

    final units = [
      'Bags',
      'Tonnes',
      'Pcs / Nos',
      'Cu.m / Brass',
      'Litres',
      'Sq.ft',
      'Bundles',
      'Kg',
      'Boxes',
      'Metres',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white24 : Colors.black12,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.add_shopping_cart_rounded, color: AppTheme.primary, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Add New Material',
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                'Register item in catalog & set site stock',
                                style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: 'Material Name *',
                        hintText: 'e.g. UltraTech Super Cement 50kg, 12mm TMT Bar',
                        filled: true,
                        prefixIcon: const Icon(Icons.category_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: InputDecoration(
                        labelText: 'Material Category *',
                        filled: true,
                        prefixIcon: const Icon(Icons.layers_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                      onChanged: (val) {
                        if (val != null) setSheetState(() => selectedCategory = val);
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: selectedUnit,
                      decoration: InputDecoration(
                        labelText: 'Standard Unit *',
                        filled: true,
                        prefixIcon: const Icon(Icons.straighten, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                      onChanged: (val) {
                        if (val != null) setSheetState(() => selectedUnit = val);
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: initialQtyController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: 'Initial On-Site Stock',
                              hintText: '0',
                              suffixText: selectedUnit,
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: thresholdController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: 'Low Stock Threshold',
                              hintText: '10',
                              suffixText: selectedUnit,
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: rateController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Standard Rate per $selectedUnit (₹ INR, Optional)',
                        hintText: 'e.g. 380',
                        prefixText: '₹ ',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final name = nameController.text.trim();
                                if (name.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Please enter a material name')),
                                  );
                                  return;
                                }
                                setSheetState(() => isSubmitting = true);
                                try {
                                  final double initQty = double.tryParse(initialQtyController.text.trim()) ?? 0;
                                  final double threshold = double.tryParse(thresholdController.text.trim()) ?? 10;
                                  final double rate = double.tryParse(rateController.text.trim()) ?? 0;

                                  final catRes = await apiClient.post('/materials/catalog', data: {
                                    'name': name,
                                    'category': selectedCategory,
                                    'default_unit': selectedUnit,
                                    'standard_rate_inr': rate,
                                  });
                                  final newSku = catRes.data;
                                  final newSkuId = (newSku['id'] ?? newSku['_id']).toString();

                                  await apiClient.post('/materials/inventory/adjust', data: {
                                    'projectId': widget.projectId,
                                    'materialSkuId': newSkuId,
                                    'currentQty': initQty,
                                    'lowStockThreshold': threshold,
                                  });

                                  if (context.mounted) {
                                    Navigator.pop(sheetCtx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('✓ "$name" added to site inventory with $initQty $selectedUnit stock')),
                                    );
                                  }
                                  _fetchData();
                                } catch (e) {
                                  debugPrint('Error adding material: $e');
                                  setSheetState(() => isSubmitting = false);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed to add material: $e')),
                                    );
                                  }
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check_circle_outline, size: 18),
                        label: const Text('Add Material to Inventory', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Material(
                borderRadius: BorderRadius.circular(20),
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F1B2E) : Colors.white,
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  // 0.1 Tailored Reorder Sheet (Tailored specifically to this material, no other materials shown)
  void _showTailoredReorderSheet(Map<String, dynamic> item) {
    final sku = (item['sku'] is Map) ? item['sku'] as Map<String, dynamic> : <String, dynamic>{};
    final skuId = (sku['id'] ?? sku['_id'] ?? item['material_sku_id'] ?? item['id'] ?? '').toString().replaceAll('virtual_', '');
    final name = (item['name'] ?? sku['name'] ?? 'Material').toString();
    final category = (item['category'] ?? sku['category'] ?? 'General Supplies').toString();
    final unit = (item['default_unit'] ?? sku['default_unit'] ?? 'units').toString();
    final double currentQty = (item['current_qty'] as num?)?.toDouble() ?? 0;
    final double threshold = (item['low_stock_threshold'] as num?)?.toDouble() ?? 10;
    final double standardRate = (sku['standard_rate_inr'] as num?)?.toDouble() ?? 0;
    final trafficStatus = (item['traffic_status'] ?? 'healthy').toString();

    final double deficit = threshold > currentQty ? (threshold - currentQty) : 0;
    double quantity = deficit > 0 ? (deficit * 1.5).ceilToDouble() : (threshold > 0 ? threshold : 10);
    if (quantity < 1) quantity = 1;

    String selectedUrgency = currentQty <= 0 ? 'urgent' : (currentQty <= threshold * 0.5 ? 'high' : 'medium');
    String? selectedFlatId;
    String? selectedVendorId;
    final notesController = TextEditingController();
    bool isSubmitting = false;

    final relevantVendors = _vendors.where((v) {
      final vCat = (v['category'] ?? '').toString().toLowerCase();
      final cat = category.toLowerCase();
      return vCat.isNotEmpty && (cat.contains(vCat) || vCat.contains(cat));
    }).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final estimatedCost = standardRate > 0 ? (quantity * standardRate) : 0.0;

            Color statusColor = Colors.green;
            String statusLabel = 'In Stock';
            if (trafficStatus == 'out_of_stock') {
              statusColor = Colors.red;
              statusLabel = 'Out of Stock (0 $unit)';
            } else if (trafficStatus == 'low_stock') {
              statusColor = Colors.amber.shade800;
              statusLabel = 'Low Stock (${currentQty.toStringAsFixed(0)} / ${threshold.toStringAsFixed(0)} $unit)';
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white24 : Colors.black12,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.shopping_cart_outlined, color: Colors.orange, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Reorder Material',
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                'Restock order for this specific material',
                                style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Material Focus Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: isDark ? 0.12 : 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isDark ? Colors.white12 : Colors.black12,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        category,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: isDark ? Colors.white70 : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      name,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  statusLabel,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: statusColor),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Current: ${currentQty.toStringAsFixed(0)} $unit',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                              Text(
                                'Threshold: ${threshold.toStringAsFixed(0)} $unit',
                                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                              if (standardRate > 0)
                                Text(
                                  '₹${standardRate.toStringAsFixed(0)} / $unit',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.accent),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Stepper Counter for Quantity
                    StepperCounterTile(
                      label: 'Reorder Quantity ($unit)',
                      value: quantity,
                      unit: unit,
                      min: 1,
                      onChanged: (v) => setSheetState(() => quantity = v),
                    ),
                    const SizedBox(height: 6),

                    // Quick Increment Chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [10.0, 25.0, 50.0, 100.0].map((preset) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              label: Text('+$preset $unit', style: const TextStyle(fontSize: 11)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                setSheetState(() => quantity += preset);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    if (estimatedCost > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.accent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.currency_rupee, size: 14, color: AppTheme.accent),
                            const SizedBox(width: 4),
                            Text(
                              'Estimated Order Total: ₹${estimatedCost.toStringAsFixed(0)}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.accent),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Urgency Level
                    const Text('Urgency Level', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _buildUrgencyRadio('low', 'Low', Colors.blue, selectedUrgency, (v) => setSheetState(() => selectedUrgency = v)),
                        _buildUrgencyRadio('medium', 'Medium', Colors.teal, selectedUrgency, (v) => setSheetState(() => selectedUrgency = v)),
                        _buildUrgencyRadio('high', 'High', Colors.orange, selectedUrgency, (v) => setSheetState(() => selectedUrgency = v)),
                        _buildUrgencyRadio('urgent', 'URGENT', Colors.red, selectedUrgency, (v) => setSheetState(() => selectedUrgency = v)),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Flat Destination
                    DropdownButtonFormField<String?>(
                      initialValue: selectedFlatId,
                      decoration: InputDecoration(
                        labelText: 'Area / Flat Destination (Optional)',
                        filled: true,
                        prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('🏢 Whole Project / Stockyard')),
                        ..._flats.map((f) => DropdownMenuItem<String?>(
                              value: f['id'].toString(),
                              child: Text('${f['category'] == 'common_area' ? '🏢 ' : '🚪 Flat '}${f['flat_number']}'),
                            )),
                      ],
                      onChanged: (v) => setSheetState(() => selectedFlatId = v),
                    ),
                    const SizedBox(height: 14),

                    // Preferred Vendor
                    if (_vendors.isNotEmpty) ...[
                      DropdownButtonFormField<String?>(
                        initialValue: selectedVendorId,
                        decoration: InputDecoration(
                          labelText: 'Preferred Vendor (Optional)',
                          filled: true,
                          prefixIcon: const Icon(Icons.storefront_outlined, size: 20),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Default / Any Registered Supplier')),
                          ...(relevantVendors.isNotEmpty ? relevantVendors : _vendors).map((v) {
                            final vId = (v['id'] ?? v['_id']).toString();
                            final vName = v['name'] ?? 'Vendor';
                            final vCity = v['city'] ?? '';
                            return DropdownMenuItem<String?>(
                              value: vId,
                              child: Text('$vName ${vCity.isNotEmpty ? "($vCity)" : ""}'),
                            );
                          }),
                        ],
                        onChanged: (v) => setSheetState(() => selectedVendorId = v),
                      ),
                      const SizedBox(height: 14),
                    ],

                    TextField(
                      controller: notesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Purchase Order Notes / Specifications',
                        hintText: 'e.g. Brand requirement, test certificate needed...',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: selectedUrgency == 'urgent' ? Colors.red : AppTheme.primary,
                        ),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                setSheetState(() => isSubmitting = true);
                                try {
                                  await apiClient.post('/materials/requests', data: {
                                    'projectId': widget.projectId,
                                    'materialSkuId': skuId.isNotEmpty ? skuId : null,
                                    'clientSyncId': generateClientSyncId(),
                                    'itemName': name,
                                    'category': category,
                                    'quantity': quantity,
                                    'unit': unit,
                                    'urgency': selectedUrgency,
                                    'flatId': selectedFlatId,
                                    'vendorId': selectedVendorId,
                                    'notes': notesController.text.trim(),
                                  });
                                  if (context.mounted) {
                                    Navigator.pop(sheetCtx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('✓ Reorder submitted for $quantity $unit $name'),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  if (mounted) {
                                    setState(() => _tabIndex = 1);
                                    _fetchData();
                                  }
                                } catch (e) {
                                  debugPrint('Failed to submit tailored reorder: $e');
                                  setSheetState(() => isSubmitting = false);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed to submit reorder: $e')),
                                    );
                                  }
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          'Submit Reorder for $name',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Material(
                borderRadius: BorderRadius.circular(20),
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F1B2E) : Colors.white,
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  // 0.2 Adjust Stock / Threshold Sheet
  void _showAdjustStockSheet(Map<String, dynamic> item) {
    final sku = (item['sku'] is Map) ? item['sku'] as Map<String, dynamic> : <String, dynamic>{};
    final skuId = (sku['id'] ?? sku['_id'] ?? item['material_sku_id'] ?? item['id'] ?? '').toString().replaceAll('virtual_', '');
    final name = (item['name'] ?? sku['name'] ?? 'Material').toString();
    final unit = (item['default_unit'] ?? sku['default_unit'] ?? 'units').toString();
    final double currentQty = (item['current_qty'] as num?)?.toDouble() ?? 0;
    final double threshold = (item['low_stock_threshold'] as num?)?.toDouble() ?? 10;

    final qtyController = TextEditingController(text: currentQty.toStringAsFixed(currentQty.truncateToDouble() == currentQty ? 0 : 1));
    final thresholdController = TextEditingController(text: threshold.toStringAsFixed(0));
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: isDark ? Colors.white24 : Colors.black12, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Adjust Stock & Threshold', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
                            Text(name, style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: qtyController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Current On-Site Quantity ($unit)',
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: thresholdController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Low Stock Alert Threshold ($unit)',
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              setSheetState(() => isSubmitting = true);
                              try {
                                final q = double.tryParse(qtyController.text.trim()) ?? currentQty;
                                final t = double.tryParse(thresholdController.text.trim()) ?? threshold;
                                await apiClient.post('/materials/inventory/adjust', data: {
                                  'projectId': widget.projectId,
                                  'materialSkuId': skuId,
                                  'currentQty': q,
                                  'lowStockThreshold': t,
                                });
                                if (context.mounted) {
                                  Navigator.pop(sheetCtx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('✓ Stock levels updated for $name')),
                                  );
                                }
                                if (mounted) _fetchData();
                              } catch (e) {
                                debugPrint('Error adjusting inventory: $e');
                                setSheetState(() => isSubmitting = false);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Failed to update stock: $e')),
                                  );
                                }
                              }
                            },
                      child: const Text('Save Stock Levels', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // 1. General Requisition Sheet (For creating request from scratch)
  void _showNewRequestSheet({Map<String, dynamic>? prefillItem}) {
    if (prefillItem != null) {
      _showTailoredReorderSheet(prefillItem);
      return;
    }
    String? selectedSkuId;
    String selectedItemName = '';
    String selectedCategory = 'Cement & Concrete';
    String selectedUnit = 'Bags';
    double quantity = 10;
    String selectedUrgency = 'medium';
    String? selectedFlatId;
    final notesController = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (sheetCtx) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Requisition Materials', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap an Indian construction SKU card below or customize quantity with large buttons',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 14),

                    // Visual SKU Chip Grid
                    VisualMaterialChipGrid(
                      catalogItems: _catalog,
                      selectedSkuId: selectedSkuId,
                      onSelect: (item) {
                        setSheetState(() {
                          selectedSkuId = item['id'] ?? item['_id'];
                          selectedItemName = item['name'] ?? '';
                          selectedCategory = item['category'] ?? 'General Supplies';
                          selectedUnit = item['default_unit'] ?? 'units';
                        });
                      },
                    ),
                    const SizedBox(height: 16),

                    // Selected item banner or custom name
                    if (selectedItemName.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.check_circle_outline, color: AppTheme.primary, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                selectedItemName,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                            Text(
                              selectedUnit,
                              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      )
                    else
                      TextField(
                        decoration: InputDecoration(
                          labelText: 'Custom Material Name *',
                          hintText: 'e.g. White Marble 2x2, Brass Hinges',
                          filled: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onChanged: (v) => selectedItemName = v,
                      ),
                    const SizedBox(height: 14),

                    // Stepper Counter Tile (Min 56px touch target)
                    StepperCounterTile(
                      label: 'Required Quantity',
                      value: quantity,
                      unit: selectedUnit,
                      min: 1,
                      onChanged: (v) => setSheetState(() => quantity = v),
                    ),
                    const SizedBox(height: 14),

                    // Urgency Selector
                    const Text('Urgency Level', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _buildUrgencyRadio('low', 'Low', Colors.blue, selectedUrgency, (v) => setSheetState(() => selectedUrgency = v)),
                        _buildUrgencyRadio('medium', 'Medium', Colors.teal, selectedUrgency, (v) => setSheetState(() => selectedUrgency = v)),
                        _buildUrgencyRadio('high', 'High', Colors.orange, selectedUrgency, (v) => setSheetState(() => selectedUrgency = v)),
                        _buildUrgencyRadio('urgent', 'URGENT', Colors.red, selectedUrgency, (v) => setSheetState(() => selectedUrgency = v)),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Flat / Area selector
                    DropdownButtonFormField<String?>(
                      initialValue: selectedFlatId,
                      decoration: InputDecoration(
                        labelText: 'Area / Flat (Optional)',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('🏢 Whole Project / Common')),
                        ..._flats.map((f) => DropdownMenuItem<String?>(
                              value: f['id'].toString(),
                              child: Text('${f['category'] == 'common_area' ? '🏢 ' : '🚪 Flat '}${f['flat_number']}'),
                            )),
                      ],
                      onChanged: (v) => setSheetState(() => selectedFlatId = v),
                    ),
                    const SizedBox(height: 14),

                    // Notes
                    TextField(
                      controller: notesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Notes / Specifications',
                        hintText: 'e.g. High early strength, test certificates required',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Submit button
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final name = selectedItemName.trim();
                                if (name.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Please select or enter a material name')),
                                  );
                                  return;
                                }
                                setSheetState(() => isSubmitting = true);
                                try {
                                  await apiClient.post('/materials/requests', data: {
                                    'projectId': widget.projectId,
                                    'materialSkuId': (selectedSkuId != null && selectedSkuId!.isNotEmpty)
                                        ? selectedSkuId!.replaceAll('virtual_', '')
                                        : null,
                                    'clientSyncId': generateClientSyncId(),
                                    'itemName': name,
                                    'category': selectedCategory,
                                    'quantity': quantity,
                                    'unit': selectedUnit,
                                    'urgency': selectedUrgency,
                                    'flatId': selectedFlatId,
                                    'notes': notesController.text.trim(),
                                  });
                                  if (context.mounted) {
                                    Navigator.pop(sheetCtx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('✓ Requisition submitted for $quantity $selectedUnit $name'),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  if (mounted) {
                                    setState(() => _tabIndex = 1);
                                    _fetchData();
                                  }
                                } catch (e) {
                                  debugPrint('Failed to submit requisition: $e');
                                  setSheetState(() => isSubmitting = false);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed to submit requisition: $e')),
                                    );
                                  }
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.send_rounded),
                        label: const Text('Submit Material Requisition', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Container(
                decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  // 2. Consumption Modal (- Used)
  void _showConsumptionSheet(Map<String, dynamic> item) {
    final sku = (item['sku'] is Map) ? item['sku'] as Map<String, dynamic> : <String, dynamic>{};
    final skuId = (sku['id'] ?? sku['_id'] ?? item['material_sku_id'] ?? item['id'] ?? '').toString().replaceAll('virtual_', '');
    final name = (item['name'] ?? sku['name'] ?? 'Material').toString();
    final unit = (item['default_unit'] ?? sku['default_unit'] ?? 'units').toString();
    final double maxQty = (item['current_qty'] as num?)?.toDouble() ?? 0;
    double qtyToConsume = maxQty > 0 ? 1 : 0;
    String? selectedFlatId;
    final notesController = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (sheetCtx) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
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
                        const Expanded(
                          child: Text(
                            'Log Daily Consumption (- Used)',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Deducts used materials from current on-site inventory',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 14),

                    // Material Info Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.inventory_2, color: AppTheme.primary, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                Text('Available Stock: $maxQty $unit', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Stepper Counter for Qty Consumed
                    StepperCounterTile(
                      label: 'Quantity Consumed Today *',
                      value: qtyToConsume,
                      unit: unit,
                      min: 1,
                      max: maxQty,
                      onChanged: (v) => setSheetState(() => qtyToConsume = v),
                    ),
                    const SizedBox(height: 14),

                    // Flat / Area selector
                    DropdownButtonFormField<String?>(
                      initialValue: selectedFlatId,
                      decoration: InputDecoration(
                        labelText: 'Used In Flat / Area (Optional)',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('🏢 General Site Work')),
                        ..._flats.map((f) => DropdownMenuItem<String?>(
                              value: f['id'].toString(),
                              child: Text('${f['category'] == 'common_area' ? '🏢 ' : '🚪 Flat '}${f['flat_number']}'),
                            )),
                      ],
                      onChanged: (v) => setSheetState(() => selectedFlatId = v),
                    ),
                    const SizedBox(height: 14),

                    TextField(
                      controller: notesController,
                      decoration: InputDecoration(
                        labelText: 'Work Done / Notes',
                        hintText: 'e.g. Plastering dining hall, beam casting',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Submit button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.deepOrange),
                        onPressed: isSubmitting || maxQty <= 0
                            ? null
                            : () async {
                                setSheetState(() => isSubmitting = true);
                                try {
                                  await apiClient.post('/materials/inventory/consume', data: {
                                    'project_id': widget.projectId,
                                    'material_sku_id': skuId,
                                    'client_sync_id': generateClientSyncId(),
                                    'qty': qtyToConsume,
                                    'flat_id': selectedFlatId,
                                    'notes': notesController.text.trim(),
                                  });
                                  if (context.mounted) {
                                    Navigator.pop(sheetCtx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('✓ Deducted $qtyToConsume $unit $name from stock'),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  if (mounted) _fetchData();
                                } catch (e) {
                                  debugPrint('Error logging consumption: $e');
                                  setSheetState(() => isSubmitting = false);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed to log consumption: $e')),
                                    );
                                  }
                                }
                              },
                        icon: const Icon(Icons.remove_circle_outline),
                        label: Text('Deduct $qtyToConsume $unit from Stock', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Container(
                decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  // 3. Inter-Site Transfer Modal
  void _showTransferSheet(Map<String, dynamic> item) {
    final sku = (item['sku'] is Map) ? item['sku'] as Map<String, dynamic> : <String, dynamic>{};
    final skuId = (sku['id'] ?? sku['_id'] ?? item['material_sku_id'] ?? item['id'] ?? '').toString().replaceAll('virtual_', '');
    final name = (item['name'] ?? sku['name'] ?? 'Material').toString();
    final unit = (item['default_unit'] ?? sku['default_unit'] ?? 'units').toString();
    final double maxQty = (item['current_qty'] as num?)?.toDouble() ?? 0;
    double transferQty = maxQty > 0 ? 1 : 0;
    String? destinationProjectId;
    final vehicleController = TextEditingController();
    final driverController = TextEditingController();
    bool isSubmitting = false;

    // Exclude current project
    final siblingProjects = _projects.where((p) => (p['id'] ?? p['_id']).toString() != widget.projectId).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (sheetCtx) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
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
                        const Expanded(
                          child: Text(
                            'Inter-Site Material Transfer',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Dispatch materials from this site to another ongoing project',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 14),

                    // Material & Source Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.local_shipping, color: Colors.blue, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                Text('Available for Transfer: $maxQty $unit', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Destination Project Dropdown
                    DropdownButtonFormField<String?>(
                      initialValue: destinationProjectId,
                      decoration: InputDecoration(
                        labelText: 'Destination Sibling Site *',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: siblingProjects.map((p) {
                        return DropdownMenuItem<String?>(
                          value: (p['id'] ?? p['_id']).toString(),
                          child: Text(p['name'] ?? 'Project'),
                        );
                      }).toList(),
                      onChanged: (v) => setSheetState(() => destinationProjectId = v),
                    ),
                    const SizedBox(height: 14),

                    // Transfer Quantity Stepper
                    StepperCounterTile(
                      label: 'Transfer Quantity *',
                      value: transferQty,
                      unit: unit,
                      min: 1,
                      max: maxQty,
                      onChanged: (v) => setSheetState(() => transferQty = v),
                    ),
                    const SizedBox(height: 14),

                    // Vehicle & Driver Details
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: vehicleController,
                            decoration: InputDecoration(
                              labelText: 'Vehicle / Lorry No.',
                              hintText: 'WB 19 AF 8821',
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: driverController,
                            decoration: InputDecoration(
                              labelText: 'Driver Name / Phone',
                              hintText: 'Harish (9830...)',
                              filled: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Submit Transfer Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.blue.shade700),
                        onPressed: isSubmitting || destinationProjectId == null || maxQty <= 0
                            ? null
                            : () async {
                                setSheetState(() => isSubmitting = true);
                                try {
                                  await apiClient.post('/materials/transfers', data: {
                                    'from_project_id': widget.projectId,
                                    'to_project_id': destinationProjectId,
                                    'material_sku_id': skuId,
                                    'client_sync_id': generateClientSyncId(),
                                    'qty': transferQty,
                                    'vehicle_number': vehicleController.text.trim(),
                                    'driver_name': driverController.text.trim(),
                                  });
                                  if (context.mounted) {
                                    Navigator.pop(sheetCtx);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('✓ Dispatched $transferQty $unit $name to sibling site'),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                  if (mounted) _fetchData();
                                } catch (e) {
                                  debugPrint('Failed to transfer stock: $e');
                                  setSheetState(() => isSubmitting = false);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed to transfer stock: $e')),
                                    );
                                  }
                                }
                              },
                        icon: const Icon(Icons.send_and_archive),
                        label: Text('Dispatch $transferQty $unit to Sibling Site', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Container(
                decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  // 4. 2-Photo Gate Check Delivery Receiving Flow
  void _showGateCheckSheet() {
    File? billPhoto;
    File? materialPhoto;
    String? selectedRequestId;
    String? selectedSkuId;
    String selectedUnit = 'units';
    double qtyReceived = 50;
    double qtyDamaged = 0;
    final invoiceNoController = TextEditingController();
    final notesController = TextEditingController();
    bool isUploading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (sheetCtx) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('📸 2-Photo Gate Check Receipt', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Photo 1: GST Challan/Bill (Mandatory)  •  Photo 2: Lorry / Material (Quality Check)',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 14),

                    // Order / SKU picker
                    DropdownButtonFormField<String?>(
                      initialValue: selectedRequestId,
                      decoration: InputDecoration(
                        labelText: 'Link to Purchase Order / Request (Optional)',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Direct Gate Delivery (No PO)')),
                        ..._requests.where((r) => r['status'] != 'delivered').map((r) {
                          final id = (r['id'] ?? r['_id']).toString();
                          return DropdownMenuItem<String?>(
                            value: id,
                            child: Text('${r['item_name']} (${r['quantity']} ${r['unit']}) - ${r['po_number'] ?? id}'),
                          );
                        }),
                      ],
                      onChanged: (v) {
                        setSheetState(() {
                          selectedRequestId = v;
                          if (v != null) {
                            final match = _requests.firstWhere((r) => (r['id'] ?? r['_id']).toString() == v);
                            selectedSkuId = match['material_sku_id'];
                            selectedUnit = match['unit'] ?? 'units';
                            qtyReceived = (match['quantity'] as num?)?.toDouble() ?? 50;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),

                    if (selectedRequestId == null) ...[
                      // SKU Picker if direct gate delivery
                      DropdownButtonFormField<String?>(
                        initialValue: selectedSkuId,
                        decoration: InputDecoration(
                          labelText: 'Select Material SKU *',
                          filled: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        items: _catalog.map((c) {
                          return DropdownMenuItem<String?>(
                            value: (c['id'] ?? c['_id']).toString(),
                            child: Text('${c['name']} (${c['default_unit']})'),
                          );
                        }).toList(),
                        onChanged: (v) {
                          setSheetState(() {
                            selectedSkuId = v;
                            final match = _catalog.firstWhere((c) => (c['id'] ?? c['_id']).toString() == v);
                            selectedUnit = match['default_unit'] ?? 'units';
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 2-Photo Row
                    Row(
                      children: [
                        // Photo 1: Challan / Bill (Mandatory)
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picker = ImagePicker();
                              final picked = await picker.pickImage(source: ImageSource.camera, imageQuality: 85);
                              if (picked != null) {
                                setSheetState(() => billPhoto = File(picked.path));
                              }
                            },
                            child: Container(
                              height: 110,
                              decoration: BoxDecoration(
                                color: billPhoto != null ? Colors.green.withValues(alpha: 0.1) : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: billPhoto != null ? Colors.green : Colors.grey.shade400,
                                  width: billPhoto != null ? 2 : 1,
                                ),
                              ),
                              child: billPhoto != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(billPhoto!, fit: BoxFit.cover),
                                    )
                                  : Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.receipt_long, color: AppTheme.primary, size: 32),
                                        const SizedBox(height: 4),
                                        const Text('Photo 1: Bill *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                        Text('Challan / Tax Invoice', style: TextStyle(fontSize: 10, color: AppTheme.textSecondary)),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Photo 2: Unloaded Material / Truck
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picker = ImagePicker();
                              final picked = await picker.pickImage(source: ImageSource.camera, imageQuality: 85);
                              if (picked != null) {
                                setSheetState(() => materialPhoto = File(picked.path));
                              }
                            },
                            child: Container(
                              height: 110,
                              decoration: BoxDecoration(
                                color: materialPhoto != null ? Colors.teal.withValues(alpha: 0.1) : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: materialPhoto != null ? Colors.teal : Colors.grey.shade400,
                                  width: materialPhoto != null ? 2 : 1,
                                ),
                              ),
                              child: materialPhoto != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(materialPhoto!, fit: BoxFit.cover),
                                    )
                                  : Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.local_shipping_outlined, color: Colors.teal, size: 32),
                                        const SizedBox(height: 4),
                                        const Text('Photo 2: Lorry / Goods', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                        Text('Optional proof photo', style: TextStyle(fontSize: 10, color: AppTheme.textSecondary)),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Invoice No.
                    TextField(
                      controller: invoiceNoController,
                      decoration: InputDecoration(
                        labelText: 'Challan / Invoice Number',
                        hintText: 'e.g. GST-INV-2026-908',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Stepper: Qty Received
                    StepperCounterTile(
                      label: 'Good Quantity Received (Adds to Stock) *',
                      value: qtyReceived,
                      unit: selectedUnit,
                      min: 1,
                      onChanged: (v) => setSheetState(() => qtyReceived = v),
                    ),
                    const SizedBox(height: 14),

                    // Stepper: Qty Damaged
                    StepperCounterTile(
                      label: 'Damaged / Rejected Quantity (Logged for Dispute)',
                      value: qtyDamaged,
                      unit: selectedUnit,
                      min: 0,
                      onChanged: (v) => setSheetState(() => qtyDamaged = v),
                    ),
                    const SizedBox(height: 14),

                    TextField(
                      controller: notesController,
                      decoration: InputDecoration(
                        labelText: 'Gate Check Notes',
                        hintText: 'e.g. 2 bags split on tailgate, driver signed acknowledgment',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Submit Gate Check
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
                        onPressed: isUploading || billPhoto == null || (selectedSkuId == null && selectedRequestId == null)
                            ? null
                            : () async {
                                setSheetState(() => isUploading = true);
                                try {
                                  // Upload photos to Cloudinary
                                  final billUrl = await _uploadImageToCloudinary(billPhoto!, 'materials_gate_check');
                                  String? materialUrl;
                                  if (materialPhoto != null) {
                                    materialUrl = await _uploadImageToCloudinary(materialPhoto!, 'materials_gate_check');
                                  }

                                  await apiClient.post('/materials/inventory/receive', data: {
                                    'project_id': widget.projectId,
                                    'material_sku_id': selectedSkuId,
                                    'request_id': selectedRequestId,
                                    'qty_received': qtyReceived,
                                    'qty_damaged': qtyDamaged,
                                    'invoice_number': invoiceNoController.text.trim(),
                                    'bill_image_url': billUrl ?? 'https://res.cloudinary.com/placeholder-bill.jpg',
                                    'delivery_photo_url': materialUrl,
                                    'notes': notesController.text.trim(),
                                  });

                                  if (context.mounted) Navigator.pop(context);
                                  _fetchData();
                                } catch (e) {
                                  debugPrint('Failed to submit gate check: $e');
                                  setSheetState(() => isUploading = false);
                                }
                              },
                        icon: isUploading
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.verified),
                        label: const Text('Verify Gate Delivery & Add Stock', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Container(
                decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  // 5. Add Vendor Sheet
  void _showAddVendorSheet() {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final contactPersonController = TextEditingController();
    final addressController = TextEditingController();
    final notesController = TextEditingController();
    String selectedCategory = 'Cement & Concrete';
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (ctx) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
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
                    const Text('Add Vendor to Directory', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: 'Vendor / Company Name *',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: InputDecoration(
                        labelText: 'Supply Category *',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      items: [
                        'Cement & Concrete',
                        'Steel & Metals',
                        'Sand & Aggregates',
                        'Masonry',
                        'Finishing',
                        'Electrical',
                        'Plumbing',
                        'Hardware & Tools',
                        'General Supplies',
                      ].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                      onChanged: (v) => setSheetState(() => selectedCategory = v ?? selectedCategory),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Phone Number (1-tap dial & WhatsApp) *',
                        hintText: '+919830112233',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: contactPersonController,
                      decoration: InputDecoration(
                        labelText: 'Contact Person Name',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: addressController,
                      decoration: InputDecoration(
                        labelText: 'Shop / Warehouse Address',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Notes & Supplies Catalog',
                        filled: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final name = nameController.text.trim();
                                final phone = phoneController.text.trim();
                                if (name.isEmpty || phone.isEmpty) return;
                                setSheetState(() => isSubmitting = true);
                                try {
                                  await apiClient.post('/materials/vendors', data: {
                                    'name': name,
                                    'category': selectedCategory,
                                    'phone': phone,
                                    'contactPerson': contactPersonController.text.trim(),
                                    'address': addressController.text.trim(),
                                    'notes': notesController.text.trim(),
                                  });
                                  if (context.mounted) Navigator.pop(context);
                                  _fetchData();
                                } catch (e) {
                                  debugPrint('Failed to save vendor: $e');
                                  setSheetState(() => isSubmitting = false);
                                }
                              },
                        icon: isSubmitting
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.person_add_alt_1),
                        label: const Text('Save Vendor to Directory', style: TextStyle(fontWeight: FontWeight.bold)),
                        style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindowsDesktop) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Container(
                decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
                child: content,
              ),
            ),
          );
        }
        return content;
      },
    );
  }

  Widget _buildUrgencyRadio(String value, String label, Color color, String current, Function(String) onSelect) {
    final isSelected = current == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => onSelect(value),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: isSelected ? color : Colors.grey.shade400, width: isSelected ? 2 : 1),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? color : null,
            ),
          ),
        ),
      ),
    );
  }

  // ── Main UI Build ──

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ref.watch(authProvider).currentUser;
    final canEdit = user?.role.canEdit ?? false;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        // 3-Sub-Tab Navigation Header (Responsive & Edge-to-Edge)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF142238) : Colors.white,
            border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 640;
              final tab2Label = isWide ? 'Invoices & Vendors' : 'Invoices';

              return Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F1A2A) : const Color(0xFFEEF2F7),
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  children: [
                    _buildSubTabButton(0, 'Stock', _inventory.length, isExpanded: true),
                    _buildSubTabButton(1, 'Orders', _requests.length, isExpanded: true),
                    _buildSubTabButton(2, tab2Label, _invoices.length, isExpanded: true),
                  ],
                ),
              );
            },
          ),
        ),

        // Body Content per Tab
        Expanded(
          child: _tabIndex == 0
              ? _buildStockView(isDark, canEdit)
              : _tabIndex == 1
                  ? _buildOrdersView(isDark, canEdit, user)
                  : _buildInvoicesAndVendorsView(isDark, canEdit),
        ),
      ],
    );
  }

  Widget _buildSubTabButton(int index, String label, int count, {bool isExpanded = true}) {
    final isSelected = _tabIndex == index;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final child = InkWell(
      onTap: () => setState(() => _tabIndex = index),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? (isDark ? const Color(0xFF203250) : Colors.white) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4)] : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? AppTheme.accent : (isDark ? Colors.white70 : Colors.black54),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected ? AppTheme.accent.withValues(alpha: 0.2) : (isDark ? Colors.white12 : Colors.black12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? AppTheme.accent : (isDark ? Colors.white70 : Colors.black54),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return isExpanded ? Expanded(child: child) : child;
  }

  // ─────────────────────────────────────────────────────────────
  // TAB 0: STOCK (HAVE IT)
  // ─────────────────────────────────────────────────────────────
  Widget _buildStockView(bool isDark, bool canEdit) {
    final healthyCount = _inventory.where((i) => i['traffic_status'] == 'healthy').length;
    final lowStockCount = _inventory.where((i) => i['traffic_status'] == 'low_stock').length;
    final outOfStockCount = _inventory.where((i) => i['traffic_status'] == 'out_of_stock').length;

    final filtered = _inventory.where((item) {
      if (_stockFilter == 'healthy' && item['traffic_status'] != 'healthy') return false;
      if (_stockFilter == 'low_stock' && item['traffic_status'] != 'low_stock') return false;
      if (_stockFilter == 'out_of_stock' && item['traffic_status'] != 'out_of_stock') return false;
      return true;
    }).toList();

    return Column(
      children: [
        // Traffic-Light Summary Bar & Action Buttons (Scaled for Mobile Margins)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0D1726) : const Color(0xFFF8FAFC),
            border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05))),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildStockFilterChip('all', 'All (${_inventory.length})', Colors.grey),
                      const SizedBox(width: 5),
                      _buildStockFilterChip('healthy', '✓ Healthy ($healthyCount)', Colors.green),
                      const SizedBox(width: 5),
                      _buildStockFilterChip('low_stock', '⚠ Low ($lowStockCount)', Colors.amber.shade800),
                      const SizedBox(width: 5),
                      _buildStockFilterChip('out_of_stock', '✕ Out ($outOfStockCount)', Colors.red),
                    ],
                  ),
                ),
              ),
              if (canEdit) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _showAddMaterialSheet,
                  icon: const Icon(Icons.add, size: 14),
                  label: const Text('Add Material', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () => _fetchData(),
                  icon: const Icon(Icons.refresh, size: 16),
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                ),
              ],
            ],
          ),
        ),

        // Stock Cards List
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 54, color: isDark ? Colors.white24 : Colors.black26),
                        const SizedBox(height: 12),
                        const Text(
                          'No inventory records found for this site',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Add custom site materials or seed standard construction SKUs',
                          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: _showAddMaterialSheet,
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('Add Material', style: TextStyle(fontSize: 12)),
                              style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
                            ),
                            OutlinedButton.icon(
                              onPressed: () async {
                                await apiClient.post('/materials/catalog/seed');
                                _fetchData();
                              },
                              icon: const Icon(Icons.auto_awesome, size: 16),
                              label: const Text('Seed Standard SKUs', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final item = filtered[i];
                    final sku = (item['sku'] is Map) ? item['sku'] as Map<String, dynamic> : <String, dynamic>{};
                    final name = (item['name'] ?? sku['name'] ?? 'Material SKU').toString();
                    final category = (item['category'] ?? sku['category'] ?? 'General').toString();
                    final unit = (item['default_unit'] ?? sku['default_unit'] ?? 'units').toString();
                    final currentQty = (item['current_qty'] as num?)?.toDouble() ?? 0;
                    final threshold = (item['low_stock_threshold'] as num?)?.toDouble() ?? 10;
                    final trafficStatus = (item['traffic_status'] ?? 'healthy').toString();
                    final standardRate = (sku['standard_rate_inr'] as num?)?.toDouble() ?? 0;

                    Color statusColor = Colors.green;
                    String statusText = 'HEALTHY';
                    if (trafficStatus == 'low_stock') {
                      statusColor = Colors.amber.shade800;
                      statusText = 'LOW STOCK';
                    } else if (trafficStatus == 'out_of_stock') {
                      statusColor = Colors.red;
                      statusText = 'OUT OF STOCK';
                    }

                    final double progress = threshold > 0 ? (currentQty / (threshold * 2)).clamp(0.0, 1.0) : 1.0;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      elevation: 0.5,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: statusColor.withValues(alpha: 0.35),
                          width: trafficStatus == 'out_of_stock' ? 2 : 1,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 5,
                                        runSpacing: 3,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              statusText,
                                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: statusColor),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              category,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: isDark ? Colors.white70 : Colors.black54,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        name,
                                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 3),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 2,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            'Min: ${threshold.toStringAsFixed(0)} $unit',
                                            style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white54 : Colors.black45),
                                          ),
                                          if (standardRate > 0) ...[
                                            Text('•', style: TextStyle(color: isDark ? Colors.white38 : Colors.black26, fontSize: 10)),
                                            Text(
                                              '₹${standardRate.toStringAsFixed(0)} / $unit',
                                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppTheme.accent),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Stock Quantity Badge (Compact)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        currentQty.toStringAsFixed(currentQty.truncateToDouble() == currentQty ? 0 : 1),
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: statusColor,
                                        ),
                                      ),
                                      Text(
                                        unit,
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600,
                                          color: statusColor,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Visual Stock Progress Level Bar
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 3.5,
                                backgroundColor: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Card Action Buttons (Responsive Layout with zero overflow)
                            Row(
                              children: [
                                if (canEdit)
                                  InkWell(
                                    onTap: () => _showAdjustStockSheet(item),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
                                      decoration: BoxDecoration(
                                        color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.04),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.tune, size: 12, color: isDark ? Colors.white70 : Colors.black54),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Adjust',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w500,
                                              color: isDark ? Colors.white70 : Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Wrap(
                                    spacing: 5,
                                    runSpacing: 5,
                                    alignment: WrapAlignment.end,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      if (canEdit) ...[
                                        // Transfer Out button
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                                            minimumSize: const Size(0, 28),
                                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          ),
                                          onPressed: currentQty > 0 ? () => _showTransferSheet(item) : null,
                                          icon: const Icon(Icons.swap_horiz, size: 12),
                                          label: const Text('Transfer', style: TextStyle(fontSize: 10.5)),
                                        ),

                                        // Deduct Used Consumption button
                                        FilledButton.tonalIcon(
                                          style: FilledButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                                            minimumSize: const Size(0, 28),
                                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          ),
                                          onPressed: currentQty > 0 ? () => _showConsumptionSheet(item) : null,
                                          icon: const Icon(Icons.remove, size: 12),
                                          label: const Text('Used', style: TextStyle(fontSize: 10.5)),
                                        ),
                                      ],

                                      // Tailored Reorder Button
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: trafficStatus == 'out_of_stock'
                                              ? Colors.red
                                              : (trafficStatus == 'low_stock' ? Colors.orange.shade800 : AppTheme.primary),
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 0),
                                          minimumSize: const Size(0, 28),
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () => _showTailoredReorderSheet(item),
                                        icon: const Icon(Icons.shopping_cart_outlined, size: 12),
                                        label: const Text('Reorder', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildStockFilterChip(String value, String label, Color color) {
    final isSelected = _stockFilter == value;
    return ChoiceChip(
      selected: isSelected,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: -2),
      label: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: isSelected ? color : null)),
      onSelected: (val) {
        if (val) setState(() => _stockFilter = value);
      },
    );
  }

  // ─────────────────────────────────────────────────────────────
  // TAB 1: ORDERS (NEED IT)
  // ─────────────────────────────────────────────────────────────
  Widget _buildOrdersView(bool isDark, bool canEdit, dynamic user) {
    final incomingTransfers = _transfers
        .where((t) => t['to_project_id'] == widget.projectId && t['status'] == 'in_transit')
        .toList();

    final filtered = _requests.where((r) {
      if (_statusFilter != 'all' && (r['status'] ?? 'pending') != _statusFilter) return false;
      return true;
    }).toList();

    return Column(
      children: [
        // Incoming Inter-Site Transfers Banner (if any)
        if (incomingTransfers.isNotEmpty)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.teal.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.teal.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.local_shipping, color: Colors.teal, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      '🚚 ${incomingTransfers.length} Incoming Inter-Site Transfer(s) In Transit',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.teal),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...incomingTransfers.map((t) {
                  final fromName = t['fromProject']?['name'] ?? 'Other Site';
                  final skuName = t['sku']?['name'] ?? 'Materials';
                  final qty = t['qty'] ?? 0;
                  final vehicle = t['vehicle_number'] ?? '';

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$qty x $skuName (from $fromName)${vehicle.isNotEmpty ? ' • $vehicle' : ''}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.success,
                            minimumSize: const Size(0, 32),
                          ),
                          onPressed: () => _confirmTransferReceipt(t['id']),
                          icon: const Icon(Icons.check, size: 14),
                          label: const Text('Confirm Receipt', style: TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),

        // Status filter bar & Requisition Action (Aligned to mobile margins)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0D1726) : const Color(0xFFF8FAFC),
            border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05))),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('all', 'All (${_requests.length})'),
                      const SizedBox(width: 5),
                      _buildFilterChip('pending', 'Pending (${_requests.where((r) => r['status'] == 'pending').length})'),
                      const SizedBox(width: 5),
                      _buildFilterChip('approved', 'Approved (${_requests.where((r) => r['status'] == 'approved').length})'),
                      const SizedBox(width: 5),
                      _buildFilterChip('ordered', 'Ordered (${_requests.where((r) => r['status'] == 'ordered').length})'),
                      const SizedBox(width: 5),
                      _buildFilterChip('delivered', 'Delivered (${_requests.where((r) => r['status'] == 'delivered').length})'),
                    ],
                  ),
                ),
              ),
              if (canEdit) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _showNewRequestSheet(),
                  icon: const Icon(Icons.add, size: 14),
                  label: const Text('Requisition', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ],
          ),
        ),

        // Requests List
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 54, color: isDark ? Colors.white24 : Colors.black26),
                      const SizedBox(height: 12),
                      const Text('No material requisitions found', style: TextStyle(fontSize: 14)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final req = filtered[i];
                    final itemName = req['item_name'] ?? 'Material';
                    final qty = req['quantity'] ?? 1;
                    final unit = req['unit'] ?? 'units';
                    final urgency = (req['urgency'] ?? 'medium').toString();
                    final status = (req['status'] ?? 'pending').toString();
                    final category = req['category'] ?? 'General';
                    final areaName = req['flat']?['flat_number'] ?? req['area_name'] ?? 'Whole Project';
                    final isCommon = req['flat']?['category'] == 'common_area';
                    final requesterName = req['requestedBy']?['name'] ?? 'Site Staff';
                    final created = req['created_at'] != null
                        ? DateFormat('dd MMM, hh:mm a').format(DateTime.parse(req['created_at']))
                        : '';
                    final taskTitle = req['task_title'] ?? req['task']?['title'];
                    final poNumber = req['po_number'];
                    final userId = user?.id;
                    final taskAssignees = (req['task']?['assignee_ids'] as List?) ?? [];
                    final isAssignee = userId != null && (taskAssignees.contains(userId) || req['task']?['assignee_id'] == userId);
                    final isRequester = userId != null && (req['requested_by'] == userId || req['requestedBy']?['id'] == userId);
                    final canMarkDelivered = canEdit || isAssignee || isRequester;

                    Color urgencyColor = Colors.teal;
                    if (urgency == 'urgent') urgencyColor = Colors.red;
                    if (urgency == 'high') urgencyColor = Colors.orange;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      elevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: urgency == 'urgent' ? Colors.red.withValues(alpha: 0.5) : (isDark ? Colors.white12 : Colors.black12),
                          width: urgency == 'urgent' ? 1.5 : 1,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: urgencyColor.withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              urgency.toUpperCase(),
                                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: urgencyColor),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: isDark ? Colors.white12 : Colors.black12,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              category,
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                                            ),
                                          ),
                                          if (poNumber != null) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.blue.withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                poNumber,
                                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.blue),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        itemName,
                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ),
                                // Quantity badge
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accent.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$qty $unit',
                                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.accent),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Details Row (Wrap to prevent overflow on mobile)
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(isCommon ? Icons.apartment : Icons.door_front_door_outlined, size: 14, color: AppTheme.textSecondary),
                                    const SizedBox(width: 4),
                                    Text(areaName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  ],
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.person_outline, size: 14, color: AppTheme.textSecondary),
                                    const SizedBox(width: 4),
                                    Text(requesterName, style: const TextStyle(fontSize: 12)),
                                  ],
                                ),
                                if (created.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.access_time, size: 14, color: AppTheme.textSecondary),
                                      const SizedBox(width: 4),
                                      Text(created, style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                                    ],
                                  ),
                              ],
                            ),
                            if (taskTitle != null && taskTitle.toString().trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppTheme.accent.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
                                ),
                                child: Text(
                                  'Task: $taskTitle',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.accent),
                                ),
                              ),
                            ],
                            const Divider(height: 20),

                            // Action Buttons & Status (Separated to eliminate flex overflow)
                            Row(
                              children: [
                                _buildStatusPill(status),
                                const Spacer(),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.end,
                              children: [
                                // 1-Tap WhatsApp PO Share for Approved requests
                                if (status == 'approved' || status == 'ordered')
                                  FilledButton.tonalIcon(
                                    onPressed: () => _sharePo(req),
                                    icon: const Icon(Icons.share, size: 14, color: Colors.teal),
                                    label: const Text('WhatsApp PO', style: TextStyle(fontSize: 12, color: Colors.teal, fontWeight: FontWeight.bold)),
                                    style: FilledButton.styleFrom(minimumSize: const Size(0, 32)),
                                  ),

                                if (canEdit && status == 'pending') ...[
                                  OutlinedButton(
                                    onPressed: () => _updateRequestStatus(req['id'], 'rejected'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.red,
                                      side: const BorderSide(color: Colors.red),
                                      minimumSize: const Size(0, 32),
                                    ),
                                    child: const Text('Reject', style: TextStyle(fontSize: 12)),
                                  ),
                                  FilledButton(
                                    onPressed: () => _updateRequestStatus(req['id'], 'approved'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppTheme.success,
                                      minimumSize: const Size(0, 32),
                                    ),
                                    child: const Text('Approve & Gen PO', style: TextStyle(fontSize: 12)),
                                  ),
                                ],

                                if (canEdit && status == 'approved')
                                  FilledButton.icon(
                                    onPressed: () => _updateRequestStatus(req['id'], 'ordered'),
                                    icon: const Icon(Icons.shopping_cart_checkout, size: 14),
                                    label: const Text('Mark Ordered', style: TextStyle(fontSize: 12)),
                                    style: FilledButton.styleFrom(minimumSize: const Size(0, 32)),
                                  ),

                                if ((status == 'ordered' || status == 'approved' || status == 'pending') && canMarkDelivered)
                                  FilledButton.icon(
                                    onPressed: () {
                                      showModalBottomSheet(
                                        context: context,
                                        isScrollControlled: true,
                                        backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
                                        builder: (_) => TaskMaterialDeliverySheet(
                                          request: req,
                                          onDelivered: _fetchData,
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.local_shipping_outlined, size: 14),
                                    label: const Text('Mark Delivered', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppTheme.success,
                                      minimumSize: const Size(0, 32),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────
  // TAB 2: INVOICES & VENDORS (GOT IT)
  // ─────────────────────────────────────────────────────────────
  Widget _buildInvoicesAndVendorsView(bool isDark, bool canEdit) {
    return Column(
      children: [
        // Sub-toggle: Invoice Vault (Gate Check) | Vendor Directory & Action Buttons
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0D1726) : const Color(0xFFF8FAFC),
            border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05))),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        selected: _vaultSubTab == 0,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: -2),
                        label: Text('🧾 Vault (${_invoices.length})', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                        onSelected: (val) {
                          if (val) setState(() => _vaultSubTab = 0);
                        },
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        selected: _vaultSubTab == 1,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: -2),
                        label: Text('📞 Vendors (${_vendors.length})', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                        onSelected: (val) {
                          if (val) setState(() => _vaultSubTab = 1);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              if (canEdit && _vaultSubTab == 0) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _showGateCheckSheet,
                  icon: const Icon(Icons.camera_alt, size: 14),
                  label: const Text('Gate Inspection', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.success,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
              if (canEdit && _vaultSubTab == 1) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _showAddVendorSheet,
                  icon: const Icon(Icons.person_add, size: 14),
                  label: const Text('Add Vendor', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ],
          ),
        ),

        // Sub-view Body
        Expanded(
          child: _vaultSubTab == 0
              ? _buildInvoiceVaultList(isDark, canEdit)
              : _buildVendorsView(isDark, canEdit),
        ),
      ],
    );
  }

  Widget _buildInvoiceVaultList(bool isDark, bool canEdit) {
    final filtered = _invoices.where((inv) {
      if (_invoiceFilter != 'all' && (inv['payment_status'] ?? 'pending') != _invoiceFilter) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        // Invoice payment filter bar
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              _buildInvoiceFilterChip('all', 'All (${_invoices.length})'),
              const SizedBox(width: 6),
              _buildInvoiceFilterChip('pending', 'Pending (${_invoices.where((i) => i['payment_status'] == 'pending').length})'),
              const SizedBox(width: 6),
              _buildInvoiceFilterChip('paid', 'Paid (${_invoices.where((i) => i['payment_status'] == 'paid').length})'),
              const SizedBox(width: 6),
              _buildInvoiceFilterChip('disputed', 'Disputed (${_invoices.where((i) => i['payment_status'] == 'disputed').length})'),
            ],
          ),
        ),

        // Invoices List
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.receipt_long, size: 54, color: isDark ? Colors.white24 : Colors.black26),
                      const SizedBox(height: 12),
                      const Text('No gate check invoices in vault yet', style: TextStyle(fontSize: 14)),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _showGateCheckSheet,
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('Receive First Gate Delivery'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final inv = filtered[i];
                    final invoiceNo = inv['invoice_no'] ?? 'Challan #${inv['id']}';
                    final vendorName = inv['vendor_name'] ?? 'Gate Supplier';
                    final qtyReceived = inv['qty_received'] ?? 0;
                    final qtyDamaged = inv['qty_damaged'] ?? 0;
                    final paymentStatus = inv['payment_status'] ?? 'pending';
                    final date = inv['received_at'] != null
                        ? DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.parse(inv['received_at']))
                        : '';
                    final billUrl = inv['bill_image_url'];

                    Color statusBg = Colors.amber.withValues(alpha: 0.15);
                    Color statusFg = Colors.amber.shade800;
                    if (paymentStatus == 'paid') {
                      statusBg = Colors.green.withValues(alpha: 0.15);
                      statusFg = Colors.green;
                    } else if (paymentStatus == 'disputed') {
                      statusBg = Colors.red.withValues(alpha: 0.15);
                      statusFg = Colors.red;
                    }

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      elevation: 1,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Challan Thumbnail
                            if (billUrl != null && billUrl.toString().startsWith('http'))
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  billUrl,
                                  width: 70,
                                  height: 70,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => Container(
                                    width: 70,
                                    height: 70,
                                    color: Colors.grey.shade300,
                                    child: const Icon(Icons.receipt, color: Colors.grey),
                                  ),
                                ),
                              )
                            else
                              Container(
                                width: 70,
                                height: 70,
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(Icons.receipt_long, color: AppTheme.primary, size: 30),
                              ),
                            const SizedBox(width: 14),

                            // Details
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          invoiceNo,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: statusBg,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          paymentStatus.toUpperCase(),
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusFg),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      _buildOcrStatusBadge(inv['ocr_status']),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(vendorName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Text('Good: $qtyReceived', style: const TextStyle(fontSize: 12, color: AppTheme.success, fontWeight: FontWeight.bold)),
                                      if (qtyDamaged > 0) ...[
                                        const SizedBox(width: 10),
                                        Text('Damaged: $qtyDamaged', style: const TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.bold)),
                                      ],
                                    ],
                                  ),
                                  if (inv['mismatch_note'] != null && inv['mismatch_note'].toString().isNotEmpty)
                                    Container(
                                      margin: const EdgeInsets.only(top: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.1),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.error_outline, size: 14, color: Colors.red),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              inv['mismatch_note'].toString(),
                                              style: const TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (date.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(date, style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45)),
                                  ],
                                ],
                              ),
                            ),

                            // Action Menu (Toggle payment status)
                            if (canEdit)
                              PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert, size: 20),
                                onSelected: (action) async {
                                  if (action == 're_ocr') {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Scanning invoice with Gemini Vision OCR...')),
                                    );
                                    await apiClient.post('/materials/invoices/${inv['id']}/ocr');
                                    _fetchData();
                                  } else {
                                    await apiClient.patch('/materials/invoices/${inv['id']}/payment-status', data: {
                                      'payment_status': action,
                                    });
                                    _fetchData();
                                  }
                                },
                                itemBuilder: (ctx) => [
                                  const PopupMenuItem(value: 're_ocr', child: Row(children: [Icon(Icons.auto_awesome, size: 16, color: Colors.blue), SizedBox(width: 8), Text('Re-scan AI OCR')])),
                                  const PopupMenuDivider(),
                                  const PopupMenuItem(value: 'pending', child: Text('Mark Pending')),
                                  const PopupMenuItem(value: 'paid', child: Text('✓ Mark Paid')),
                                  const PopupMenuItem(value: 'disputed', child: Text('⚠ Mark Disputed')),
                                ],
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildInvoiceFilterChip(String value, String label) {
    final isSelected = _invoiceFilter == value;
    return ChoiceChip(
      selected: isSelected,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: -2),
      label: Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
      onSelected: (val) {
        if (val) setState(() => _invoiceFilter = value);
      },
    );
  }

  // Preserved Vendor Directory View
  Widget _buildVendorsView(bool isDark, bool canEdit) {
    var filtered = _vendors.where((v) {
      if (_vendorCategoryFilter != 'all' && (v['category'] ?? '') != _vendorCategoryFilter) {
        return false;
      }
      if (_vendorSearchQuery.trim().isNotEmpty) {
        final q = _vendorSearchQuery.toLowerCase();
        final name = (v['name'] ?? '').toString().toLowerCase();
        final contact = (v['contact_person'] ?? '').toString().toLowerCase();
        final cat = (v['category'] ?? '').toString().toLowerCase();
        if (!name.contains(q) && !contact.contains(q) && !cat.contains(q)) return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        // Vendor Search & Filter bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF142238) : Colors.white,
            border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
          ),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _vendorSearchController,
                    style: const TextStyle(fontSize: 13),
                    onChanged: (v) => setState(() => _vendorSearchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Search vendors by name, supply type, contact...',
                      hintStyle: const TextStyle(fontSize: 12),
                      prefixIcon: const Icon(Icons.search, size: 18),
                      filled: true,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: _vendorCategoryFilter,
                underline: const SizedBox.shrink(),
                style: TextStyle(fontSize: 12, color: isDark ? Colors.white : Colors.black87),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All Categories')),
                  DropdownMenuItem(value: 'Cement & Concrete', child: Text('Cement & Concrete')),
                  DropdownMenuItem(value: 'Steel & Metals', child: Text('Steel & Metals')),
                  DropdownMenuItem(value: 'Sand & Aggregates', child: Text('Sand & Aggregates')),
                  DropdownMenuItem(value: 'Masonry', child: Text('Masonry')),
                  DropdownMenuItem(value: 'Finishing', child: Text('Finishing')),
                  DropdownMenuItem(value: 'Electrical Supplies', child: Text('Electrical Supplies')),
                  DropdownMenuItem(value: 'Plumbing & Sanitary', child: Text('Plumbing & Sanitary')),
                ],
                onChanged: (cat) {
                  if (cat != null) setState(() => _vendorCategoryFilter = cat);
                },
              ),
            ],
          ),
        ),

        // Vendor Cards List
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.storefront_outlined, size: 54, color: isDark ? Colors.white24 : Colors.black26),
                      const SizedBox(height: 12),
                      const Text('No vendors found', style: TextStyle(fontSize: 14)),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () async {
                          await apiClient.post('/materials/vendors/seed');
                          _fetchData();
                        },
                        child: const Text('Seed Standard Vendors (Marble, Cement, Steel, etc.)'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final v = filtered[i];
                    final name = v['name'] ?? 'Vendor';
                    final category = v['category'] ?? 'Supplies';
                    final phone = v['phone'] ?? '';
                    final contactPerson = v['contact_person'] ?? '';
                    final address = v['address'] ?? '';
                    final notes = v['notes'] ?? '';

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      elevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: AppTheme.primary.withValues(alpha: 0.15),
                                  child: Icon(Icons.storefront, color: AppTheme.primary, size: 22),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.accent.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          category,
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.accent),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // 1-Tap Action Buttons
                                if (phone.isNotEmpty) ...[
                                  IconButton.filledTonal(
                                    icon: const Icon(Icons.phone, size: 18, color: Colors.green),
                                    onPressed: () => _callPhone(phone),
                                    tooltip: 'Call $name ($phone)',
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton.filledTonal(
                                    icon: const Icon(Icons.chat, size: 18, color: Colors.teal),
                                    onPressed: () => _openWhatsApp(phone),
                                    tooltip: 'WhatsApp $name ($phone)',
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (contactPerson.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.person_pin, size: 14, color: AppTheme.textSecondary),
                                    const SizedBox(width: 6),
                                    Text('Contact: $contactPerson', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                                  ],
                                ),
                              ),
                            if (phone.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.phone_outlined, size: 14, color: AppTheme.textSecondary),
                                    const SizedBox(width: 6),
                                    Text(phone, style: const TextStyle(fontSize: 12)),
                                  ],
                                ),
                              ),
                            if (address.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Icon(Icons.location_on_outlined, size: 14, color: AppTheme.textSecondary),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text(address, style: const TextStyle(fontSize: 12))),
                                  ],
                                ),
                              ),
                            if (notes.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                notes,
                                style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: isDark ? Colors.white60 : Colors.black54),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final isSelected = _statusFilter == value;
    return ChoiceChip(
      selected: isSelected,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: -2),
      label: Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
      onSelected: (val) {
        if (val) setState(() => _statusFilter = value);
      },
    );
  }

  Widget _buildStatusPill(String status) {
    Color bg;
    Color fg;
    String text;

    switch (status) {
      case 'approved':
        bg = Colors.green.withValues(alpha: 0.15);
        fg = Colors.green;
        text = 'APPROVED';
        break;
      case 'ordered':
        bg = Colors.blue.withValues(alpha: 0.15);
        fg = Colors.blue;
        text = 'ORDERED';
        break;
      case 'delivered':
        bg = AppTheme.success.withValues(alpha: 0.15);
        fg = AppTheme.success;
        text = 'DELIVERED';
        break;
      case 'rejected':
        bg = Colors.red.withValues(alpha: 0.15);
        fg = Colors.red;
        text = 'REJECTED';
        break;
      default:
        bg = Colors.amber.withValues(alpha: 0.15);
        fg = Colors.amber.shade800;
        text = 'PENDING APPROVAL';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  Widget _buildOcrStatusBadge(dynamic ocrStatus) {
    final status = (ocrStatus ?? 'manual').toString().toLowerCase();
    Color bg;
    Color fg;
    String label;
    IconData icon;

    if (status == 'verified') {
      bg = Colors.green.withValues(alpha: 0.15);
      fg = Colors.green.shade700;
      label = '✓ PO MATCHED';
      icon = Icons.verified_outlined;
    } else if (status == 'mismatch_flagged') {
      bg = Colors.red.withValues(alpha: 0.15);
      fg = Colors.red.shade700;
      label = '⚠ RATE MISMATCH';
      icon = Icons.warning_amber_rounded;
    } else if (status == 'pending') {
      bg = Colors.blue.withValues(alpha: 0.15);
      fg = Colors.blue.shade700;
      label = '⏳ SCANNING';
      icon = Icons.hourglass_top_rounded;
    } else {
      bg = Colors.grey.withValues(alpha: 0.15);
      fg = Colors.grey.shade700;
      label = 'MANUAL';
      icon = Icons.edit_note;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: fg),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: fg),
          ),
        ],
      ),
    );
  }
}
