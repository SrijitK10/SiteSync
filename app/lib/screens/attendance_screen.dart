// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/file_export.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text_field.dart';
import '../widgets/desktop_section_shell.dart';
import '../services/api_client.dart';
import '../state/auth_provider.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  final String projectId;
  const AttendanceScreen({super.key, required this.projectId});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen>
    with WidgetsBindingObserver {
  static final DateFormat _dateFormatter = DateFormat('yyyy-MM-dd');
  static final DateFormat _timeFormatter = DateFormat('hh:mm a');

  final _labourersController = TextEditingController();
  final _mistrisController = TextEditingController();
  final _maatiKataController = TextEditingController();
  final _santrasController = TextEditingController();
  final _workDescriptionController = TextEditingController();
  String? _selectedContractor;

  List<dynamic> _contractors = [];
  bool _isLoadingContractors = true;

  final List<Map<String, dynamic>> _records = [];

  bool _isExporting = false;
  bool _isSyncing = false;

  String _siteAddress = 'Loading Location...';
  String _projectName = 'Loading Project...';
  bool _isLoadingProject = true;

  String get _temporaryRosterStorageKey =>
      'attendance_temp_roster_${widget.projectId}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreTemporaryRoster();
    _loadProjectDetails();
    _fetchContractors();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _labourersController.dispose();
    _mistrisController.dispose();
    _maatiKataController.dispose();
    _santrasController.dispose();
    _workDescriptionController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _persistTemporaryRoster();
    }
  }

  Future<void> _restoreTemporaryRoster() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_temporaryRosterStorageKey);
      if (raw == null || raw.isEmpty) return;

      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      final restoredRecords = decoded
          .whereType<Map>()
          .map((record) => Map<String, dynamic>.from(record))
          .toList();

      if (!mounted) return;
      setState(() {
        _records
          ..clear()
          ..addAll(restoredRecords);
      });
    } catch (e) {
      debugPrint('Failed to restore temporary roster: $e');
    }
  }

  Future<void> _persistTemporaryRoster() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_records.isEmpty) {
        await prefs.remove(_temporaryRosterStorageKey);
        return;
      }

      await prefs.setString(
        _temporaryRosterStorageKey,
        jsonEncode(_records),
      );
    } catch (e) {
      debugPrint('Failed to persist temporary roster: $e');
    }
  }

  Future<void> _fetchContractors() async {
    try {
      final res = await apiClient.get('/contractors');
      if (mounted) {
        setState(() {
          _contractors = res.data;
          _isLoadingContractors = false;
        });
      }
    } catch (e) {
      debugPrint('Failed to load contractors: $e');
      if (mounted) setState(() => _isLoadingContractors = false);
    }
  }

  Future<void> _loadProjectDetails() async {
    try {
      // Isolating API call natively securely locked exclusively to the passed Context ID
      final res = await apiClient.get('/projects/${widget.projectId}');
      if (res.data != null) {
        setState(() {
          _projectName = res.data['name'] ?? 'Attached Project';
          _siteAddress = res.data['location'] ?? 'Location Unknown';
        });
      }
    } catch (e) {
      debugPrint('Failed to load project details: $e');
    } finally {
      if (mounted) setState(() => _isLoadingProject = false);
    }
  }

  void _addRecordLocal() {
    if (_selectedContractor == null) return;

    final labourers = int.tryParse(_labourersController.text.trim()) ?? 0;
    final mistris = int.tryParse(_mistrisController.text.trim()) ?? 0;
    final maatiKata = int.tryParse(_maatiKataController.text.trim()) ?? 0;
    final santras = int.tryParse(_santrasController.text.trim()) ?? 0;

    final workDesc = _workDescriptionController.text.trim();

    setState(() {
      _records.insert(0, {
        'contractor_name': _selectedContractor,
        'labourers_count': labourers,
        'mistris_count': mistris,
        'maati_kata_count': maatiKata,
        'santras_count': santras,
        'work_description': workDesc.isNotEmpty ? workDesc : null,
        'date': DateTime.now().toIso8601String(),
        'project': _projectName,
      });
      _selectedContractor = null;
      _labourersController.clear();
      _mistrisController.clear();
      _maatiKataController.clear();
      _santrasController.clear();
      _workDescriptionController.clear();
    });

    _persistTemporaryRoster();
  }

  void _editRecordLocal(int index) {
    final record = _records[index];
    setState(() {
      _selectedContractor = record['contractor_name'];
      _labourersController.text = record['labourers_count'].toString();
      _mistrisController.text = record['mistris_count'].toString();
      _maatiKataController.text =
          (record['maati_kata_count'] ?? 0).toString();
      _santrasController.text = (record['santras_count'] ?? 0).toString();
      _workDescriptionController.text = record['work_description'] ?? '';
      _records.removeAt(index);
    });

    _persistTemporaryRoster();
  }

  void _removeRecordLocal(int index) {
    setState(() {
      _records.removeAt(index);
    });

    _persistTemporaryRoster();
  }

  Future<void> _submitAttendanceToCloud() async {
    if (_records.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one worker first.')),
      );
      return;
    }

    setState(() => _isSyncing = true);
    try {
      final formattedRecords = _records
          .map(
            (r) => {
              'contractor_name': r['contractor_name'],
              'labourers_count': r['labourers_count'],
              'mistris_count': r['mistris_count'],
              'maati_kata_count': r['maati_kata_count'],
              'santras_count': r['santras_count'],
              'work_description': r['work_description'],
            },
          )
          .toList();

      await apiClient.post(
        '/attendance/bulk',
        data: {
          'projectId': widget.projectId,
          'siteAddress': _siteAddress,
          'records': formattedRecords,
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Roster securely synced to Database!'),
            backgroundColor: AppTheme.success,
          ),
        );
        setState(() {
          _records.clear();
          _selectedContractor = null;
          _labourersController.clear();
          _mistrisController.clear();
          _maatiKataController.clear();
          _santrasController.clear();
          _workDescriptionController.clear();
        });
        await _persistTemporaryRoster();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to sync: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  Future<void> _fetchAndExportExcel(
    String range, {
    String? startDate,
    String? endDate,
    String? contractorName,
  }) async {
    setState(() => _isExporting = true);

    try {
      String url = '/attendance?projectId=${widget.projectId}&range=$range';
      if (range == 'custom' && startDate != null && endDate != null) {
        url += '&startDate=$startDate&endDate=$endDate';
      }
      if (contractorName != null) {
        url += '&contractorName=${Uri.encodeComponent(contractorName)}';
      }
      final res = await apiClient.get(url);
      final List<dynamic> remoteRecords = List<dynamic>.from(res.data);
      remoteRecords.sort((a, b) {
        final contractorA = (a['contractor_name'] ?? 'Unknown')
            .toString()
            .trim()
            .toLowerCase();
        final contractorB = (b['contractor_name'] ?? 'Unknown')
            .toString()
            .trim()
            .toLowerCase();

        final contractorCompare = contractorA.compareTo(contractorB);
        if (contractorCompare != 0) {
          return contractorCompare;
        }

        final dateA = _parseAttendanceDateTime(a);
        final dateB = _parseAttendanceDateTime(b);

        if (dateA == null && dateB == null) return 0;
        if (dateA == null) return 1;
        if (dateB == null) return -1;
        return dateA.compareTo(dateB);
      });

      var excel = Excel.createExcel();
      Sheet sheetObject = excel['Attendance'];
      excel.setDefaultSheet('Attendance');

      sheetObject.appendRow([
        TextCellValue('Contractor'),
        TextCellValue('Labourers'),
        TextCellValue('Mistris'),
        TextCellValue('Maati Kata'),
        TextCellValue('Santras'),
        TextCellValue('Work Done'),
        TextCellValue('Mapped Project Location'),
        TextCellValue('Date'),
        TextCellValue('Time'),
        TextCellValue('Logged By'),
      ]);

      for (var r in remoteRecords) {
        final loggedAt = _parseAttendanceDateTime(r);
        final dateText = loggedAt != null
            ? _dateFormatter.format(loggedAt)
            : (r['date']?.toString() ?? '');
        final timeText = loggedAt != null
            ? _timeFormatter.format(loggedAt)
            : '';

        sheetObject.appendRow([
          TextCellValue(r['contractor_name'] ?? 'Unknown'),
          TextCellValue(r['labourers_count']?.toString() ?? '0'),
          TextCellValue(r['mistris_count']?.toString() ?? '0'),
          TextCellValue(r['maati_kata_count']?.toString() ?? '0'),
          TextCellValue(r['santras_count']?.toString() ?? '0'),
          TextCellValue(r['work_description'] ?? ''),
          TextCellValue(r['site_address'] ?? 'No Address'),
          TextCellValue(dateText),
          TextCellValue(timeText),
          TextCellValue(r['recorder']?['name'] ?? 'Unknown Admin'),
        ]);
      }

      final List<int>? fileBytes = excel.save();

      if (fileBytes != null) {
        final prefix = contractorName != null ? contractorName.replaceAll(' ', '_') : 'All_Contractors';
        final fileName =
            'Rupayan_${prefix}_${range}_Report_${DateTime.now().millisecondsSinceEpoch}.xlsx';
        await exportFile(
          bytes: Uint8List.fromList(fileBytes),
          fileName: fileName,
          shareText: 'Rupayan $range Attendance Cloud Export',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export extraction failed: $e')));
      }
      debugPrint('Export error: $e');
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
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

  Future<void> _showCustomDateRangePicker({String? contractorName}) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(
              context,
            ).colorScheme.copyWith(primary: AppTheme.primary),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final start = picked.start.toIso8601String().split('T')[0];
      final end = picked.end.toIso8601String().split('T')[0];
      _fetchAndExportExcel('custom', startDate: start, endDate: end, contractorName: contractorName);
    }
  }

  Future<void> _addContractorConfig(String name) async {
    try {
      await apiClient.post('/contractors', data: {'name': name});
      _fetchContractors();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Contractor Added')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to add contractor: $e')));
      }
    }
  }

  Future<void> _deleteContractorConfig(String id) async {
    try {
      await apiClient.delete('/contractors/$id');
      _fetchContractors();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Contractor Removed')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove contractor: $e')),
        );
      }
    }
  }

  void _showManageContractorsDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final localController = TextEditingController();
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Manage Contractors', style: AppTheme.heading),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'NEW CONTRACTOR NAME',
                      hint: 'Type here...',
                      controller: localController,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.add_circle,
                      color: AppTheme.primary,
                      size: 36,
                    ),
                    onPressed: () {
                      if (localController.text.trim().isNotEmpty) {
                        _addContractorConfig(localController.text.trim());
                        localController.clear();
                        Navigator.pop(ctx);
                        _fetchContractors();
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              Expanded(
                child: _contractors.isEmpty
                    ? const Center(child: Text('No contractors found.'))
                    : ListView.builder(
                        itemCount: _contractors.length,
                        itemBuilder: (c, i) {
                          final contractor = _contractors[i];
                          return ListTile(
                            title: Text(contractor['name']),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () {
                                _deleteContractorConfig(contractor['id']);
                                Navigator.pop(ctx);
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showExportOptions(BuildContext context) {
    String? exportContractor;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return StatefulBuilder(builder: (context, setModalState) {
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text(
                      'Download Central Database Reports',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: DropdownButtonFormField<String>(
                      value: exportContractor,
                      decoration: InputDecoration(
                        labelText: 'FILTER BY CONTRACTOR',
                        labelStyle: TextStyle(color: AppTheme.textSecondary),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: AppTheme.textSecondary),
                        ),
                        focusedBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: AppTheme.primary),
                        ),
                      ),
                      dropdownColor: AppTheme.surface,
                      style: TextStyle(color: AppTheme.textPrimary),
                      items: [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('All Contractors'),
                        ),
                        ..._contractors.map((contractor) {
                          return DropdownMenuItem<String>(
                            value: contractor['name'],
                            child: Text(contractor['name']),
                          );
                        }),
                      ],
                      onChanged: (value) {
                        setModalState(() {
                          exportContractor = value;
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    leading: Icon(Icons.sync, color: AppTheme.accent),
                    title: const Text('Export All Data (Live)'),
                    onTap: () {
                      Navigator.pop(context);
                      _fetchAndExportExcel('all', contractorName: exportContractor);
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.today, color: AppTheme.accent),
                    title: const Text('Export Daily Roster'),
                    onTap: () {
                      Navigator.pop(context);
                      _fetchAndExportExcel('daily', contractorName: exportContractor);
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.date_range, color: AppTheme.accent),
                    title: const Text('Export Weekly Roster'),
                    onTap: () {
                      Navigator.pop(context);
                      _fetchAndExportExcel('weekly', contractorName: exportContractor);
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.calendar_month, color: AppTheme.accent),
                    title: const Text('Export Monthly Complete Tracker'),
                    onTap: () {
                      Navigator.pop(context);
                      _fetchAndExportExcel('monthly', contractorName: exportContractor);
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.tune, color: AppTheme.primary),
                    title: const Text('Export Custom Date Range'),
                    onTap: () {
                      Navigator.pop(context);
                      _showCustomDateRangePicker(contractorName: exportContractor);
                    },
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  Widget _buildAttendanceForm({required bool desktop}) {
    final formContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Attendance entry',
          style: AppTheme.heading.copyWith(fontSize: desktop ? 22 : 18),
        ),
        const SizedBox(height: 8),
        Text(
          desktop
              ? _siteAddress
              : 'Stage contractor headcounts and work descriptions before syncing the roster to the database.',
          style: AppTheme.body.copyWith(
            color: AppTheme.textSecondary,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 20),
        _isLoadingContractors
            ? const LinearProgressIndicator()
            : DropdownButtonFormField<String>(
                value: _selectedContractor,
                decoration: InputDecoration(
                  labelText: 'CONTRACTOR',
                  labelStyle: TextStyle(color: AppTheme.textSecondary),
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: AppTheme.textSecondary),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: AppTheme.primary),
                  ),
                ),
                dropdownColor: AppTheme.surface,
                style: TextStyle(color: AppTheme.textPrimary),
                items: _contractors.map((contractor) {
                  return DropdownMenuItem<String>(
                    value: contractor['name'],
                    child: Text(contractor['name']),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    _selectedContractor = value;
                  });
                },
              ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: AppTextField(
                label: 'LABOURERS',
                hint: '0',
                controller: _labourersController,
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AppTextField(
                label: 'MISTRIS',
                hint: '0',
                controller: _mistrisController,
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: AppTextField(
                label: 'MAATI KATA',
                hint: '0',
                controller: _maatiKataController,
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AppTextField(
                label: 'SANTRAS',
                hint: '0',
                controller: _santrasController,
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: 'WORK DONE',
          hint: 'Describe what the contractor did today...',
          controller: _workDescriptionController,
          maxLines: desktop ? 3 : 2,
        ),
        const SizedBox(height: 16),
        AppButton(
          text: 'Add to Temporary Roster',
          onPressed: _addRecordLocal,
        ),
      ],
    );

    return desktop ? SingleChildScrollView(child: formContent) : formContent;
  }

  Widget _buildRosterPanel({required bool desktop}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Today\'s Roster',
              style: AppTheme.heading.copyWith(fontSize: desktop ? 22 : 18),
            ),
            if (_records.isNotEmpty)
              Text(
                '${_records.length} Pending Sync',
                style: const TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (desktop)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Review staged entries before sending the full roster to the backend.',
              style: AppTheme.body.copyWith(
                color: AppTheme.textSecondary,
                height: 1.45,
              ),
            ),
          ),
        if (desktop)
          Expanded(
            child: _records.isEmpty
                ? Center(
                    child: Text(
                      'No attendance recorded yet today.',
                      style: AppTheme.body.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: _records.length,
                    itemBuilder: (context, index) {
                      final record = _records[index];
                      return Card(
                        color: AppTheme.surface,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            Icons.engineering,
                            color: AppTheme.accent,
                          ),
                          title: Text(
                            record['contractor_name']!,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Labourers: ${record['labourers_count'] ?? 0} • Mistris: ${record['mistris_count'] ?? 0} • Maati Kata: ${record['maati_kata_count'] ?? 0} • Santras: ${record['santras_count'] ?? 0}',
                              ),
                              if (record['work_description'] != null &&
                                  record['work_description'].toString().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    record['work_description'],
                                    style: TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 12,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(Icons.edit, color: AppTheme.primary),
                                onPressed: () => _editRecordLocal(index),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete,
                                  color: Colors.redAccent,
                                ),
                                onPressed: () => _removeRecordLocal(index),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          )
        else
          _records.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text(
                      'No attendance recorded yet today.',
                      style: AppTheme.body.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _records.length,
                  itemBuilder: (context, index) {
                    final record = _records[index];
                    return Card(
                      color: AppTheme.surface,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(
                          Icons.engineering,
                          color: AppTheme.accent,
                        ),
                        title: Text(
                          record['contractor_name']!,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Labourers: ${record['labourers_count'] ?? 0} • Mistris: ${record['mistris_count'] ?? 0} • Maati Kata: ${record['maati_kata_count'] ?? 0} • Santras: ${record['santras_count'] ?? 0}',
                            ),
                            if (record['work_description'] != null &&
                                record['work_description'].toString().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  record['work_description'],
                                  style: TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.edit, color: AppTheme.primary),
                              onPressed: () => _editRecordLocal(index),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete,
                                color: Colors.redAccent,
                              ),
                              onPressed: () => _removeRecordLocal(index),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        const SizedBox(height: 16),
        _isSyncing
            ? const Center(child: CircularProgressIndicator())
            : AppButton(
                text: 'Submit ALL to Database',
                onPressed: _submitAttendanceToCloud,
              ),
      ],
    );
  }

  void _showCrossSiteContractorRollup(BuildContext context) {
    String selectedRange = 'today';
    bool isLoading = true;
    List<Map<String, dynamic>> rollupData = [];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (sheetCtx) {
        final content = StatefulBuilder(
          builder: (context, setSheetState) {
            void fetchRollup() async {
              setSheetState(() => isLoading = true);
              try {
                final res = await apiClient.get('/attendance/contractors-rollup?range=$selectedRange');
                if (res.data is List) {
                  setSheetState(() {
                    rollupData = (res.data as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
                    isLoading = false;
                  });
                }
              } catch (e) {
                debugPrint('Error fetching contractor rollup: $e');
                setSheetState(() => isLoading = false);
              }
            }

            if (isLoading && rollupData.isEmpty) {
              fetchRollup();
            }

            final isDark = Theme.of(context).brightness == Brightness.dark;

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
                        const Row(
                          children: [
                            Icon(Icons.analytics_outlined, color: Colors.teal),
                            SizedBox(width: 8),
                            Text(
                              'Cross-Site Contractor Rollup',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Aggregated worker-days across all active projects without double-counting',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                    const SizedBox(height: 14),

                    // Range chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildRollupRangeChip('today', 'Today', selectedRange, (val) {
                            setSheetState(() {
                              selectedRange = val;
                              isLoading = true;
                            });
                            fetchRollup();
                          }),
                          const SizedBox(width: 6),
                          _buildRollupRangeChip('weekly', 'This Week', selectedRange, (val) {
                            setSheetState(() {
                              selectedRange = val;
                              isLoading = true;
                            });
                            fetchRollup();
                          }),
                          const SizedBox(width: 6),
                          _buildRollupRangeChip('monthly', 'This Month', selectedRange, (val) {
                            setSheetState(() {
                              selectedRange = val;
                              isLoading = true;
                            });
                            fetchRollup();
                          }),
                          const SizedBox(width: 6),
                          _buildRollupRangeChip('all', 'All Time', selectedRange, (val) {
                            setSheetState(() {
                              selectedRange = val;
                              isLoading = true;
                            });
                            fetchRollup();
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    if (isLoading)
                      const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
                    else if (rollupData.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            'No attendance records found for this period.',
                            style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                          ),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 400),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: rollupData.length,
                          itemBuilder: (ctx, i) {
                            final c = rollupData[i];
                            final name = c['contractor_name'] ?? 'Contractor';
                            final totalWorkers = c['total_workers'] ?? 0;
                            final labourers = c['total_labourers'] ?? 0;
                            final mistris = c['total_mistris'] ?? 0;
                            final maatiKata = c['total_maati_kata'] ?? 0;
                            final santras = c['total_santras'] ?? 0;
                            final sitesCount = c['sites_count'] ?? 0;

                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              elevation: 1,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            name,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: Colors.teal.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '$totalWorkers workers',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.teal,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Active across $sitesCount site(s)',
                                      style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        _buildTradeBadge('Labourers: $labourers', Colors.blue, isDark),
                                        _buildTradeBadge('Mistris: $mistris', Colors.teal, isDark),
                                        _buildTradeBadge('Maati-Kata: $maatiKata', Colors.deepOrange, isDark),
                                        _buildTradeBadge('Santras: $santras', Colors.purple, isDark),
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

  Widget _buildRollupRangeChip(String value, String label, String current, Function(String) onSelect) {
    final isSelected = current == value;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
      selected: isSelected,
      onSelected: (val) {
        if (val) onSelect(value);
      },
    );
  }

  Widget _buildTradeBadge(String text, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).currentUser;
    final isAdmin = user?.role.isAdmin ?? false;

    if (isWindowsDesktop) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: _isLoadingProject
            ? const Center(child: CircularProgressIndicator())
            : DesktopSectionShell(
                title: 'Attendance Roster',
                actions: [
                  if (isAdmin)
                    OutlinedButton.icon(
                      onPressed: () => _showCrossSiteContractorRollup(context),
                      icon: const Icon(Icons.analytics_outlined),
                      label: const Text('Cross-Site Rollup'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _showManageContractorsDialog(context),
                    icon: const Icon(Icons.group_outlined),
                    label: const Text('Contractors'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _showExportOptions(context),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Reports'),
                  ),
                ],
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: DesktopSurfaceCard(
                        child: _buildAttendanceForm(desktop: true),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      flex: 5,
                      child: DesktopSurfaceCard(
                        child: _buildRosterPanel(desktop: true),
                      ),
                    ),
                  ],
                ),
              ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      // We remove the AppBar completely because it's tightly embedded inside the ProjectDashboardScreen IndexedStack natively!
      body: _isLoadingProject
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isExporting)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: CircularProgressIndicator(
                          color: AppTheme.accent,
                        ),
                      ),
                    )
                  else
                    Align(
                      alignment: Alignment.centerRight,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isAdmin)
                              TextButton.icon(
                                onPressed: () =>
                                    _showCrossSiteContractorRollup(context),
                                icon: const Icon(
                                  Icons.analytics_outlined,
                                  size: 18,
                                  color: Colors.teal,
                                ),
                                label: const Text(
                                  'Cross-Site',
                                  style: TextStyle(
                                    color: Colors.teal,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            TextButton.icon(
                              onPressed: () =>
                                  _showManageContractorsDialog(context),
                              icon: Icon(
                                Icons.group,
                                size: 18,
                                color: AppTheme.accent,
                              ),
                              label: Text(
                                'Contractors',
                                style: TextStyle(
                                  color: AppTheme.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => _showExportOptions(context),
                              icon: Icon(
                                Icons.download,
                                size: 18,
                                color: AppTheme.primary,
                              ),
                              label: Text(
                                'Reports',
                                style: TextStyle(
                                  color: AppTheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  _buildAttendanceForm(desktop: false),
                  const SizedBox(height: 16),
                  _buildRosterPanel(desktop: false),
                ],
              ),
            ),
    );
  }
}
