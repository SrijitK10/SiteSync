import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_client.dart';
import '../services/file_export.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import 'project_dashboard_screen.dart';

class SuperAdminDashboardScreen extends ConsumerStatefulWidget {
  const SuperAdminDashboardScreen({super.key});

  @override
  ConsumerState<SuperAdminDashboardScreen> createState() =>
      _SuperAdminDashboardScreenState();
}

class _SuperAdminDashboardScreenState
    extends ConsumerState<SuperAdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  bool _isLoading = true;
  String? _errorMessage;

  // Analytics & Control Tower data
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _projects = [];
  Map<String, dynamic> _globalInventoryOverview = {};

  // Material Catalog & Stocks data
  List<Map<String, dynamic>> _catalogSkus = [];
  List<Map<String, dynamic>> _siteStocks = [];
  String _catalogCategoryFilter = 'All';
  String _catalogSearchQuery = '';

  // Vendors data
  List<Map<String, dynamic>> _vendors = [];
  String _vendorCategoryFilter = 'All';
  String _vendorSearchQuery = '';

  // Orders data
  List<Map<String, dynamic>> _orders = [];
  String _orderStatusFilter = 'all';

  // Team & Admin data
  List<Map<String, dynamic>> _users = [];
  bool _hasAdminPin = false;

  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _fetchAllData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ────────────────────────────────────────────────────────────
  // DATA FETCHING & PARSING
  // ────────────────────────────────────────────────────────────

  Future<void> _fetchAllData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        apiClient.get('/dashboard/control-tower').catchError((_) => Response(requestOptions: RequestOptions(path: ''), data: null)),
        apiClient.get('/materials/inventory/global-overview').catchError((_) => Response(requestOptions: RequestOptions(path: ''), data: null)),
        apiClient.get('/materials/catalog').catchError((_) => Response(requestOptions: RequestOptions(path: ''), data: [])),
        apiClient.get('/materials/vendors').catchError((_) => Response(requestOptions: RequestOptions(path: ''), data: [])),
        apiClient.get('/materials/requests').catchError((_) => Response(requestOptions: RequestOptions(path: ''), data: [])),
        apiClient.get('/users').catchError((_) => Response(requestOptions: RequestOptions(path: ''), data: [])),
        apiClient.get('/users/me/has-admin-pin').catchError((_) => Response(requestOptions: RequestOptions(path: ''), data: {'has_pin': false})),
        apiClient.get('/materials/inventory').catchError((_) => Response(requestOptions: RequestOptions(path: ''), data: [])),
      ]);

      if (!mounted) return;

      // 1. Control Tower
      final ctData = _parseMap(results[0].data);
      if (ctData != null) {
        _summary = _parseMap(ctData['summary']) ?? {};
        _projects = _parseList(ctData['projects']);
      }

      // 2. Global Inventory Overview
      _globalInventoryOverview = _parseMap(results[1].data) ?? {};

      // 3. Catalog SKUs
      _catalogSkus = _parseList(results[2].data);

      // 4. Vendors
      _vendors = _parseList(results[3].data);

      // 5. Orders / Requisitions
      _orders = _parseList(results[4].data);

      // 6. Users
      _users = _parseList(results[5].data);

      // 7. Admin PIN
      final pinMap = _parseMap(results[6].data);
      _hasAdminPin = pinMap?['has_pin'] == true || pinMap?['hasPin'] == true;

      // 8. Site Stocks
      _siteStocks = _parseList(results[7].data);

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Map<String, dynamic>? _parseMap(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  List<Map<String, dynamic>> _parseList(dynamic raw) {
    if (raw == null) return [];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      } catch (_) {}
    }
    return [];
  }

  // ────────────────────────────────────────────────────────────
  // VENDOR ACTIONS (Call, WhatsApp, Share)
  // ────────────────────────────────────────────────────────────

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

  Future<void> _shareVendor(Map<String, dynamic> vendor) async {
    final name = vendor['name'] ?? 'Vendor';
    final category = vendor['category'] ?? 'Supplier';
    final phone = vendor['phone'] ?? '';
    final altPhone = vendor['alternate_phone'] ?? '';
    final contactPerson = vendor['contact_person'] ?? '';
    final address = vendor['address'] ?? '';

    final text = '🏗️ SiteSync Verified Supplier Contact:\n'
        '• Name: $name\n'
        '• Category: $category\n'
        '• Contact Person: ${contactPerson.isNotEmpty ? contactPerson : 'Office'}\n'
        '• Phone: $phone\n'
        '${altPhone.isNotEmpty ? '• Alternate Phone: $altPhone\n' : ''}'
        '${address.isNotEmpty ? '• Address: $address\n' : ''}'
        'Shared via SiteSync Enterprise Super-Admin';

    await Share.share(text, subject: 'Supplier Contact: $name');
  }

  // ────────────────────────────────────────────────────────────
  // WEEKLY EXECUTIVE REPORT EXCEL DOWNLOAD
  // ────────────────────────────────────────────────────────────

  Future<void> _downloadExecutiveReport() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 10),
            Text('Compiling Enterprise Weekly Report...', style: TextStyle(fontSize: 13)),
          ],
        ),
        duration: Duration(seconds: 4),
      ),
    );

    try {
      final response = await apiClient.get<List<int>>(
        '/reports/weekly-company-excel',
        options: Options(responseType: ResponseType.bytes),
      );

      if (response.data != null && response.data!.isNotEmpty) {
        final dateStr = DateFormat('yyyyMMdd').format(DateTime.now());
        final fileName = 'SiteSync_SuperAdmin_Report_$dateStr.xlsx';

        await exportFile(
          bytes: Uint8List.fromList(response.data!),
          fileName: fileName,
          shareText: 'SiteSync Super-Admin Portfolio & Materials Audit ($dateStr)',
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✓ $fileName exported successfully!'),
              backgroundColor: Colors.green.shade700,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to compile report: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  // ────────────────────────────────────────────────────────────
  // DIALOGS: ADD / EDIT MATERIAL SKU
  // ────────────────────────────────────────────────────────────

  void _showAddOrEditSkuDialog({Map<String, dynamic>? sku}) {
    final nameController = TextEditingController(text: sku?['name']?.toString() ?? '');
    final rateController = TextEditingController(
      text: sku?['standard_rate_inr']?.toString() ?? '',
    );
    final iconController = TextEditingController(text: sku?['icon']?.toString() ?? '📦');
    String selectedCategory = sku?['category']?.toString() ?? 'Civil';
    String selectedUnit = sku?['unit']?.toString() ?? 'bags';
    bool isActive = sku?['is_active'] ?? true;
    bool isSaving = false;

    final categories = [
      'Civil',
      'Steel',
      'Aggregates',
      'Plumbing',
      'Electrical',
      'Finishing',
      'Hardware',
      'Safety',
      'General',
    ];

    final units = [
      'bags',
      'MT',
      'kg',
      'nos',
      'bundles',
      'brass',
      'sq.ft',
      'litres',
      'drums',
      'trucks',
    ];

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              title: Row(
                children: [
                  Icon(
                    sku != null ? Icons.edit_note : Icons.add_circle_outline,
                    color: AppTheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sku != null ? 'Edit Material SKU' : 'New Material SKU',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Material Name *',
                        hintText: 'e.g. Ultratech PPC 53 Grade',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: categories.contains(selectedCategory) ? selectedCategory : categories.first,
                      style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodyMedium?.color),
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: categories
                          .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedCategory = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: units.contains(selectedUnit) ? selectedUnit : units.first,
                      style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodyMedium?.color),
                      decoration: const InputDecoration(
                        labelText: 'Default Unit',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: units
                          .map((u) => DropdownMenuItem(value: u, child: Text(u, style: const TextStyle(fontSize: 13))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedUnit = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: rateController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Standard Rate (₹) *',
                        hintText: 'e.g. 385',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        SizedBox(
                          width: 60,
                          child: TextField(
                            controller: iconController,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 18),
                            decoration: const InputDecoration(
                              labelText: 'Icon',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Active SKU', style: TextStyle(fontSize: 13)),
                            value: isActive,
                            onChanged: (val) => setDialogState(() => isActive = val),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel', style: TextStyle(fontSize: 13)),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final name = nameController.text.trim();
                          final rate = double.tryParse(rateController.text.trim()) ?? 0;

                          if (name.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please enter material name')),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          try {
                            if (sku != null) {
                              final id = sku['id'] ?? sku['_id'];
                              await apiClient.patch(
                                '/materials/catalog/$id',
                                data: {
                                  'name': name,
                                  'category': selectedCategory,
                                  'unit': selectedUnit,
                                  'standard_rate_inr': rate,
                                  'icon': iconController.text.trim(),
                                  'is_active': isActive,
                                },
                              );
                            } else {
                              await apiClient.post(
                                '/materials/catalog',
                                data: {
                                  'name': name,
                                  'category': selectedCategory,
                                  'unit': selectedUnit,
                                  'standard_rate_inr': rate,
                                  'icon': iconController.text.trim(),
                                },
                              );
                            }

                            if (!mounted) return;
                            Navigator.of(dialogCtx).pop();
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  sku != null
                                      ? '✓ Material "$name" updated'
                                      : '✓ Material "$name" registered in catalog',
                                ),
                                backgroundColor: Colors.green.shade700,
                              ),
                            );
                            _fetchAllData();
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text('Failed: $e')),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(sku != null ? 'Save' : 'Create', style: const TextStyle(fontSize: 13)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _deleteMaterialSku(Map<String, dynamic> sku) {
    final id = sku['id'] ?? sku['_id'];
    final name = sku['name'] ?? 'SKU';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Delete SKU: $name?', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: const Text(
          'Remove this SKU from the company catalog? Completed stock histories will be preserved.',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel', style: TextStyle(fontSize: 13))),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              try {
                await apiClient.delete('/materials/catalog/$id');
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('✓ Material "$name" deleted'),
                    backgroundColor: Colors.green.shade700,
                  ),
                );
                _fetchAllData();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Failed to delete SKU: $e')),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Delete SKU', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  void _showSkuStockBreakdown(Map<String, dynamic> sku) {
    final skuId = (sku['id'] ?? sku['_id'] ?? '').toString();
    final skuName = sku['name'] ?? 'Material';
    final unit = sku['unit'] ?? 'units';
    final standardRate = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    ).format(sku['standard_rate_inr'] ?? 0);

    final holdings = _siteStocks.where((s) {
      final sSkuId = (s['material_sku_id'] ?? '').toString();
      return sSkuId == skuId;
    }).toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(sku['icon'] ?? '📦', style: const TextStyle(fontSize: 24)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            skuName,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Valuation Rate: $standardRate / $unit',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Text(
                  'Multi-Site Holdings (${holdings.length} sites)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                if (holdings.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No physical stock stored across sites.\nAdjust inventory in project space to stock this item.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                      ),
                    ),
                  )
                else
                  ...holdings.map((h) {
                    final pName = h['project_name'] ?? h['project']?['name'] ?? 'Project Site';
                    final qty = h['current_qty'] ?? 0;
                    final threshold = h['low_stock_threshold'] ?? 10;
                    final isLow = qty <= threshold && qty > 0;
                    final isOut = qty <= 0;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: isOut
                            ? Colors.red.withValues(alpha: 0.08)
                            : isLow
                                ? Colors.amber.withValues(alpha: 0.08)
                                : Colors.green.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isOut
                              ? Colors.red.withValues(alpha: 0.3)
                              : isLow
                                  ? Colors.amber.withValues(alpha: 0.3)
                                  : Colors.green.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isOut
                                ? Icons.cancel_outlined
                                : isLow
                                    ? Icons.warning_amber_rounded
                                    : Icons.check_circle_outline,
                            size: 18,
                            color: isOut
                                ? Colors.red
                                : isLow
                                    ? Colors.orange
                                    : Colors.green,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(pName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                                Text(
                                  'Threshold: $threshold $unit',
                                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '$qty $unit',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: isOut
                                  ? Colors.red
                                  : isLow
                                      ? Colors.orange.shade800
                                      : Colors.green.shade800,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        );
      },
    );
  }

  // ────────────────────────────────────────────────────────────
  // DIALOGS: ADD / EDIT VENDOR
  // ────────────────────────────────────────────────────────────

  void _showAddOrEditVendorDialog({Map<String, dynamic>? vendor}) {
    final nameController = TextEditingController(text: vendor?['name']?.toString() ?? '');
    final phoneController = TextEditingController(text: vendor?['phone']?.toString() ?? '');
    final altPhoneController = TextEditingController(
      text: vendor?['alternate_phone']?.toString() ?? '',
    );
    final contactPersonController = TextEditingController(
      text: vendor?['contact_person']?.toString() ?? '',
    );
    final addressController = TextEditingController(text: vendor?['address']?.toString() ?? '');
    final notesController = TextEditingController(text: vendor?['notes']?.toString() ?? '');
    final gstinController = TextEditingController(text: vendor?['gstin']?.toString() ?? '');
    String selectedCategory = vendor?['category']?.toString() ?? 'Cement';
    bool isSaving = false;

    final categories = [
      'Cement',
      'Steel',
      'Aggregates',
      'Bricks & Blocks',
      'Plumbing',
      'Electrical',
      'Paints & Finishing',
      'Hardware & Tools',
      'Safety Equipment',
      'RMC Ready Mix',
      'General Supplier',
    ];

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              title: Row(
                children: [
                  Icon(
                    vendor != null ? Icons.edit_note : Icons.person_add_alt_1,
                    color: AppTheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      vendor != null ? 'Edit Vendor' : 'New Vendor',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Vendor Name *',
                        hintText: 'e.g. Maa Tara Building Materials',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: categories.contains(selectedCategory) ? selectedCategory : categories.first,
                      style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodyMedium?.color),
                      decoration: const InputDecoration(
                        labelText: 'Primary Category',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: categories
                          .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedCategory = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Phone Number *',
                        hintText: '9876543210',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: altPhoneController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Alternate Phone (Optional)',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: contactPersonController,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Contact Person',
                        hintText: 'e.g. Ramesh Kumar',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: addressController,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Store / Yard Address',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: gstinController,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'GSTIN (Optional)',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesController,
                      maxLines: 2,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Payment Terms / Notes',
                        hintText: 'e.g. 15-day credit, Free delivery on >100 bags',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel', style: TextStyle(fontSize: 13)),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final name = nameController.text.trim();
                          final phone = phoneController.text.trim();

                          if (name.isEmpty || phone.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter vendor name and phone number'),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          try {
                            final payload = {
                              'name': name,
                              'category': selectedCategory,
                              'phone': phone,
                              if (altPhoneController.text.trim().isNotEmpty)
                                'alternate_phone': altPhoneController.text.trim(),
                              if (contactPersonController.text.trim().isNotEmpty)
                                'contact_person': contactPersonController.text.trim(),
                              if (addressController.text.trim().isNotEmpty)
                                'address': addressController.text.trim(),
                              if (gstinController.text.trim().isNotEmpty)
                                'gstin': gstinController.text.trim(),
                              if (notesController.text.trim().isNotEmpty)
                                'notes': notesController.text.trim(),
                            };

                            if (vendor != null) {
                              final id = vendor['id'] ?? vendor['_id'];
                              await apiClient.patch('/materials/vendors/$id', data: payload);
                            } else {
                              await apiClient.post('/materials/vendors', data: payload);
                            }

                            if (!mounted) return;
                            Navigator.of(dialogCtx).pop();
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  vendor != null
                                      ? '✓ Vendor "$name" updated'
                                      : '✓ Vendor "$name" registered in directory',
                                ),
                                backgroundColor: Colors.green.shade700,
                              ),
                            );
                            _fetchAllData();
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text('Failed: $e')),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(vendor != null ? 'Save' : 'Register', style: const TextStyle(fontSize: 13)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _deleteVendor(Map<String, dynamic> vendor) {
    final id = vendor['id'] ?? vendor['_id'];
    final name = vendor['name'] ?? 'Vendor';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Delete Vendor: $name?', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: const Text(
          'Remove this vendor from directory? Historical purchase orders will keep their details.',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel', style: TextStyle(fontSize: 13))),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              try {
                await apiClient.delete('/materials/vendors/$id');
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('✓ Vendor "$name" removed'),
                    backgroundColor: Colors.green.shade700,
                  ),
                );
                _fetchAllData();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Failed to delete vendor: $e')),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Delete Vendor', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  // ────────────────────────────────────────────────────────────
  // DIALOGS: TEAM USER GOVERNANCE
  // ────────────────────────────────────────────────────────────

  void _showAddTeammateDialog() {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final phoneController = TextEditingController();
    String selectedRole = 'site_manager';
    bool isSaving = false;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              title: Row(
                children: [
                  Icon(Icons.person_add_alt, color: AppTheme.primary, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Pre-register Staff', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16), overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Full Name *',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Phone (for OTP Login) *',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Email Address (Optional)',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodyMedium?.color),
                      decoration: const InputDecoration(
                        labelText: 'Role',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'super_admin', child: Text('👑 Super Admin', style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(value: 'admin', child: Text('🛡️ Admin', style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(value: 'site_manager', child: Text('🏗️ Site Manager', style: TextStyle(fontSize: 13))),
                        DropdownMenuItem(value: 'viewer', child: Text('👁️ Viewer', style: TextStyle(fontSize: 13))),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedRole = v);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel', style: TextStyle(fontSize: 13)),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final name = nameController.text.trim();
                          final phone = phoneController.text.trim();
                          final email = emailController.text.trim();

                          if (name.isEmpty || (phone.isEmpty && email.isEmpty)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter name and phone or email'),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          try {
                            await apiClient.post(
                              '/users',
                              data: {
                                'name': name,
                                if (phone.isNotEmpty) 'phone': phone,
                                if (email.isNotEmpty) 'email': email,
                                'role': selectedRole,
                              },
                            );

                            if (!mounted) return;
                            Navigator.of(dialogCtx).pop();
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text('✓ Teammate "$name" registered as $selectedRole'),
                                backgroundColor: Colors.green.shade700,
                              ),
                            );
                            _fetchAllData();
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text('Failed: $e')),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Add Staff', style: TextStyle(fontSize: 13)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showChangeRoleDialog(Map<String, dynamic> user) {
    final id = user['id'] ?? user['_id'];
    final name = user['name'] ?? 'Teammate';
    String currentRole = user['role']?.toString() ?? 'site_manager';
    String selectedRole = currentRole;
    bool isSaving = false;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              title: Text('Change Role: $name', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Update enterprise permissions for $name.',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    value: selectedRole,
                    style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodyMedium?.color),
                    decoration: const InputDecoration(
                      labelText: 'Assigned Role',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'super_admin', child: Text('👑 Super Admin', style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: 'admin', child: Text('🛡️ Admin', style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: 'site_manager', child: Text('🏗️ Site Manager', style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: 'viewer', child: Text('👁️ Viewer', style: TextStyle(fontSize: 13))),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedRole = v);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel', style: TextStyle(fontSize: 13)),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          setDialogState(() => isSaving = true);
                          try {
                            await apiClient.patch('/users/$id', data: {'role': selectedRole});
                            if (!mounted) return;
                            Navigator.of(dialogCtx).pop();
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text('✓ Role updated to $selectedRole for $name'),
                                backgroundColor: Colors.green.shade700,
                              ),
                            );
                            _fetchAllData();
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text('Failed: $e')),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Update Role', style: TextStyle(fontSize: 13)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _deleteUser(Map<String, dynamic> user) {
    final id = user['id'] ?? user['_id'];
    final name = user['name'] ?? 'Teammate';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Remove: $name?', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: const Text(
          'Revoke system credentials for this teammate? This can only be executed by a Super-Admin.',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel', style: TextStyle(fontSize: 13))),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              try {
                await apiClient.delete('/users/$id');
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('✓ Teammate "$name" removed'),
                    backgroundColor: Colors.green.shade700,
                  ),
                );
                _fetchAllData();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Failed to delete user: $e')),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Remove User', style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  void _showSetAdminPinDialog() {
    final pinController = TextEditingController();
    bool isSaving = false;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              title: Row(
                children: [
                  Icon(Icons.lock_outline, color: AppTheme.primary, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Super-Admin PIN', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16), overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Set a 4-digit security PIN to gate critical operations such as deleting projects or resetting company rates.',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: pinController,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    obscureText: true,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(
                      hintText: '••••',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancel', style: TextStyle(fontSize: 13)),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final pin = pinController.text.trim();
                          if (pin.length != 4) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('PIN must be exactly 4 digits')),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          try {
                            await apiClient.post('/users/me/admin-pin', data: {'pin': pin});
                            if (!mounted) return;
                            Navigator.of(dialogCtx).pop();
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: const Text('✓ Admin PIN set successfully'),
                                backgroundColor: Colors.green.shade700,
                              ),
                            );
                            _fetchAllData();
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text('Failed: $e')),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Save PIN', style: TextStyle(fontSize: 13)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ────────────────────────────────────────────────────────────
  // ORDER ACTIONS (Approve, Reject, Ordered, Share PO)
  // ────────────────────────────────────────────────────────────

  Future<void> _updateOrderStatus(String orderId, String newStatus) async {
    try {
      await apiClient.patch('/materials/requests/$orderId/status', data: {'status': newStatus});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✓ Order status updated to $newStatus'),
          backgroundColor: Colors.green.shade700,
        ),
      );
      _fetchAllData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update status: $e')),
      );
    }
  }

  // ────────────────────────────────────────────────────────────
  // BUILD METHOD
  // ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    AppTheme.syncWithContext(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.amber.shade700,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield, color: Colors.white, size: 13),
                  SizedBox(width: 4),
                  Text(
                    'SUPER ADMIN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Governance',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.surface,
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download_outlined, size: 20),
            tooltip: 'Export Weekly Report',
            onPressed: _downloadExecutiveReport,
          ),
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: 'Refresh',
            onPressed: _fetchAllData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: AppTheme.primary,
          labelColor: AppTheme.primary,
          unselectedLabelColor: AppTheme.textSecondary,
          labelPadding: const EdgeInsets.symmetric(horizontal: 12),
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
          tabs: const [
            Tab(icon: Icon(Icons.analytics_outlined, size: 19), text: 'Analytics'),
            Tab(icon: Icon(Icons.inventory_2_outlined, size: 19), text: 'Materials'),
            Tab(icon: Icon(Icons.local_shipping_outlined, size: 19), text: 'Vendors'),
            Tab(icon: Icon(Icons.receipt_long_outlined, size: 19), text: 'Orders'),
            Tab(icon: Icon(Icons.admin_panel_settings_outlined, size: 19), text: 'Team'),
          ],
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error_outline, color: Colors.red, size: 44),
                          const SizedBox(height: 14),
                          Text(
                            'Error loading governance console:\n$_errorMessage',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton(onPressed: _fetchAllData, child: const Text('Retry')),
                        ],
                      ),
                    ),
                  )
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _buildAnalyticsTab(isDark),
                      _buildMaterialsTab(isDark),
                      _buildVendorsTab(isDark),
                      _buildOrdersTab(isDark),
                      _buildTeamTab(isDark),
                    ],
                  ),
      ),
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 0: ANALYTICS & PROJECT COMPLETION
  // ────────────────────────────────────────────────────────────

  Widget _buildAnalyticsTab(bool isDark) {
    final totalValuation = _globalInventoryOverview['total_valuation_inr'] ?? 0;
    final totalSkus = _globalInventoryOverview['total_catalog_skus'] ?? _catalogSkus.length;
    final criticalCount = (_globalInventoryOverview['critical_low_stock_count'] ?? 0) +
        (_globalInventoryOverview['out_of_stock_count'] ?? 0);
    final pendingOrders = _globalInventoryOverview['pending_orders_count'] ?? 0;
    final avgCompletion = _summary['avg_completion_pct'] ?? 0;
    final activeProjects = _summary['active_projects'] ?? _projects.length;
    final workersToday = _summary['today_workers_count'] ?? 0;

    return RefreshIndicator(
      onRefresh: _fetchAllData,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            children: [
              // KPI Grid scaled cleanly for mobile & desktop
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final isWide = width >= 700;
                  final isTablet = width >= 480 && width < 700;
                  final crossAxisCount = isWide ? 4 : (isTablet ? 3 : 2);
                  final aspectRatio = isWide ? 2.3 : (width < 360 ? 1.25 : 1.35);

                  return GridView.count(
                    crossAxisCount: crossAxisCount,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: aspectRatio,
                    children: [
                      _buildKpiCard(
                        title: 'Active Sites',
                        value: '$activeProjects',
                        subtitle: 'Portfolio Projects',
                        icon: Icons.apartment,
                        color: Colors.blue.shade700,
                      ),
                      _buildKpiCard(
                        title: 'Avg Progress',
                        value: '$avgCompletion%',
                        subtitle: 'Portfolio Progress',
                        icon: Icons.trending_up,
                        color: Colors.teal.shade700,
                      ),
                      _buildKpiCard(
                        title: 'Stock Value',
                        value: _currencyFormat.format(totalValuation),
                        subtitle: '$totalSkus SKUs managed',
                        icon: Icons.account_balance_wallet,
                        color: Colors.indigo.shade700,
                      ),
                      _buildKpiCard(
                        title: 'Critical Stock',
                        value: '$criticalCount',
                        subtitle: 'Depleted / Red items',
                        icon: Icons.warning_amber_rounded,
                        color: criticalCount > 0 ? Colors.red.shade700 : Colors.green.shade700,
                      ),
                      _buildKpiCard(
                        title: 'Pending Orders',
                        value: '$pendingOrders',
                        subtitle: 'Awaiting PO approval',
                        icon: Icons.receipt_long,
                        color: pendingOrders > 0 ? Colors.orange.shade800 : Colors.grey.shade700,
                      ),
                      _buildKpiCard(
                        title: 'Workers Today',
                        value: '$workersToday',
                        subtitle: 'Active labor on site',
                        icon: Icons.groups,
                        color: Colors.purple.shade700,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),

              // Project Completion Status Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bar_chart, color: AppTheme.primary, size: 20),
                      const SizedBox(width: 6),
                      const Text(
                        'Project Completion Status',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  Text(
                    '${_projects.length} sites',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (_projects.isEmpty)
                AppCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No active project sites available.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                      ),
                    ),
                  ),
                )
              else
                ..._projects.map((project) => _buildProjectCompletionCard(project)),

              const SizedBox(height: 20),

              // Category Stock Valuation Distribution
              _buildCategoryValuationBreakdown(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 14),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
          Text(
            subtitle,
            style: TextStyle(fontSize: 10, color: AppTheme.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildProjectCompletionCard(Map<String, dynamic> project) {
    final pName = project['project_name'] ?? project['name'] ?? 'Site Project';
    final location = project['location'] ?? 'West Bengal';
    final completionPct = (project['completion_pct'] ?? 0) as num;
    final completedTasks = project['completed_tasks'] ?? 0;
    final totalTasks = project['total_tasks'] ?? 0;
    final healthStatus = (project['health_status'] ?? 'HEALTHY').toString().toUpperCase();
    final overdueCount = project['overdue_tasks'] ?? 0;
    final blockerCount = project['open_blockers'] ?? 0;
    final workersCount = project['workers_today'] ?? 0;

    Color healthColor = Colors.green;
    if (healthStatus == 'CRITICAL') {
      healthColor = Colors.red;
    } else if (healthStatus == 'AT RISK' || healthStatus == 'AT_RISK') {
      healthColor = Colors.amber.shade800;
    }

    return AppCard(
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
                    Text(
                      pName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.place_outlined, size: 12, color: AppTheme.textSecondary),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            location,
                            style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: healthColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: healthColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: healthColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      healthStatus,
                      style: TextStyle(
                        color: healthColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Completion Progress Bar with responsive labels
          Row(
            children: [
              Text(
                'Progress: $completionPct%',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
              ),
              const Spacer(),
              Text(
                '$completedTasks / $totalTasks tasks',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: totalTasks > 0 ? (completedTasks / totalTasks).clamp(0.0, 1.0) : 0.0,
              minHeight: 6,
              backgroundColor: Colors.grey.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation<Color>(
                completionPct >= 80
                    ? Colors.green
                    : completionPct >= 40
                        ? Colors.blue
                        : Colors.orange,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Badges strip & Open Site button - all inside Wrap so it NEVER overflows
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (overdueCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '🚨 $overdueCount Overdue',
                    style: TextStyle(color: Colors.red.shade800, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              if (blockerCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '⚠️ $blockerCount Blockers',
                    style: TextStyle(color: Colors.orange.shade900, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  '👷 $workersCount Workers',
                  style: TextStyle(color: Colors.blue.shade900, fontSize: 10),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  final pId = (project['project_id'] ?? project['id'] ?? '').toString();
                  if (pId.isEmpty) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ProjectDashboardScreen(
                        projectId: pId,
                        projectName: project['project_name'] ?? project['name'],
                        projectLocation: project['location'],
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.arrow_forward, size: 14),
                label: const Text('Open Site', style: TextStyle(fontSize: 11)),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryValuationBreakdown() {
    final breakdown = _globalInventoryOverview['category_breakdown'] as Map? ?? {};
    if (breakdown.isEmpty) return const SizedBox.shrink();

    final totalValuation = (_globalInventoryOverview['total_valuation_inr'] ?? 1) as num;

    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pie_chart_outline, color: AppTheme.primary, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Material Valuation by Category',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...breakdown.entries.map((e) {
            final catName = e.key.toString();
            final data = e.value as Map? ?? {};
            final val = (data['valuation'] ?? 0) as num;
            final count = data['count'] ?? 0;
            final share = totalValuation > 0 ? (val / totalValuation).clamp(0.0, 1.0) : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$catName ($count items)',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_currencyFormat.format(val)} (${(share * 100).toStringAsFixed(1)}%)',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: share,
                      minHeight: 5,
                      backgroundColor: Colors.grey.withValues(alpha: 0.15),
                      valueColor: AlwaysStoppedAnimation<Color>(AppTheme.primary),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 1: MATERIALS & STOCK GOVERNANCE
  // ────────────────────────────────────────────────────────────

  Widget _buildMaterialsTab(bool isDark) {
    final filtered = _catalogSkus.where((sku) {
      final name = (sku['name'] ?? '').toString().toLowerCase();
      final cat = (sku['category'] ?? '').toString();

      final matchesQuery = _catalogSearchQuery.isEmpty || name.contains(_catalogSearchQuery.toLowerCase());
      final matchesCat = _catalogCategoryFilter == 'All' || cat == _catalogCategoryFilter;
      return matchesQuery && matchesCat;
    }).toList();

    final categories = ['All', 'Civil', 'Steel', 'Aggregates', 'Plumbing', 'Electrical', 'Finishing', 'Hardware', 'Safety'];

    return RefreshIndicator(
      onRefresh: _fetchAllData,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            children: [
              // Header Bar with Actions
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Materials Catalog',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${_catalogSkus.length} standard items',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _showAddOrEditSkuDialog(),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add SKU', style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Search Box
              TextField(
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search material name or spec...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  filled: true,
                  fillColor: AppTheme.surface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (q) => setState(() => _catalogSearchQuery = q),
              ),
              const SizedBox(height: 8),

              // Category Pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: categories.map((cat) {
                    final isSelected = _catalogCategoryFilter == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(cat, style: TextStyle(fontSize: 11, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                        selected: isSelected,
                        onSelected: (val) => setState(() => _catalogCategoryFilter = cat),
                        selectedColor: AppTheme.primary.withValues(alpha: 0.15),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        labelStyle: TextStyle(
                          color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),

              // Seed Catalog shortcut if catalog is small
              if (_catalogSkus.length < 5)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome, color: Colors.amber, size: 18),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Seed standard construction SKUs (Cement, TMT Steel, Sand, Bricks)?',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          try {
                            await apiClient.post('/materials/catalog/seed');
                            _fetchAllData();
                          } catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                          }
                        },
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        child: const Text('Seed SKUs', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),

              // SKU Cards
              if (filtered.isEmpty)
                AppCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(Icons.search_off, size: 36, color: Colors.grey),
                          const SizedBox(height: 6),
                          Text('No material SKUs match your search', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                )
              else
                ...filtered.map((sku) => _buildMaterialSkuCard(sku)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMaterialSkuCard(Map<String, dynamic> sku) {
    final name = sku['name'] ?? 'Unnamed SKU';
    final category = sku['category'] ?? 'General';
    final unit = sku['unit'] ?? 'units';
    final rate = (sku['standard_rate_inr'] ?? 0) as num;
    final icon = sku['icon'] ?? '📦';
    final isActive = sku['is_active'] ?? true;
    final skuId = (sku['id'] ?? sku['_id'] ?? '').toString();

    num totalQtyAcrossSites = 0;
    int sitesWithStock = 0;
    for (final s in _siteStocks) {
      if ((s['material_sku_id'] ?? '').toString() == skuId) {
        final q = (s['current_qty'] ?? 0) as num;
        totalQtyAcrossSites += q;
        if (q > 0) sitesWithStock++;
      }
    }

    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(icon, style: const TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            category,
                            style: TextStyle(color: Colors.blue.shade800, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            unit,
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                          ),
                        ),
                        if (!isActive)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'Archived',
                              style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _currencyFormat.format(rate),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                  Text('per $unit', style: TextStyle(color: AppTheme.textSecondary, fontSize: 10)),
                ],
              ),
            ],
          ),
          const Divider(height: 16),
          // Stock holding badge and action buttons wrapped flexibly
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              InkWell(
                onTap: () => _showSkuStockBreakdown(sku),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        totalQtyAcrossSites > 0 ? Icons.check_circle : Icons.warning_amber_rounded,
                        size: 14,
                        color: totalQtyAcrossSites > 0 ? Colors.green : Colors.orange,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$totalQtyAcrossSites $unit across $sitesWithStock sites',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: totalQtyAcrossSites > 0 ? Colors.green.shade800 : Colors.orange.shade800,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.chevron_right, size: 14, color: AppTheme.textSecondary),
                    ],
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    tooltip: 'Edit SKU',
                    onPressed: () => _showAddOrEditSkuDialog(sku: sku),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    tooltip: 'Delete SKU',
                    onPressed: () => _deleteMaterialSku(sku),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 2: VENDORS DIRECTORY
  // ────────────────────────────────────────────────────────────

  Widget _buildVendorsTab(bool isDark) {
    final filtered = _vendors.where((v) {
      final name = (v['name'] ?? '').toString().toLowerCase();
      final cat = (v['category'] ?? '').toString();
      final person = (v['contact_person'] ?? '').toString().toLowerCase();

      final matchesQuery = _vendorSearchQuery.isEmpty ||
          name.contains(_vendorSearchQuery.toLowerCase()) ||
          person.contains(_vendorSearchQuery.toLowerCase());
      final matchesCat = _vendorCategoryFilter == 'All' || cat == _vendorCategoryFilter;
      return matchesQuery && matchesCat;
    }).toList();

    final categories = ['All', 'Cement', 'Steel', 'Aggregates', 'Plumbing', 'Electrical', 'Hardware & Tools', 'General Supplier'];

    return RefreshIndicator(
      onRefresh: _fetchAllData,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Verified Vendors',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${_vendors.length} registered suppliers',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _showAddOrEditVendorDialog(),
                    icon: const Icon(Icons.person_add, size: 16),
                    label: const Text('Add Vendor', style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Search Box
              TextField(
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search vendor name or contact...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  filled: true,
                  fillColor: AppTheme.surface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (q) => setState(() => _vendorSearchQuery = q),
              ),
              const SizedBox(height: 8),

              // Category Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: categories.map((cat) {
                    final isSelected = _vendorCategoryFilter == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(cat, style: TextStyle(fontSize: 11, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                        selected: isSelected,
                        onSelected: (val) => setState(() => _vendorCategoryFilter = cat),
                        selectedColor: AppTheme.primary.withValues(alpha: 0.15),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        labelStyle: TextStyle(
                          color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),

              // Seed Vendors if empty
              if (_vendors.length < 3)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.local_shipping, color: Colors.blue, size: 18),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Seed standard West Bengal supplier contacts?',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          try {
                            await apiClient.post('/materials/vendors/seed');
                            _fetchAllData();
                          } catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                          }
                        },
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        child: const Text('Seed Vendors', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),

              if (filtered.isEmpty)
                AppCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(Icons.person_off_outlined, size: 36, color: Colors.grey),
                          const SizedBox(height: 6),
                          Text('No vendors match your search', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                )
              else
                ...filtered.map((vendor) => _buildVendorCard(vendor)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVendorCard(Map<String, dynamic> vendor) {
    final name = vendor['name'] ?? 'Vendor Firm';
    final category = vendor['category'] ?? 'Supplier';
    final phone = vendor['phone'] ?? '';
    final altPhone = vendor['alternate_phone'] ?? '';
    final contactPerson = vendor['contact_person'] ?? '';
    final address = vendor['address'] ?? '';
    final notes = vendor['notes'] ?? '';

    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.storefront, color: Colors.teal, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: Colors.teal.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        category,
                        style: TextStyle(color: Colors.teal.shade800, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    tooltip: 'Edit Vendor',
                    onPressed: () => _showAddOrEditVendorDialog(vendor: vendor),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    tooltip: 'Delete Vendor',
                    onPressed: () => _deleteVendor(vendor),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Contact Details
          if (contactPerson.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.person_outline, size: 13, color: AppTheme.textSecondary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Contact: $contactPerson',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

          if (phone.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.phone_outlined, size: 13, color: AppTheme.textSecondary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      phone + (altPhone.isNotEmpty ? ' • Alt: $altPhone' : ''),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

          if (address.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.place_outlined, size: 13, color: AppTheme.textSecondary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      address,
                      style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '📝 $notes',
                  style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),

          const Divider(height: 12),

          // Quick Action Bar: Call, WhatsApp, Share wrapped gracefully
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceAround,
            children: [
              OutlinedButton.icon(
                onPressed: phone.isNotEmpty ? () => _callPhone(phone) : null,
                icon: const Icon(Icons.call, size: 14, color: Colors.green),
                label: const Text('Call', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.green.shade800,
                  side: BorderSide(color: Colors.green.withValues(alpha: 0.3)),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
              ),
              OutlinedButton.icon(
                onPressed: phone.isNotEmpty ? () => _openWhatsApp(phone) : null,
                icon: const Icon(Icons.chat, size: 14, color: Colors.teal),
                label: const Text('WhatsApp', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.teal.shade800,
                  side: BorderSide(color: Colors.teal.withValues(alpha: 0.3)),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
              ),
              IconButton(
                onPressed: () => _shareVendor(vendor),
                icon: const Icon(Icons.share_outlined, size: 16),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                tooltip: 'Share Contact Card',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 3: ORDERS & REQUISITIONS OVERSIGHT
  // ────────────────────────────────────────────────────────────

  Widget _buildOrdersTab(bool isDark) {
    final filtered = _orders.where((o) {
      final status = (o['status'] ?? 'pending').toString().toLowerCase();
      return _orderStatusFilter == 'all' || status == _orderStatusFilter;
    }).toList();

    return RefreshIndicator(
      onRefresh: _fetchAllData,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Requisitions & Orders',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${_orders.length} total across sites',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Status Filter Tabs
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildOrderStatusChip('all', 'All (${_orders.length})'),
                    _buildOrderStatusChip(
                      'pending',
                      'Pending (${_orders.where((o) => o['status'] == 'pending').length})',
                      highlightColor: Colors.orange,
                    ),
                    _buildOrderStatusChip('approved', 'Approved / PO'),
                    _buildOrderStatusChip('ordered', 'Ordered'),
                    _buildOrderStatusChip('delivered', 'Delivered'),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              if (filtered.isEmpty)
                AppCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(Icons.receipt_outlined, size: 36, color: Colors.grey),
                          const SizedBox(height: 6),
                          Text('No orders in category "$_orderStatusFilter"', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                )
              else
                ...filtered.map((order) => _buildOrderCard(order)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOrderStatusChip(String value, String label, {Color? highlightColor}) {
    final isSelected = _orderStatusFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: TextStyle(fontSize: 11, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
        selected: isSelected,
        onSelected: (val) => setState(() => _orderStatusFilter = value),
        selectedColor: (highlightColor ?? AppTheme.primary).withValues(alpha: 0.15),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        labelStyle: TextStyle(
          color: isSelected ? (highlightColor ?? AppTheme.primary) : AppTheme.textSecondary,
        ),
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    final id = order['id'] ?? order['_id'] ?? '';
    final matName = order['material_name'] ?? order['material']?['name'] ?? 'Material Request';
    final qty = order['quantity'] ?? 0;
    final unit = order['unit'] ?? 'units';
    final pName = order['project_name'] ?? order['project']?['name'] ?? 'Site Project';
    final status = (order['status'] ?? 'pending').toString().toLowerCase();
    final poNumber = order['po_number'] ?? '';
    final requestedBy = order['requested_by_name'] ?? order['requestedBy']?['name'] ?? 'Site Team';
    final taskTitle = order['task_title'] ?? order['task']?['title'] ?? '';

    Color statusColor = Colors.orange;
    if (status == 'approved') statusColor = Colors.blue;
    if (status == 'ordered') statusColor = Colors.purple;
    if (status == 'delivered') statusColor = Colors.green;
    if (status == 'rejected') statusColor = Colors.red;

    return AppCard(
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
                    Text(
                      matName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.business_outlined, size: 12, color: AppTheme.textSecondary),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            pName + (taskTitle.isNotEmpty ? ' • $taskTitle' : ''),
                            style: TextStyle(fontSize: 11, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Qty: $qty $unit',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              if (poNumber.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'PO: $poNumber',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            'Requested by $requestedBy',
            style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),

          const Divider(height: 14),

          // Actions wrapped
          if (status == 'pending')
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              runSpacing: 4,
              children: [
                OutlinedButton(
                  onPressed: () => _updateOrderStatus(id, 'rejected'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  ),
                  child: const Text('Reject', style: TextStyle(fontSize: 11)),
                ),
                ElevatedButton.icon(
                  onPressed: () => _updateOrderStatus(id, 'approved'),
                  icon: const Icon(Icons.check, size: 14),
                  label: const Text('Approve & PO', style: TextStyle(fontSize: 11)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  ),
                ),
              ],
            )
          else if (status == 'approved')
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _updateOrderStatus(id, 'ordered'),
                  icon: const Icon(Icons.local_shipping_outlined, size: 14),
                  label: const Text('Mark Ordered', style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.share_outlined, size: 16),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(4),
                  tooltip: 'Share PO',
                  onPressed: () {
                    Share.share(
                      '📋 Purchase Order $poNumber\nMaterial: $matName ($qty $unit)\nSite: $pName\nApproved by Executive Super-Admin',
                      subject: 'Purchase Order $poNumber',
                    );
                  },
                ),
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Order $status',
                  style: TextStyle(fontSize: 11, color: statusColor, fontWeight: FontWeight.w600),
                ),
                if (poNumber.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.share_outlined, size: 16),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.all(4),
                    tooltip: 'Share PO',
                    onPressed: () {
                      Share.share(
                        '📋 Purchase Order $poNumber\nMaterial: $matName ($qty $unit)\nSite: $pName\nStatus: ${status.toUpperCase()}',
                        subject: 'Purchase Order $poNumber',
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  // ────────────────────────────────────────────────────────────
  // TAB 4: TEAM & ADMIN ACTIVITIES
  // ────────────────────────────────────────────────────────────

  Widget _buildTeamTab(bool isDark) {
    return RefreshIndicator(
      onRefresh: _fetchAllData,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            children: [
              // Security & PIN Governance Banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppTheme.primary,
                      AppTheme.primary.withValues(alpha: 0.85),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.security, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Admin PIN Security Gate',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          Text(
                            _hasAdminPin ? 'Protected by 4-digit security PIN' : 'Security PIN not set yet',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _showSetAdminPinDialog,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.primary,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      ),
                      child: Text(_hasAdminPin ? 'Update PIN' : 'Set PIN', style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Team Management Header
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Team Governance',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${_users.length} members with credentials',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _showAddTeammateDialog,
                    icon: const Icon(Icons.person_add_alt, size: 16),
                    label: const Text('Add Staff', style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Teammate Cards
              if (_users.isEmpty)
                AppCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text('No team members found', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                    ),
                  ),
                )
              else
                ..._users.map((user) => _buildTeammateCard(user)),

              const SizedBox(height: 18),

              // Roles Reference Guide
              _buildRoleMatrixGuide(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTeammateCard(Map<String, dynamic> user) {
    final name = user['name'] ?? 'Teammate';
    final role = (user['role'] ?? 'site_manager').toString();
    final phone = user['phone'] ?? '';
    final email = user['email'] ?? '';

    Color roleColor = Colors.blue;
    String roleBadge = 'SITE MANAGER';
    if (role == 'super_admin') {
      roleColor = Colors.amber.shade800;
      roleBadge = 'SUPER ADMIN';
    } else if (role == 'admin') {
      roleColor = Colors.purple;
      roleBadge = 'ADMIN';
    } else if (role == 'viewer') {
      roleColor = Colors.grey;
      roleBadge = 'VIEWER';
    }

    return AppCard(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: roleColor.withValues(alpha: 0.15),
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : 'U',
              style: TextStyle(color: roleColor, fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: roleColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        roleBadge,
                        style: TextStyle(color: roleColor, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  phone.isNotEmpty ? phone : (email.isNotEmpty ? email : 'No contact on file'),
                  style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, size: 18),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            onSelected: (val) {
              if (val == 'role') {
                _showChangeRoleDialog(user);
              } else if (val == 'delete') {
                _deleteUser(user);
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'role',
                child: Row(
                  children: [
                    Icon(Icons.badge_outlined, size: 16),
                    SizedBox(width: 8),
                    Text('Change Role', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, color: Colors.red, size: 16),
                    SizedBox(width: 8),
                    Text('Remove Teammate', style: TextStyle(color: Colors.red, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoleMatrixGuide() {
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: AppTheme.primary, size: 18),
              const SizedBox(width: 6),
              const Text('Enterprise Role Matrix', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          ),
          const SizedBox(height: 10),
          _buildRoleRow('👑 Super Admin', 'Full company governance, catalog SKU creation/deletion, vendor configuration, role promotion, project archive.'),
          _buildRoleRow('🛡️ Admin', 'Portfolio Control Tower, order approval, invoice reconciliation, contractor attendance oversight.'),
          _buildRoleRow('🏗️ Site Manager', 'Daily task check-offs, field photo uploads, delivery gate receipts, site inventory adjustments.'),
          _buildRoleRow('👁️ Viewer', 'Read-only access to progress tracking, milestone timeline, and project gallery.'),
        ],
      ),
    );
  }

  Widget _buildRoleRow(String role, String desc) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(role, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(desc, style: TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
          ),
        ],
      ),
    );
  }
}
