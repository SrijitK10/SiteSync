import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../services/api_client.dart';
import '../../services/platform_utils.dart';
import '../../theme/app_theme.dart';
import '../app_text_field.dart';
import '../stepper_counter_tile.dart';
import '../visual_material_chip_grid.dart';

const List<String> kMaterialUnits = [
  'Bags',
  'MT',
  'CFT',
  'Nos',
  'Boxes',
  'Mtrs',
  'Coils',
  'Sq. Ft.',
  'Liters',
  'units',
];

String _resolveSkuId(Map<String, dynamic> item) {
  final sku = item['sku'] is Map ? item['sku'] as Map : const {};
  return (sku['id'] ??
          sku['_id'] ??
          item['material_sku_id'] ??
          item['id'] ??
          '')
      .toString()
      .replaceAll('virtual_', '');
}

String _resolveName(Map<String, dynamic> item) {
  final sku = item['sku'] is Map ? item['sku'] as Map : const {};
  return (item['name'] ?? sku['name'] ?? '').toString();
}

String _resolveUnit(Map<String, dynamic> item) {
  final sku = item['sku'] is Map ? item['sku'] as Map : const {};
  return (item['default_unit'] ?? sku['default_unit'] ?? 'units').toString();
}

String _resolveCategory(Map<String, dynamic> item) {
  final sku = item['sku'] is Map ? item['sku'] as Map : const {};
  return (item['category'] ?? sku['category'] ?? 'General').toString();
}

/// Request material order sheet (quick catalog grid or custom item).
/// Used both on the Materials Orders page and directly from Task Details.
Future<void> showRequestMaterialSheet({
  required BuildContext context,
  required String projectId,
  required VoidCallback onSaved,
  List<Map<String, dynamic>> catalog = const [],
  List<Map<String, dynamic>> vendors = const [],
  List<Map<String, dynamic>> flats = const [],
  Map<String, dynamic>? prefillItem,
  String? taskId,
  String? taskTitle,
  String? flatId,
  String? areaName,
}) async {
  final l = AppLocalizations.of(context)!;
  final nameController = TextEditingController(
    text: prefillItem != null ? _resolveName(prefillItem) : '',
  );
  final notesController = TextEditingController();

  var loadedCatalog = List<Map<String, dynamic>>.from(catalog);
  var loadedVendors = List<Map<String, dynamic>>.from(vendors);
  var loadedFlats = List<Map<String, dynamic>>.from(flats);
  var startedRemoteLoad = false;

  var selectedSkuId = prefillItem != null ? _resolveSkuId(prefillItem) : '';
  var selectedCategory = prefillItem != null
      ? _resolveCategory(prefillItem)
      : kMaterialCategories.first;
  if (!kMaterialCategories.contains(selectedCategory)) {
    selectedCategory = kMaterialCategories.first;
  }
  var selectedUnit = prefillItem != null ? _resolveUnit(prefillItem) : 'Bags';
  if (!kMaterialUnits.contains(selectedUnit)) {
    selectedUnit = kMaterialUnits.first;
  }

  double quantity = 10;
  var selectedUrgency = 'medium';
  String? selectedFlatId = flatId;
  String? selectedVendorId;
  var isSubmitting = false;
  var showCustomName = prefillItem != null || loadedCatalog.isEmpty;
  String? errorText;

  await AppTheme.showAdaptiveSheet<void>(
    context: context,
    maxWidth: 580,
    builder: (ctx) => ModalDisposeScope(
      disposables: [nameController, notesController],
      child: StatefulBuilder(
        builder: (sCtx, setSheetState) {
          if (!startedRemoteLoad &&
              loadedCatalog.isEmpty &&
              loadedVendors.isEmpty) {
            startedRemoteLoad = true;
            Future.wait([
                  apiClient.get('/materials/catalog'),
                  apiClient.get('/materials/vendors'),
                  apiClient.get('/flats?projectId=$projectId'),
                ])
                .then((responses) {
                  if (!sCtx.mounted) return;
                  List<Map<String, dynamic>> toList(dynamic raw) {
                    if (raw is! List) return const [];
                    return raw
                        .whereType<Map>()
                        .map((e) => Map<String, dynamic>.from(e))
                        .toList();
                  }

                  final fetchedCatalog = toList(responses[0].data);
                  final fetchedVendors = toList(responses[1].data);
                  final fetchedFlats = toList(responses[2].data);
                  setSheetState(() {
                    if (loadedCatalog.isEmpty) loadedCatalog = fetchedCatalog;
                    if (loadedVendors.isEmpty) loadedVendors = fetchedVendors;
                    if (loadedFlats.isEmpty) loadedFlats = fetchedFlats;
                    if (prefillItem == null &&
                        nameController.text.trim().isEmpty &&
                        loadedCatalog.isNotEmpty) {
                      showCustomName = false;
                    }
                  });
                })
                .catchError((_) {});
          }

          final cs = Theme.of(sCtx).colorScheme;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              MediaQuery.viewInsetsOf(sCtx).bottom + 24,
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
                            l.requestMaterialBtn,
                            style: Theme.of(sCtx).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (taskTitle != null &&
                              taskTitle.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              taskTitle.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (errorText != null) ...[
                  Text(errorText!, style: TextStyle(color: cs.error)),
                  const SizedBox(height: 8),
                ],
                if (!showCustomName && loadedCatalog.isNotEmpty) ...[
                  Text(
                    l.quickSelectMaterial,
                    style: Theme.of(sCtx).textTheme.titleSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  VisualMaterialChipGrid(
                    catalogItems: loadedCatalog,
                    selectedSkuId: selectedSkuId,
                    onSelect: (item) {
                      setSheetState(() {
                        selectedSkuId = _resolveSkuId(item);
                        nameController.text = _resolveName(item);
                        final cat = _resolveCategory(item);
                        if (kMaterialCategories.contains(cat)) {
                          selectedCategory = cat;
                        }
                        final u = _resolveUnit(item);
                        selectedUnit = kMaterialUnits.contains(u) ? u : 'units';
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          setSheetState(() => showCustomName = true),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(l.otherMaterialOption),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (showCustomName) ...[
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
                                (c) =>
                                    DropdownMenuItem(value: c, child: Text(c)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setSheetState(() => selectedCategory = v);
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
                                (u) =>
                                    DropdownMenuItem(value: u, child: Text(u)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setSheetState(() => selectedUnit = v);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                StepperCounterTile(
                  label: l.quantityLabel,
                  value: quantity,
                  unit: selectedUnit,
                  min: 1,
                  onChanged: (v) => setSheetState(() => quantity = v),
                ),
                const SizedBox(height: 12),
                if (loadedFlats.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: selectedFlatId,
                    decoration: InputDecoration(
                      labelText: l.flatOrAreaLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l.wholeProjectOption),
                      ),
                      ...loadedFlats.map(
                        (f) => DropdownMenuItem<String?>(
                          value: f['id']?.toString(),
                          child: Text(
                            f['area_type'] == 'common_area'
                                ? (f['flat_number'] ?? l.commonAreaLabel)
                                      .toString()
                                : '${l.flat} ${f['flat_number'] ?? ''}',
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setSheetState(() => selectedFlatId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                if (loadedVendors.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: selectedVendorId,
                    decoration: InputDecoration(
                      labelText: l.vendorsTab,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l.optionalLabel),
                      ),
                      ...loadedVendors.map(
                        (v) => DropdownMenuItem<String?>(
                          value: (v['id'] ?? v['_id'])?.toString(),
                          child: Text((v['name'] ?? '').toString()),
                        ),
                      ),
                    ],
                    onChanged: (v) => setSheetState(() => selectedVendorId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  l.priorityLabel,
                  style: Theme.of(
                    sCtx,
                  ).textTheme.titleSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children:
                      [
                        ('low', l.priorityLow),
                        ('medium', l.priorityMedium),
                        ('high', l.priorityHigh),
                      ].map((pair) {
                        return ChoiceChip(
                          label: Text(pair.$2),
                          selected: selectedUrgency == pair.$1,
                          onSelected: (sel) {
                            if (sel) {
                              setSheetState(() => selectedUrgency = pair.$1);
                            }
                          },
                        );
                      }).toList(),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: l.notesLabel,
                  hint: l.notesHint,
                  controller: notesController,
                  maxLines: 2,
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final name = nameController.text.trim();
                          if (name.isEmpty) {
                            setSheetState(() => errorText = l.itemNameLabel);
                            return;
                          }
                          setSheetState(() {
                            isSubmitting = true;
                            errorText = null;
                          });
                          try {
                            await apiClient.post(
                              '/materials/requests',
                              data: {
                                'projectId': projectId,
                                'taskId': ?taskId,
                                'taskTitle': ?taskTitle,
                                'areaName': ?areaName,
                                'materialSkuId': selectedSkuId.isNotEmpty
                                    ? selectedSkuId
                                    : null,
                                'clientSyncId': generateClientSyncId(),
                                'itemName': name,
                                'category': selectedCategory,
                                'quantity': quantity,
                                'unit': selectedUnit,
                                'urgency': selectedUrgency,
                                'flatId': selectedFlatId ?? flatId,
                                'vendorId': selectedVendorId,
                                'notes': notesController.text.trim(),
                              },
                            );
                            if (!ctx.mounted) return;
                            final messenger = ScaffoldMessenger.of(ctx);
                            Navigator.pop(ctx);
                            onSaved();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(l.requestSubmittedSuccess),
                              ),
                            );
                          } catch (e) {
                            setSheetState(() {
                              isSubmitting = false;
                              errorText = extractErrorMessage(e);
                            });
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(l.requestMaterialBtn),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// Add or register a supplier vendor on site.
Future<void> showAddVendorSheet({
  required BuildContext context,
  required VoidCallback onSaved,
}) async {
  final l = AppLocalizations.of(context)!;
  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final contactController = TextEditingController();
  final addressController = TextEditingController();
  final notesController = TextEditingController();
  var selectedCategory = kMaterialCategories.first;
  var isSubmitting = false;
  String? errorText;

  await AppTheme.showAdaptiveSheet<void>(
    context: context,
    maxWidth: 520,
    builder: (ctx) => ModalDisposeScope(
      disposables: [
        nameController,
        phoneController,
        contactController,
        addressController,
        notesController,
      ],
      child: StatefulBuilder(
        builder: (sCtx, setSheetState) {
          final cs = Theme.of(sCtx).colorScheme;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              MediaQuery.viewInsetsOf(sCtx).bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.addVendorBtn,
                        style: Theme.of(sCtx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (errorText != null) ...[
                  Text(errorText!, style: TextStyle(color: cs.error)),
                  const SizedBox(height: 8),
                ],
                AppTextField(
                  label: l.vendorNameLabel,
                  hint: 'Maa Tara Enterprise',
                  controller: nameController,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedCategory,
                  decoration: InputDecoration(
                    labelText: l.categoryLabel,
                    border: const OutlineInputBorder(),
                  ),
                  items: kMaterialCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => selectedCategory = v);
                  },
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: l.mobileNumber,
                  hint: l.mobileNumberHint,
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: l.contactPersonLabel,
                  hint: '',
                  controller: contactController,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: l.addressLabel,
                  hint: '',
                  controller: addressController,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: l.notesLabel,
                  hint: l.notesHint,
                  controller: notesController,
                  maxLines: 2,
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final name = nameController.text.trim();
                          final phone = phoneController.text.trim();
                          if (name.isEmpty || phone.isEmpty) {
                            setSheetState(
                              () => errorText =
                                  '${l.vendorNameLabel} & ${l.mobileNumber}',
                            );
                            return;
                          }
                          setSheetState(() {
                            isSubmitting = true;
                            errorText = null;
                          });
                          try {
                            await apiClient.post(
                              '/materials/vendors',
                              data: {
                                'name': name,
                                'category': selectedCategory,
                                'phone': phone,
                                'contactPerson': contactController.text.trim(),
                                'address': addressController.text.trim(),
                                'notes': notesController.text.trim(),
                              },
                            );
                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            onSaved();
                          } catch (e) {
                            setSheetState(() {
                              isSubmitting = false;
                              errorText = extractErrorMessage(e);
                            });
                          }
                        },
                  child: Text(l.saveBtn),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
