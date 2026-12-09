import 'dart:async';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/file_export.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/projects_provider.dart';
import '../state/users_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/assignee_selector.dart';
import '../widgets/materials/material_sheets.dart' show kMaterialUnits;
import '../widgets/visual_material_chip_grid.dart' show kMaterialCategories;
import 'order_detail_screen.dart';

/// Unified Admin Console consolidating team access, central material catalog,
/// company vendors, and cross-site orders/reports without duplicate KPI walls.
class AdminConsoleScreen extends ConsumerStatefulWidget {
  final int initialTab;

  const AdminConsoleScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends ConsumerState<AdminConsoleScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _catalogSearchController =
      TextEditingController();
  final TextEditingController _vendorSearchController = TextEditingController();

  bool _isLoading = true;
  bool _isExportingReport = false;
  String? _loadError;

  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _catalogSkus = [];
  List<Map<String, dynamic>> _vendors = [];
  List<Map<String, dynamic>> _orders = [];

  String _catalogCategory = 'All';
  String _catalogQuery = '';
  String _vendorCategory = 'All';
  String _vendorQuery = '';
  String _orderStatusFilter = 'all';

  final NumberFormat _currency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 3),
    );
    _fetchAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _catalogSearchController.dispose();
    _vendorSearchController.dispose();
    super.dispose();
  }

  Future<void> _fetchAll({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = _users.isEmpty && _catalogSkus.isEmpty;
        _loadError = null;
      });
    }

    List<Map<String, dynamic>> toList(dynamic raw) {
      if (raw is! List) return [];
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    try {
      final results = await Future.wait([
        apiClient.get('/users'),
        apiClient.get('/materials/catalog'),
        apiClient.get('/materials/vendors'),
        apiClient.get('/materials/requests'),
      ]);

      if (!mounted) return;
      setState(() {
        _users = toList(results[0].data);
        _catalogSkus = toList(results[1].data);
        _vendors = toList(results[2].data);
        _orders = toList(results[3].data);
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _downloadPortfolioReport() async {
    final l = AppLocalizations.of(context)!;
    if (_isExportingReport) return;
    setState(() => _isExportingReport = true);

    try {
      final response = await apiClient.get<List<int>>(
        '/reports/weekly-company-excel',
        options: Options(responseType: ResponseType.bytes),
      );
      if (response.data != null && response.data!.isNotEmpty) {
        final dateStr = DateFormat('yyyyMMdd').format(DateTime.now());
        final fileName = 'SiteSync_Portfolio_Report_$dateStr.xlsx';
        await exportFile(
          bytes: Uint8List.fromList(response.data!),
          fileName: fileName,
          shareText: fileName,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.exportFailed)));
      }
    } finally {
      if (mounted) setState(() => _isExportingReport = false);
    }
  }

  // ── Team Actions ──────────────────────────────────────────────────────────

  Future<void> _showAddMemberDialog() async {
    final l = AppLocalizations.of(context)!;
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final phoneController = TextEditingController();
    var selectedRole = 'site_manager';
    var isSaving = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => ModalDisposeScope(
        disposables: [nameController, emailController, phoneController],
        child: StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            title: Text(l.addMemberBtn),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (errorText != null) ...[
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: Theme.of(dCtx).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    AppTextField(
                      label: l.fullName,
                      hint: l.fullNameHint,
                      controller: nameController,
                    ),
                    const SizedBox(height: 10),
                    AppTextField(
                      label: l.emailAddress,
                      hint: l.emailHint,
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 10),
                    AppTextField(
                      label: l.mobileNumber,
                      hint: l.mobileNumberHint,
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRole,
                      decoration: InputDecoration(
                        labelText: l.changeRoleBtn,
                        border: const OutlineInputBorder(),
                      ),
                      items: ['site_manager', 'admin', 'viewer']
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(AssigneeSelector.formatRole(dCtx, r)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedRole = v);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        final name = nameController.text.trim();
                        final email = emailController.text.trim();
                        final phone = phoneController.text.trim();
                        if (name.isEmpty || (email.isEmpty && phone.isEmpty)) {
                          setDialogState(() => errorText = l.fillAllFields);
                          return;
                        }
                        setDialogState(() {
                          isSaving = true;
                          errorText = null;
                        });
                        try {
                          final res = await apiClient.post(
                            '/users',
                            data: {
                              'name': name,
                              if (email.isNotEmpty) 'email': email,
                              if (phone.isNotEmpty) 'phone': phone,
                              'role': selectedRole,
                            },
                          );
                          ref.invalidate(usersProvider);
                          if (res.data is Map && mounted) {
                            setState(() {
                              _users = [
                                Map<String, dynamic>.from(res.data as Map),
                                ..._users,
                              ];
                            });
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          unawaited(_fetchAll(silent: true));
                        } catch (e) {
                          setDialogState(() {
                            isSaving = false;
                            errorText = extractErrorMessage(e);
                          });
                        }
                      },
                child: Text(l.saveBtn),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showChangeRoleDialog(Map<String, dynamic> user) async {
    final l = AppLocalizations.of(context)!;
    final userId = (user['id'] ?? user['_id'] ?? '').toString();
    var selectedRole = (user['role'] ?? 'site_manager').toString();
    var isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          title: Text('${l.changeRoleBtn}: ${user['name'] ?? ''}'),
          content: DropdownButtonFormField<String>(
            initialValue: selectedRole,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: ['site_manager', 'admin', 'viewer', 'super_admin']
                .map(
                  (r) => DropdownMenuItem(
                    value: r,
                    child: Text(AssigneeSelector.formatRole(dCtx, r)),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setDialogState(() => selectedRole = v);
            },
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      setDialogState(() => isSaving = true);
                      try {
                        await apiClient.patch(
                          '/users/$userId',
                          data: {'role': selectedRole},
                        );
                        ref.invalidate(usersProvider);
                        if (mounted) {
                          setState(() {
                            _users = _users.map((u) {
                              final uid = (u['id'] ?? u['_id'] ?? '').toString();
                              if (uid == userId) {
                                return {...u, 'role': selectedRole};
                              }
                              return u;
                            }).toList();
                          });
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        unawaited(_fetchAll(silent: true));
                      } catch (e) {
                        setDialogState(() => isSaving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(extractErrorMessage(e))),
                          );
                        }
                      }
                    },
              child: Text(l.saveBtn),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openProjectAssignmentsSheet(Map<String, dynamic> user) async {
    await AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 520,
      builder: (_) => _ProjectAccessSheet(
        userId: (user['id'] ?? user['_id']).toString(),
        userName: (user['name'] ?? '').toString(),
      ),
    );
  }

  Future<void> _confirmDeleteUser(Map<String, dynamic> user) async {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final id = (user['id'] ?? user['_id'] ?? '').toString();
    final name = (user['name'] ?? '').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.removeMemberBtn),
        content: Text(l.removeMemberConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: cs.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.removeMemberBtn),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final prevUsers = List<Map<String, dynamic>>.from(_users);
    setState(() {
      _users = _users
          .where((u) => (u['id'] ?? u['_id'] ?? '').toString() != id)
          .toList();
    });
    try {
      await apiClient.delete('/users/$id');
      ref.invalidate(usersProvider);
      unawaited(_fetchAll(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() => _users = prevUsers);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  // ── Catalog Actions ───────────────────────────────────────────────────────

  Future<void> _showSkuDialog({Map<String, dynamic>? sku}) async {
    final l = AppLocalizations.of(context)!;
    final nameController = TextEditingController(
      text: sku?['name']?.toString() ?? '',
    );
    final rateController = TextEditingController(
      text: sku?['standard_rate_inr']?.toString() ?? '',
    );
    var selectedCategory =
        sku?['category']?.toString() ?? kMaterialCategories.first;
    if (!kMaterialCategories.contains(selectedCategory)) {
      selectedCategory = kMaterialCategories.first;
    }
    var selectedUnit =
        sku?['default_unit']?.toString() ?? sku?['unit']?.toString() ?? 'Bags';
    if (!kMaterialUnits.contains(selectedUnit)) {
      selectedUnit = kMaterialUnits.first;
    }
    var isActive = sku?['is_active'] != false;
    var isSaving = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => ModalDisposeScope(
        disposables: [nameController, rateController],
        child: StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            title: Text(
              sku == null
                  ? l.addMaterialCatalogBtn
                  : l.editMaterialCatalogTitle,
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (errorText != null) ...[
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: Theme.of(dCtx).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    AppTextField(
                      label: l.itemNameLabel,
                      hint: l.itemNameHint,
                      controller: nameController,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedCategory,
                            decoration: InputDecoration(
                              labelText: l.categoryLabel,
                              border: const OutlineInputBorder(),
                            ),
                            items: kMaterialCategories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setDialogState(() => selectedCategory = v);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedUnit,
                            decoration: InputDecoration(
                              labelText: l.unitLabel,
                              border: const OutlineInputBorder(),
                            ),
                            items: kMaterialUnits
                                .map(
                                  (u) => DropdownMenuItem(
                                    value: u,
                                    child: Text(u),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setDialogState(() => selectedUnit = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: l.standardRateLabel,
                      hint: '0',
                      controller: rateController,
                      keyboardType: TextInputType.number,
                    ),
                    if (sku != null) ...[
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: isActive,
                        onChanged: (v) => setDialogState(() => isActive = v),
                        title: Text(l.activeItemLabel),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        final name = nameController.text.trim();
                        if (name.isEmpty) {
                          setDialogState(() => errorText = l.itemNameLabel);
                          return;
                        }
                        final rate =
                            double.tryParse(rateController.text.trim()) ?? 0;
                        setDialogState(() {
                          isSaving = true;
                          errorText = null;
                        });
                        try {
                          final payload = {
                            'name': name,
                            'category': selectedCategory,
                            'default_unit': selectedUnit,
                            'standard_rate_inr': rate,
                            if (sku != null) 'is_active': isActive,
                          };
                          if (sku != null) {
                            final id = (sku['id'] ?? sku['_id']).toString();
                            final res = await apiClient.patch(
                              '/materials/catalog/$id',
                              data: payload,
                            );
                            final updatedSku = res.data is Map
                                ? Map<String, dynamic>.from(res.data as Map)
                                : {...sku, ...payload};
                            if (mounted) {
                              setState(() {
                                _catalogSkus = _catalogSkus.map((s) {
                                  if ((s['id'] ?? s['_id']).toString() == id) {
                                    return updatedSku;
                                  }
                                  return s;
                                }).toList();
                              });
                            }
                          } else {
                            final res = await apiClient.post(
                              '/materials/catalog',
                              data: payload,
                            );
                            if (res.data is Map && mounted) {
                              setState(() {
                                _catalogSkus = [
                                  Map<String, dynamic>.from(res.data as Map),
                                  ..._catalogSkus,
                                ];
                              });
                            }
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          unawaited(_fetchAll(silent: true));
                        } catch (e) {
                          setDialogState(() {
                            isSaving = false;
                            errorText = extractErrorMessage(e);
                          });
                        }
                      },
                child: Text(l.saveBtn),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteSku(Map<String, dynamic> sku) async {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final id = (sku['id'] ?? sku['_id']).toString();
    final name = (sku['name'] ?? '').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.delete),
        content: Text(l.deleteFileConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: cs.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final prevSkus = List<Map<String, dynamic>>.from(_catalogSkus);
    setState(() {
      _catalogSkus = _catalogSkus
          .where((s) => (s['id'] ?? s['_id']).toString() != id)
          .toList();
    });
    try {
      await apiClient.delete('/materials/catalog/$id');
      unawaited(_fetchAll(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() => _catalogSkus = prevSkus);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  // ── Vendor Actions ────────────────────────────────────────────────────────

  Future<void> _showVendorDialog({Map<String, dynamic>? vendor}) async {
    final l = AppLocalizations.of(context)!;
    final nameController = TextEditingController(
      text: vendor?['name']?.toString() ?? '',
    );
    final phoneController = TextEditingController(
      text: vendor?['phone']?.toString() ?? '',
    );
    final contactController = TextEditingController(
      text: vendor?['contact_person']?.toString() ?? '',
    );
    final addressController = TextEditingController(
      text: vendor?['address']?.toString() ?? '',
    );
    final gstinController = TextEditingController(
      text: vendor?['gstin']?.toString() ?? '',
    );
    final notesController = TextEditingController(
      text: vendor?['notes']?.toString() ?? '',
    );

    var selectedCategory =
        vendor?['category']?.toString() ?? kMaterialCategories.first;
    if (!kMaterialCategories.contains(selectedCategory)) {
      selectedCategory = kMaterialCategories.first;
    }
    var isSaving = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => ModalDisposeScope(
        disposables: [
          nameController,
          phoneController,
          contactController,
          addressController,
          gstinController,
          notesController,
        ],
        child: StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            title: Text(vendor == null ? l.addVendorBtn : l.editVendorTitle),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (errorText != null) ...[
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: Theme.of(dCtx).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    AppTextField(
                      label: l.vendorNameLabel,
                      hint: '',
                      controller: nameController,
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: InputDecoration(
                        labelText: l.categoryLabel,
                        border: const OutlineInputBorder(),
                      ),
                      items: kMaterialCategories
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setDialogState(() => selectedCategory = v);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    AppTextField(
                      label: l.mobileNumber,
                      hint: l.mobileNumberHint,
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 10),
                    AppTextField(
                      label: l.contactPersonLabel,
                      hint: '',
                      controller: contactController,
                    ),
                    const SizedBox(height: 10),
                    AppTextField(
                      label: l.addressLabel,
                      hint: '',
                      controller: addressController,
                    ),
                    const SizedBox(height: 10),
                    AppTextField(
                      label: l.gstinLabel,
                      hint: '',
                      controller: gstinController,
                    ),
                    const SizedBox(height: 10),
                    AppTextField(
                      label: l.notesLabel,
                      hint: l.notesHint,
                      controller: notesController,
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        final name = nameController.text.trim();
                        final phone = phoneController.text.trim();
                        if (name.isEmpty || phone.isEmpty) {
                          setDialogState(
                            () => errorText =
                                '${l.vendorNameLabel} & ${l.mobileNumber}',
                          );
                          return;
                        }
                        setDialogState(() {
                          isSaving = true;
                          errorText = null;
                        });
                        try {
                          final payload = {
                            'name': name,
                            'category': selectedCategory,
                            'phone': phone,
                            if (contactController.text.trim().isNotEmpty)
                              'contact_person': contactController.text.trim(),
                            if (addressController.text.trim().isNotEmpty)
                              'address': addressController.text.trim(),
                            if (gstinController.text.trim().isNotEmpty)
                              'gstin': gstinController.text.trim(),
                            if (notesController.text.trim().isNotEmpty)
                              'notes': notesController.text.trim(),
                          };
                          if (vendor != null) {
                            final id = (vendor['id'] ?? vendor['_id']).toString();
                            final res = await apiClient.patch(
                              '/materials/vendors/$id',
                              data: payload,
                            );
                            final updatedVendor = res.data is Map
                                ? Map<String, dynamic>.from(res.data as Map)
                                : {...vendor, ...payload};
                            if (mounted) {
                              setState(() {
                                _vendors = _vendors.map((v) {
                                  if ((v['id'] ?? v['_id']).toString() == id) {
                                    return updatedVendor;
                                  }
                                  return v;
                                }).toList();
                              });
                            }
                          } else {
                            final res = await apiClient.post(
                              '/materials/vendors',
                              data: payload,
                            );
                            if (res.data is Map && mounted) {
                              setState(() {
                                _vendors = [
                                  Map<String, dynamic>.from(res.data as Map),
                                  ..._vendors,
                                ];
                              });
                            }
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          unawaited(_fetchAll(silent: true));
                        } catch (e) {
                          setDialogState(() {
                            isSaving = false;
                            errorText = extractErrorMessage(e);
                          });
                        }
                      },
                child: Text(l.saveBtn),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteVendor(Map<String, dynamic> vendor) async {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final id = (vendor['id'] ?? vendor['_id']).toString();
    final name = (vendor['name'] ?? '').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.delete),
        content: Text(l.deleteFileConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: cs.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final prevVendors = List<Map<String, dynamic>>.from(_vendors);
    setState(() {
      _vendors = _vendors
          .where((v) => (v['id'] ?? v['_id']).toString() != id)
          .toList();
    });
    try {
      await apiClient.delete('/materials/vendors/$id');
      unawaited(_fetchAll(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() => _vendors = prevVendors);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _updateOrderStatus(
    Map<String, dynamic> order,
    String status,
  ) async {
    if (isOrderStatusLocked(order)) return;
    final orderId = (order['id'] ?? order['_id']).toString();
    final prevOrders = List<Map<String, dynamic>>.from(_orders);
    setState(() {
      _orders = _orders.map((o) {
        if ((o['id'] ?? o['_id']).toString() == orderId) {
          return {...o, 'status': status};
        }
        return o;
      }).toList();
    });
    try {
      await apiClient.patch(
        '/materials/requests/$orderId/status',
        data: {'status': status},
      );
      unawaited(_fetchAll(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() => _orders = prevOrders);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final currentUserId = ref.watch(authProvider).currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.adminConsoleTitle),
        actions: [
          IconButton(
            tooltip: l.refresh,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchAll,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: l.teamTab),
            Tab(text: l.catalogTab),
            Tab(text: l.vendorsTab),
            Tab(text: l.ordersReportsTab),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null && _users.isEmpty && _catalogSkus.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.connectionError,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _fetchAll, child: Text(l.retry)),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildTeamTab(l, cs, currentUserId),
                    _buildCatalogTab(l, cs),
                    _buildVendorsTab(l, cs),
                    _buildOrdersTab(l, cs),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildTeamTab(
    AppLocalizations l,
    ColorScheme cs,
    String? currentUserId,
  ) {
    return RefreshIndicator(
      onRefresh: _fetchAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.teamMembersCount(_users.length),
                  style: AppTheme.tabular(
                    Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _showAddMemberDialog,
                icon: const Icon(Icons.person_add_outlined, size: 18),
                label: Text(l.addMemberBtn),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ..._users.map((u) {
            final id = (u['id'] ?? u['_id'] ?? '').toString();
            final name = (u['name'] ?? l.unknownUser).toString();
            final email = (u['email'] ?? '').toString();
            final phone = (u['phone'] ?? '').toString();
            final role = AssigneeSelector.formatRole(
              context,
              (u['role'] ?? '').toString(),
            );
            final contact = email.isNotEmpty ? email : phone;
            final isSelf = id == currentUserId;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AssigneeSelector.getUserColor(name),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'U',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            contact.isNotEmpty ? '$role · $contact' : role,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: l.moreActionsLabel,
                      icon: const Icon(Icons.more_vert_rounded),
                      onSelected: (v) {
                        if (v == 'projects') _openProjectAssignmentsSheet(u);
                        if (v == 'role') _showChangeRoleDialog(u);
                        if (v == 'remove') _confirmDeleteUser(u);
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'projects',
                          child: Text(l.assignProjectsBtn),
                        ),
                        if (!isSelf) ...[
                          PopupMenuItem(
                            value: 'role',
                            child: Text(l.changeRoleBtn),
                          ),
                          PopupMenuItem(
                            value: 'remove',
                            child: Text(
                              l.removeMemberBtn,
                              style: TextStyle(color: cs.error),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildCatalogTab(AppLocalizations l, ColorScheme cs) {
    final query = _catalogQuery.trim().toLowerCase();
    final filtered = _catalogSkus.where((sku) {
      if (_catalogCategory != 'All' &&
          (sku['category'] ?? '').toString() != _catalogCategory) {
        return false;
      }
      if (query.isNotEmpty &&
          !(sku['name'] ?? '').toString().toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: _fetchAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => _showSkuDialog(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l.addMaterialCatalogBtn),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () async {
                  await apiClient.post('/materials/catalog/seed');
                  await _fetchAll();
                },
                icon: const Icon(Icons.library_add_outlined, size: 18),
                label: Text(l.seedStandardCatalogBtn),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _catalogSearchController,
            onChanged: (v) => setState(() => _catalogQuery = v),
            decoration: InputDecoration(
              hintText: l.searchMaterialsHint,
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['All', ...kMaterialCategories].map((cat) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(cat == 'All' ? l.filterAll : cat),
                    selected: _catalogCategory == cat,
                    onSelected: (sel) {
                      if (sel) setState(() => _catalogCategory = cat);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 780;
              final cardWidth = twoCols
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;

              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: filtered.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final sku = entry.value;
                  final name = (sku['name'] ?? '').toString();
                  final category = (sku['category'] ?? '').toString();
                  final unit = (sku['default_unit'] ?? sku['unit'] ?? 'units')
                      .toString();
                  final rate = (sku['standard_rate_inr'] as num?) ?? 0;

                  return SizedBox(
                    width: cardWidth,
                    child: StaggeredEntrance(
                      index: idx,
                      child: AppCard(
                        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$category · $unit · ${_currency.format(rate)}',
                                    style: AppTheme.tabular(
                                      TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: l.moreActionsLabel,
                              icon: const Icon(Icons.more_vert_rounded),
                              onSelected: (v) {
                                if (v == 'edit') _showSkuDialog(sku: sku);
                                if (v == 'delete') _deleteSku(sku);
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text(l.editBtn),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(
                                    l.delete,
                                    style: TextStyle(color: cs.error),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildVendorsTab(AppLocalizations l, ColorScheme cs) {
    final query = _vendorQuery.trim().toLowerCase();
    final filtered = _vendors.where((v) {
      if (_vendorCategory != 'All' &&
          (v['category'] ?? '').toString() != _vendorCategory) {
        return false;
      }
      if (query.isNotEmpty &&
          !(v['name'] ?? '').toString().toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: _fetchAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => _showVendorDialog(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l.addVendorBtn),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () async {
                  await apiClient.post('/materials/vendors/seed');
                  await _fetchAll();
                },
                icon: const Icon(Icons.storefront_outlined, size: 18),
                label: Text(l.seedStandardVendorsBtn),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _vendorSearchController,
            onChanged: (v) => setState(() => _vendorQuery = v),
            decoration: InputDecoration(
              hintText: l.vendorNameLabel,
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['All', ...kMaterialCategories].map((cat) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(cat == 'All' ? l.filterAll : cat),
                    selected: _vendorCategory == cat,
                    onSelected: (sel) {
                      if (sel) setState(() => _vendorCategory = cat);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 780;
              final cardWidth = twoCols
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;

              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: filtered.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final v = entry.value;
                  final name = (v['name'] ?? '').toString();
                  final category = (v['category'] ?? '').toString();
                  final phone = (v['phone'] ?? '').toString();

                  return SizedBox(
                    width: cardWidth,
                    child: StaggeredEntrance(
                      index: idx,
                      child: AppCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                                      Text(
                                        category,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  tooltip: l.moreActionsLabel,
                                  icon: const Icon(Icons.more_vert_rounded),
                                  onSelected: (action) {
                                    if (action == 'edit') {
                                      _showVendorDialog(vendor: v);
                                    }
                                    if (action == 'delete') _deleteVendor(v);
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text(l.editBtn),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text(
                                        l.delete,
                                        style: TextStyle(color: cs.error),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if (phone.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 42),
                                    ),
                                    onPressed: () {
                                      final cleaned = phone.replaceAll(
                                        RegExp(r'[^\d+]'),
                                        '',
                                      );
                                      if (cleaned.isNotEmpty) {
                                        launchUrl(Uri.parse('tel:$cleaned'));
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.call_outlined,
                                      size: 18,
                                    ),
                                    label: Text(l.callBtn),
                                  ),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 42),
                                    ),
                                    onPressed: () {
                                      final digits = phone.replaceAll(
                                        RegExp(r'[^\d]'),
                                        '',
                                      );
                                      if (digits.isNotEmpty) {
                                        final f = digits.length == 10
                                            ? '91$digits'
                                            : digits;
                                        launchUrl(
                                          Uri.parse('https://wa.me/$f'),
                                          mode: LaunchMode.externalApplication,
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.chat_outlined,
                                      size: 18,
                                    ),
                                    label: Text(l.whatsappBtn),
                                  ),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 42),
                                    ),
                                    onPressed: () => SharePlus.instance.share(
                                      ShareParams(
                                        text: '$name ($category)\nPhone: $phone',
                                        subject: name,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.share_outlined,
                                      size: 18,
                                    ),
                                    label: Text(l.shareBtn),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersTab(AppLocalizations l, ColorScheme cs) {
    final filtered = _orders.where((o) {
      if (_orderStatusFilter == 'all') return true;
      return (o['status'] ?? 'pending').toString().toLowerCase() ==
          _orderStatusFilter;
    }).toList();

    return RefreshIndicator(
      onRefresh: _fetchAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                  onPressed: _isExportingReport
                      ? null
                      : _downloadPortfolioReport,
                  icon: _isExportingReport
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_outlined, size: 18),
                  label: Text(l.executiveReportBtn),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children:
                  [
                    ('all', l.filterAll),
                    ('pending', l.pendingStatus),
                    ('approved', l.approvedStatus),
                    ('ordered', l.orderedStatus),
                    ('delivered', l.deliveredStatus),
                  ].map((pair) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(pair.$2),
                        selected: _orderStatusFilter == pair.$1,
                        onSelected: (sel) {
                          if (sel) setState(() => _orderStatusFilter = pair.$1);
                        },
                      ),
                    );
                  }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(24),
              child: Text(
                l.noOrdersYet,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            )
          else
            ...filtered.map((order) {
              final matName =
                  (order['item_name'] ??
                          order['material_name'] ??
                          order['material']?['name'] ??
                          '')
                      .toString();
              final qty = order['quantity'] ?? 0;
              final unit = (order['unit'] ?? '').toString();
              final pName =
                  (order['project_name'] ?? order['project']?['name'] ?? '')
                      .toString();
              final status = normalizedOrderStatus(order);
              final isLocked = isOrderStatusLocked(order);
              final poNumber = (order['po_number'] ?? '').toString();

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$matName · $qty $unit',
                              style: AppTheme.tabular(
                                const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OrderStatusBadge(status: status, locked: isLocked),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        poNumber.isNotEmpty ? '$pName · $poNumber' : pName,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (!isLocked && status == 'pending') ...[
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 42),
                              ),
                              onPressed: () =>
                                  _updateOrderStatus(order, 'approved'),
                              child: Text(l.approveAndPoBtn),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 42),
                                foregroundColor: cs.error,
                              ),
                              onPressed: () =>
                                  _updateOrderStatus(order, 'rejected'),
                              child: Text(l.rejectBtn),
                            ),
                          ] else if (!isLocked && status == 'approved')
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 42),
                              ),
                              onPressed: () =>
                                  _updateOrderStatus(order, 'ordered'),
                              child: Text(l.markOrderedBtn),
                            ),
                          if (poNumber.isNotEmpty)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 42),
                              ),
                              onPressed: () => SharePlus.instance.share(
                                ShareParams(
                                  text:
                                      'Purchase Order $poNumber\n$matName ($qty $unit)\nSite: $pName',
                                  subject: poNumber,
                                ),
                              ),
                              icon: const Icon(Icons.share_outlined, size: 18),
                              label: Text(l.sharePoBtn),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ProjectAccessSheet extends ConsumerStatefulWidget {
  final String userId;
  final String userName;

  const _ProjectAccessSheet({required this.userId, required this.userName});

  @override
  ConsumerState<_ProjectAccessSheet> createState() =>
      _ProjectAccessSheetState();
}

class _ProjectAccessSheetState extends ConsumerState<_ProjectAccessSheet> {
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorText;
  List<Map<String, dynamic>> _allProjects = [];
  Set<String> _assignedIds = {};

  @override
  void initState() {
    super.initState();
    final cachedActive = ref.read(activeProjectsProvider).asData?.value;
    if (cachedActive != null) {
      _allProjects = List<Map<String, dynamic>>.from(cachedActive);
    }
    _load();
  }

  Future<void> _load() async {
    try {
      if (_allProjects.isNotEmpty) {
        final res = await apiClient.get(
          '/projects/user/${widget.userId}/assignments',
        );
        if (!mounted) return;
        setState(() {
          _assignedIds = (res.data as List? ?? [])
              .map((e) => e.toString())
              .toSet();
          _isLoading = false;
        });
        return;
      }

      final results = await Future.wait([
        apiClient.get('/projects'),
        apiClient.get('/projects/user/${widget.userId}/assignments'),
      ]);
      if (!mounted) return;
      setState(() {
        _allProjects = (results[0].data as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _assignedIds = (results[1].data as List? ?? [])
            .map((e) => e.toString())
            .toSet();
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorText = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      await apiClient.post(
        '/projects/user/${widget.userId}/assignments',
        data: {'projectIds': _assignedIds.toList()},
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorText = extractErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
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
                        l.assignProjectsBtn,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        widget.userName,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _isSaving ? null : () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_errorText != null) ...[
              Text(_errorText!, style: TextStyle(color: cs.error)),
              const SizedBox(height: 8),
            ],
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _allProjects.length,
                  itemBuilder: (_, idx) {
                    final proj = _allProjects[idx];
                    final pid = proj['id']?.toString() ?? '';
                    return CheckboxListTile(
                      value: _assignedIds.contains(pid),
                      title: Text((proj['name'] ?? '').toString()),
                      subtitle: (proj['location'] ?? '').toString().isNotEmpty
                          ? Text(proj['location'].toString())
                          : null,
                      onChanged: (checked) {
                        setState(() {
                          if (checked == true) {
                            _assignedIds.add(pid);
                          } else {
                            _assignedIds.remove(pid);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: (_isLoading || _isSaving) ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(l.saveBtn),
            ),
          ],
        ),
      ),
    );
  }
}
