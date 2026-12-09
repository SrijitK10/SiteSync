import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xls;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/file_export.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/stepper_counter_tile.dart';

/// 1-step daily crew attendance logger with auto-saved local drafts, +/- trade
/// steppers, Excel export, and across-sites crew summary.
class AttendanceScreen extends ConsumerStatefulWidget {
  final String projectId;

  const AttendanceScreen({super.key, required this.projectId});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  final DateFormat _dateFormatter = DateFormat('yyyy-MM-dd');
  final DateFormat _timeFormatter = DateFormat('HH:mm');

  List<Map<String, dynamic>> _contractors = [];
  final Map<String, _ContractorDraft> _drafts = {};
  final Set<String> _expandedContractors = {};
  String _siteAddress = '';
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isExporting = false;
  String? _loadError;

  String get _draftStorageKey => 'attendance_draft_${widget.projectId}';

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isLoading = _contractors.isEmpty;
      _loadError = null;
    });

    try {
      final results = await Future.wait([
        apiClient.get('/contractors'),
        apiClient.get('/projects/${widget.projectId}'),
      ]);

      final rawContractors = results[0].data is List
          ? (results[0].data as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];

      final projectData = results[1].data is Map
          ? results[1].data as Map
          : const {};
      final location = (projectData['location'] ?? '').toString();

      await _restoreDrafts();

      for (final c in rawContractors) {
        final name = (c['name'] ?? '').toString().trim();
        if (name.isNotEmpty) {
          _drafts.putIfAbsent(
            name,
            () => _ContractorDraft(contractorName: name),
          );
        }
      }

      if (_expandedContractors.isEmpty && rawContractors.isNotEmpty) {
        final first = (rawContractors.first['name'] ?? '').toString().trim();
        if (first.isNotEmpty) _expandedContractors.add(first);
      }

      if (mounted) {
        setState(() {
          _contractors = rawContractors;
          _siteAddress = location;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _restoreDrafts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftStorageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final item in decoded) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final name = (map['contractor_name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final draft = _ContractorDraft(
          contractorName: name,
          labourers: (map['labourers_count'] as num?)?.toInt() ?? 0,
          mistris: (map['mistris_count'] as num?)?.toInt() ?? 0,
          maatiKata: (map['maati_kata_count'] as num?)?.toInt() ?? 0,
          santras: (map['santras_count'] as num?)?.toInt() ?? 0,
          workDescription: (map['work_description'] ?? '').toString(),
        );
        _drafts[name] = draft;
        if (draft.total > 0) {
          _expandedContractors.add(name);
        }
      }
    } catch (e) {
      debugPrint('Failed to restore attendance drafts: $e');
    }
  }

  Future<void> _persistDrafts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final active = _drafts.values
          .where((d) => d.hasContent)
          .map((d) => d.toJson())
          .toList();
      if (active.isEmpty) {
        await prefs.remove(_draftStorageKey);
      } else {
        await prefs.setString(_draftStorageKey, jsonEncode(active));
      }
    } catch (e) {
      debugPrint('Failed to persist attendance drafts: $e');
    }
  }

  int get _grandTotalWorkers =>
      _drafts.values.fold<int>(0, (sum, d) => sum + d.total);

  bool get _hasAnyEntries => _drafts.values.any((d) => d.hasContent);

  Future<void> _saveTodayAttendance() async {
    final l = AppLocalizations.of(context)!;
    final formattedRecords = _drafts.values
        .where((d) => d.hasContent)
        .map((d) => d.toJson())
        .toList();

    if (formattedRecords.isEmpty || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      await apiClient.post(
        '/attendance/bulk',
        data: {
          'projectId': widget.projectId,
          'siteAddress': _siteAddress,
          'records': formattedRecords,
        },
      );

      if (!mounted) return;
      for (final d in _drafts.values) {
        d.reset();
      }
      await _persistDrafts();
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.attendanceSavedSuccess),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _showAddContractorDialog() async {
    final l = AppLocalizations.of(context)!;
    final nameController = TextEditingController();
    bool submitting = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => ModalDisposeScope(
        disposables: [nameController],
        child: StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            title: Text(l.addContractorBtn),
            content: AppTextField(
              label: l.contractorNameLabel,
              hint: l.contractorNameHint,
              controller: nameController,
              errorText: errorText,
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        final name = nameController.text.trim();
                        if (name.isEmpty) {
                          setDialogState(
                            () => errorText = l.contractorNameLabel,
                          );
                          return;
                        }
                        setDialogState(() {
                          submitting = true;
                          errorText = null;
                        });
                        try {
                          final res = await apiClient.post(
                            '/contractors',
                            data: {'name': name},
                          );
                          if (res.data is Map && mounted) {
                            setState(() {
                              _contractors = [
                                ..._contractors,
                                Map<String, dynamic>.from(res.data as Map),
                              ];
                            });
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          _expandedContractors.add(name);
                          unawaited(_loadInitial());
                        } catch (e) {
                          setDialogState(() {
                            submitting = false;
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

  Future<void> _confirmDeleteContractor(Map<String, dynamic> c) async {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final id = (c['id'] ?? c['_id'] ?? '').toString();
    final name = (c['name'] ?? '').toString();
    if (id.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.delete),
        content: Text(l.deleteContractorConfirm(name)),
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

    final prevContractors = List<Map<String, dynamic>>.from(_contractors);
    setState(() {
      _contractors = _contractors
          .where((item) => (item['id'] ?? item['_id'] ?? '').toString() != id)
          .toList();
    });

    try {
      await apiClient.delete('/contractors/$id');
      _drafts.remove(name);
      await _persistDrafts();
      unawaited(_loadInitial());
    } catch (e) {
      if (mounted) {
        setState(() => _contractors = prevContractors);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _showExportSheet() async {
    final l = AppLocalizations.of(context)!;
    await AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 440,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  l.exportExcelBtn,
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ListTile(
                minTileHeight: 52,
                leading: const Icon(Icons.today_rounded),
                title: Text(l.exportDaily),
                onTap: () {
                  Navigator.pop(ctx);
                  _fetchAndExportExcel('daily');
                },
              ),
              ListTile(
                minTileHeight: 52,
                leading: const Icon(Icons.date_range_rounded),
                title: Text(l.exportWeekly),
                onTap: () {
                  Navigator.pop(ctx);
                  _fetchAndExportExcel('weekly');
                },
              ),
              ListTile(
                minTileHeight: 52,
                leading: const Icon(Icons.calendar_month_rounded),
                title: Text(l.exportMonthly),
                onTap: () {
                  Navigator.pop(ctx);
                  _fetchAndExportExcel('monthly');
                },
              ),
              ListTile(
                minTileHeight: 52,
                leading: const Icon(Icons.tune_rounded),
                title: Text(l.exportCustom),
                onTap: () async {
                  Navigator.pop(ctx);
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2022),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null && mounted) {
                    _fetchAndExportExcel(
                      'custom',
                      startDate: _dateFormatter.format(picked.start),
                      endDate: _dateFormatter.format(picked.end),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  DateTime? _parseAttendanceDateTime(dynamic record) {
    final createdAt = record['created_at']?.toString();
    if (createdAt != null && createdAt.isNotEmpty) {
      return DateTime.tryParse(createdAt)?.toLocal();
    }
    final dateOnly = record['date']?.toString();
    if (dateOnly != null && dateOnly.isNotEmpty) {
      return DateTime.tryParse(dateOnly);
    }
    return null;
  }

  Future<void> _fetchAndExportExcel(
    String range, {
    String? startDate,
    String? endDate,
  }) async {
    final l = AppLocalizations.of(context)!;
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      var url = '/attendance?projectId=${widget.projectId}&range=$range';
      if (range == 'custom' && startDate != null && endDate != null) {
        url += '&startDate=$startDate&endDate=$endDate';
      }
      final res = await apiClient.get(url);
      final List<dynamic> remoteRecords = res.data is List
          ? List<dynamic>.from(res.data as List)
          : [];

      final workbook = xls.Excel.createExcel();
      final sheet = workbook['Attendance'];
      workbook.setDefaultSheet('Attendance');

      sheet.appendRow([
        xls.TextCellValue('Contractor'),
        xls.TextCellValue('Helpers'),
        xls.TextCellValue('Masons'),
        xls.TextCellValue('Earthwork'),
        xls.TextCellValue('Centering'),
        xls.TextCellValue('Work Done'),
        xls.TextCellValue('Site Location'),
        xls.TextCellValue('Date'),
        xls.TextCellValue('Time'),
        xls.TextCellValue('Logged By'),
      ]);

      for (final r in remoteRecords) {
        final loggedAt = _parseAttendanceDateTime(r);
        final dateText = loggedAt != null
            ? _dateFormatter.format(loggedAt)
            : (r['date']?.toString() ?? '');
        final timeText = loggedAt != null
            ? _timeFormatter.format(loggedAt)
            : '';

        sheet.appendRow([
          xls.TextCellValue((r['contractor_name'] ?? '').toString()),
          xls.TextCellValue((r['labourers_count'] ?? 0).toString()),
          xls.TextCellValue((r['mistris_count'] ?? 0).toString()),
          xls.TextCellValue((r['maati_kata_count'] ?? 0).toString()),
          xls.TextCellValue((r['santras_count'] ?? 0).toString()),
          xls.TextCellValue((r['work_description'] ?? '').toString()),
          xls.TextCellValue((r['site_address'] ?? '').toString()),
          xls.TextCellValue(dateText),
          xls.TextCellValue(timeText),
          xls.TextCellValue((r['recorder']?['name'] ?? '').toString()),
        ]);
      }

      final fileBytes = workbook.save();
      if (fileBytes != null) {
        final stamp = _dateFormatter.format(DateTime.now());
        final fileName = 'SiteSync_Attendance_${range}_$stamp.xlsx';
        await exportFile(
          bytes: Uint8List.fromList(fileBytes),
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
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showCrewSummarySheet() {
    AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 620,
      builder: (_) => const _ContractorRollupSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final user = ref.watch(authProvider).currentUser;
    final canEdit = user?.role.canEdit ?? false;
    final isAdmin = user?.role.isAdmin ?? false;
    final isWide = MediaQuery.sizeOf(context).width >= 640;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null && _contractors.isEmpty) {
      return Center(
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
              FilledButton(onPressed: _loadInitial, child: Text(l.retry)),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // Top header bar
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: cs.surface,
            border: Border(
              bottom: BorderSide(color: AppTheme.outlineColor(context)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.siteCrewTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      l.totalCrewCount(_grandTotalWorkers),
                      style: AppTheme.tabular(
                        TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _grandTotalWorkers > 0
                              ? cs.primary
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (canEdit)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: _showAddContractorDialog,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: Text(l.addContractorBtn),
                ),
              PopupMenuButton<String>(
                tooltip: l.moreActionsLabel,
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: (v) {
                  if (v == 'summary') _showCrewSummarySheet();
                  if (v == 'export') _showExportSheet();
                  if (v == 'refresh') _loadInitial();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'summary',
                    child: Row(
                      children: [
                        const Icon(Icons.analytics_outlined, size: 18),
                        const SizedBox(width: 10),
                        Text(l.crewSummaryBtn),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'export',
                    child: Row(
                      children: [
                        const Icon(Icons.download_outlined, size: 18),
                        const SizedBox(width: 10),
                        Text(l.exportExcelBtn),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'refresh',
                    child: Row(
                      children: [
                        const Icon(Icons.refresh_rounded, size: 18),
                        const SizedBox(width: 10),
                        Text(l.refresh),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        Expanded(
          child: _contractors.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.groups_outlined,
                        size: 48,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l.noContractorsYet,
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                      if (canEdit) ...[
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _showAddContractorDialog,
                          icon: const Icon(Icons.add_rounded),
                          label: Text(l.addContractorBtn),
                        ),
                      ],
                    ],
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: RefreshIndicator(
                      onRefresh: _loadInitial,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _contractors.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, idx) {
                          final contractor = _contractors[idx];
                          final name = (contractor['name'] ?? '')
                              .toString()
                              .trim();
                          final draft = _drafts.putIfAbsent(
                            name,
                            () => _ContractorDraft(contractorName: name),
                          );
                          final isExpanded = _expandedContractors.contains(
                            name,
                          );

                          return _buildContractorCard(
                            contractor: contractor,
                            name: name,
                            draft: draft,
                            isExpanded: isExpanded,
                            canEdit: canEdit,
                            isAdmin: isAdmin,
                            isWide: isWide,
                          );
                        },
                      ),
                    ),
                  ),
                ),
        ),

        if (canEdit && _contractors.isNotEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(
                top: BorderSide(color: AppTheme.outlineColor(context)),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              l.totalCrewCount(_grandTotalWorkers),
                              style: AppTheme.tabular(
                                Theme.of(context).textTheme.titleMedium!
                                    .copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (_hasAnyEntries)
                              Text(
                                l.attendanceDraftNotice,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                        ),
                        onPressed: (!_hasAnyEntries || _isSaving)
                            ? null
                            : _saveTodayAttendance,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_rounded),
                        label: Text(l.saveAttendanceBtn),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildContractorCard({
    required Map<String, dynamic> contractor,
    required String name,
    required _ContractorDraft draft,
    required bool isExpanded,
    required bool canEdit,
    required bool isAdmin,
    required bool isWide,
  }) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final hasCount = draft.total > 0;

    return AppCard(
      padding: EdgeInsets.zero,
      borderColor: hasCount ? cs.primary.withValues(alpha: 0.5) : null,
      child: Column(
        children: [
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedContractors.remove(name);
                } else {
                  _expandedContractors.add(name);
                }
              });
            },
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: AppMotion.resolve(context, AppMotion.fast),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: hasCount
                          ? cs.primary.withValues(alpha: 0.12)
                          : AppTheme.secondarySurfaceColor(context),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      l.totalCrewCount(draft.total),
                      style: AppTheme.tabular(
                        TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: hasCount ? cs.primary : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  if (isAdmin)
                    IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      tooltip: l.delete,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: cs.error,
                      ),
                      onPressed: () => _confirmDeleteContractor(contractor),
                    ),
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0.0,
                    duration: AppMotion.resolve(context, AppMotion.fast),
                    curve: AppMotion.decelerate,
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SmoothExpandable(
            expanded: isExpanded,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  _buildTradesGrid(draft, canEdit, isWide, l),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: ValueKey('note_$name'),
                    initialValue: draft.workDescription,
                    enabled: canEdit,
                    onChanged: (v) {
                      draft.workDescription = v;
                      _persistDrafts();
                    },
                    decoration: InputDecoration(
                      labelText: l.workNotesOptionalHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTradesGrid(
    _ContractorDraft draft,
    bool canEdit,
    bool isWide,
    AppLocalizations l,
  ) {
    final fields = [
      (
        l.tradeHelpers,
        draft.labourers.toDouble(),
        (double v) {
          setState(() => draft.labourers = v.round());
          _persistDrafts();
        },
      ),
      (
        l.tradeMasons,
        draft.mistris.toDouble(),
        (double v) {
          setState(() => draft.mistris = v.round());
          _persistDrafts();
        },
      ),
      (
        l.tradeEarthwork,
        draft.maatiKata.toDouble(),
        (double v) {
          setState(() => draft.maatiKata = v.round());
          _persistDrafts();
        },
      ),
      (
        l.tradeCentering,
        draft.santras.toDouble(),
        (double v) {
          setState(() => draft.santras = v.round());
          _persistDrafts();
        },
      ),
    ];

    if (isWide) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: StepperCounterTile(
                  label: fields[0].$1,
                  value: fields[0].$2,
                  unit: '',
                  quickIncrements: const [5, 10],
                  onChanged: canEdit ? fields[0].$3 : (_) {},
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StepperCounterTile(
                  label: fields[1].$1,
                  value: fields[1].$2,
                  unit: '',
                  quickIncrements: const [5, 10],
                  onChanged: canEdit ? fields[1].$3 : (_) {},
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StepperCounterTile(
                  label: fields[2].$1,
                  value: fields[2].$2,
                  unit: '',
                  quickIncrements: const [5, 10],
                  onChanged: canEdit ? fields[2].$3 : (_) {},
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StepperCounterTile(
                  label: fields[3].$1,
                  value: fields[3].$2,
                  unit: '',
                  quickIncrements: const [5, 10],
                  onChanged: canEdit ? fields[3].$3 : (_) {},
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      children: fields
          .map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: StepperCounterTile(
                label: f.$1,
                value: f.$2,
                unit: '',
                quickIncrements: const [5, 10],
                onChanged: canEdit ? f.$3 : (_) {},
              ),
            ),
          )
          .toList(),
    );
  }
}

class _ContractorDraft {
  final String contractorName;
  int labourers;
  int mistris;
  int maatiKata;
  int santras;
  String workDescription;

  _ContractorDraft({
    required this.contractorName,
    this.labourers = 0,
    this.mistris = 0,
    this.maatiKata = 0,
    this.santras = 0,
    this.workDescription = '',
  });

  int get total => labourers + mistris + maatiKata + santras;
  bool get hasContent => total > 0 || workDescription.trim().isNotEmpty;

  void reset() {
    labourers = 0;
    mistris = 0;
    maatiKata = 0;
    santras = 0;
    workDescription = '';
  }

  Map<String, dynamic> toJson() => {
    'contractor_name': contractorName,
    'labourers_count': labourers,
    'mistris_count': mistris,
    'maati_kata_count': maatiKata,
    'santras_count': santras,
    'work_description': workDescription.trim(),
  };
}

class _ContractorRollupSheet extends StatefulWidget {
  const _ContractorRollupSheet();

  @override
  State<_ContractorRollupSheet> createState() => _ContractorRollupSheetState();
}

class _ContractorRollupSheetState extends State<_ContractorRollupSheet> {
  String _selectedRange = 'week';
  bool _isLoading = true;
  String? _errorText;
  List<Map<String, dynamic>> _rollupData = [];

  @override
  void initState() {
    super.initState();
    _fetchRollup();
  }

  Future<void> _fetchRollup() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
    });
    try {
      final res = await apiClient.get(
        '/attendance/contractors-rollup?range=$_selectedRange',
      );
      if (mounted) {
        setState(() {
          _rollupData = res.data is List
              ? (res.data as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
              : [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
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
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.contractorSummaryTitle,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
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
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children:
                  [
                    ('today', l.rollupPeriodToday),
                    ('week', l.rollupPeriodWeek),
                    ('month', l.rollupPeriodMonth),
                  ].map((pair) {
                    return ChoiceChip(
                      label: Text(pair.$2),
                      selected: _selectedRange == pair.$1,
                      onSelected: (sel) {
                        if (sel) {
                          setState(() => _selectedRange = pair.$1);
                          _fetchRollup();
                        }
                      },
                    );
                  }).toList(),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: _isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _errorText != null
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _errorText!,
                        style: TextStyle(color: cs.error),
                      ),
                    )
                  : _rollupData.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l.noContractorsYet,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: _rollupData.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final c = _rollupData[i];
                        final name = (c['contractor_name'] ?? '').toString();
                        final total =
                            (c['total_workers'] as num?)?.toInt() ?? 0;
                        final helpers = c['total_labourers'] ?? 0;
                        final masons = c['total_mistris'] ?? 0;
                        final earth = c['total_maati_kata'] ?? 0;
                        final center = c['total_santras'] ?? 0;

                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: AppTheme.cardDecoration(
                            context,
                            radius: 10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    l.totalWorkerDays(total),
                                    style: AppTheme.tabular(
                                      TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${l.tradeHelpers}: $helpers · ${l.tradeMasons}: $masons · ${l.tradeEarthwork}: $earth · ${l.tradeCentering}: $center',
                                style: AppTheme.tabular(
                                  TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
