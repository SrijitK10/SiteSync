import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../services/api_client.dart';
import '../services/file_export.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/drawn_app_icon.dart';
import '../widgets/desktop_section_shell.dart';
import 'flat_tasks_screen.dart';
import 'project_dashboard_screen.dart';

class ActivityEvent {
  final DateTime timestamp;
  final String action;
  final String userName;
  final String taskTitle;
  final String projectName;
  final String flatNumber;
  final bool isCompletion;
  final String projectId;
  final String flatId;

  ActivityEvent({
    required this.timestamp,
    required this.action,
    required this.userName,
    required this.taskTitle,
    required this.projectName,
    required this.flatNumber,
    required this.isCompletion,
    required this.projectId,
    required this.flatId,
  });
}

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _isLoading = true;
  String? _errorMessage;

  // View Switcher for Admins: Control Tower vs Activity Audit Stream
  bool _isControlTowerView = true;

  // Control Tower state
  List<Map<String, dynamic>> _projectCards = [];
  List<Map<String, dynamic>> _approvalInbox = [];
  List<Map<String, dynamic>> _milestoneCalendar = [];
  Map<String, dynamic> _summary = {};

  String _approvalFilter = 'all'; // all, material_request, invoice_mismatch, task_blocker
  bool _showMilestonesTab = false; // toggle between Approval Inbox and Milestone Calendar

  // Phase 6: Daily AI Digest & Report state
  Map<String, dynamic>? _latestDailyDigest;
  bool _isDigestExpanded = false;
  bool _isDownloadingReport = false;

  // Preserved Activity Log state
  List<ActivityEvent> _activityLog = [];
  Map<String, List<Map<String, dynamic>>> _pendingTasksByProject = {};

  void _navigateToFlatTasks(String projectId, String flatId, String flatNumber) {
    if (projectId.isEmpty || flatId.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FlatTasksScreen(
          projectId: projectId,
          flatId: flatId,
          flatNumber: flatNumber,
        ),
      ),
    );
  }

  void _navigateToProjectDashboard(Map<String, dynamic> project) {
    final projId = (project['project_id'] ?? project['id'] ?? '').toString();
    if (projId.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProjectDashboardScreen(
          projectId: projId,
          projectName: project['project_name'] ?? project['name'],
          projectLocation: project['location'],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final user = ref.read(authProvider).currentUser;
    final isAdmin = user?.role.isAdmin ?? false;

    try {
      final futures = <Future<dynamic>>[
        apiClient.get('/tasks/global/all'),
      ];

      if (isAdmin) {
        futures.add(
          apiClient
              .get('/dashboard/control-tower')
              .then<dynamic>((r) => r, onError: (_) => null),
        );
        futures.add(
          apiClient
              .get('/notifications/daily-digest/latest')
              .then<dynamic>((r) => r, onError: (_) => null),
        );
      }

      final results = await Future.wait(futures);

      if (!mounted) return;

      // Safely parse JSON/Map payload from any response type (Map, List, JSON String, or empty "")
      Map<String, dynamic>? parseMap(dynamic raw) {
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

      // 1. Process Activity log from tasks
      final taskRes = results[0];
      dynamic rawTasks = taskRes?.data;
      if (rawTasks is String && rawTasks.trim().isNotEmpty) {
        try {
          rawTasks = jsonDecode(rawTasks);
        } catch (_) {}
      }
      if (rawTasks is List) {
        _processTaskData(
          rawTasks
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(),
        );
      }

      // 2. Process Control Tower payload if Admin
      if (isAdmin && results.length > 1 && results[1] != null) {
        final ctData = parseMap(results[1].data);
        if (ctData != null) {
          setState(() {
            _summary = ctData['summary'] is Map
                ? Map<String, dynamic>.from(ctData['summary'] as Map)
                : {};
            _projectCards = ctData['projects'] is List
                ? (ctData['projects'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
                : [];
            _approvalInbox = ctData['approval_inbox'] is List
                ? (ctData['approval_inbox'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
                : [];
            _milestoneCalendar = ctData['milestone_calendar'] is List
                ? (ctData['milestone_calendar'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
                : [];
          });
        }
      }

      // 3. Process Daily AI Digest if Admin
      if (isAdmin && results.length > 2 && results[2] != null) {
        final digestData = parseMap(results[2].data);
        if (digestData != null && mounted) {
          setState(() {
            _latestDailyDigest = digestData;
          });
        }
      }

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (isUnauthorizedError(e)) {
        await ref.read(authProvider.notifier).logout();
        if (mounted) {
          setState(() {
            _errorMessage = 'Your session has expired. Please sign in again.';
            _isLoading = false;
          });
        }
        return;
      }

      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _downloadWeeklyCompanyReport() async {
    if (_isDownloadingReport) return;
    setState(() => _isDownloadingReport = true);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 12),
            Text('Compiling weekly company Excel workbook...'),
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
        final fileName = 'SiteSync_Weekly_Company_Report_$dateStr.xlsx';

        await exportFile(
          bytes: Uint8List.fromList(response.data!),
          fileName: fileName,
          shareText: 'SiteSync Weekly Company Executive Portfolio Report ($dateStr)',
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✓ $fileName saved/shared successfully!'),
              backgroundColor: Colors.green.shade700,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to download report: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDownloadingReport = false);
      }
    }
  }

  void _processTaskData(List<Map<String, dynamic>> tasks) {
    final List<ActivityEvent> log = [];
    final Map<String, List<Map<String, dynamic>>> pending = {};

    for (var task in tasks) {
      final projectName = task['project']?['name']?.toString() ?? 'Unknown Project';
      final flatNumber = task['flat']?['flat_number']?.toString() ?? '-';
      final projectId = task['project']?['id']?.toString() ?? '';
      final flatId = task['flat']?['id']?.toString() ?? '';
      final taskTitle = task['title']?.toString() ?? 'Untitled Task';
      final status = task['status']?.toString() ?? 'todo';
      final createdBy = task['createdBy']?['name']?.toString() ?? 'Unknown User';
      final assignee = task['assignee']?['name']?.toString() ?? 'Unknown User';
      final completedBy = task['completedBy']?['name']?.toString() ?? assignee;

      // Created Event
      if (task['created_at'] != null) {
        try {
          final createdAt = DateTime.parse(task['created_at'].toString());
          log.add(
            ActivityEvent(
              timestamp: createdAt,
              action: 'Task Added',
              userName: createdBy,
              taskTitle: taskTitle,
              projectName: projectName,
              flatNumber: flatNumber,
              isCompletion: false,
              projectId: projectId,
              flatId: flatId,
            ),
          );
        } catch (_) {}
      }

      // Completed Event
      if (status == 'completed' && task['completed_at'] != null) {
        try {
          final completedAt = DateTime.parse(task['completed_at'].toString());
          log.add(
            ActivityEvent(
              timestamp: completedAt,
              action: 'Task Completed',
              userName: completedBy,
              taskTitle: taskTitle,
              projectName: projectName,
              flatNumber: flatNumber,
              isCompletion: true,
              projectId: projectId,
              flatId: flatId,
            ),
          );
        } catch (_) {}
      }

      if (status != 'completed') {
        pending.putIfAbsent(projectName, () => []).add(task);
      }
    }

    log.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    if (mounted) {
      setState(() {
        _activityLog = log;
        _pendingTasksByProject = pending;
      });
    }
  }

  // ── Unified Approval Inbox Actions ──

  Future<void> _approveMaterialRequest(Map<String, dynamic> item) async {
    final reqId = item['id'].toString();
    try {
      await apiClient.patch('/materials/requests/$reqId/status', data: {'status': 'approved'});
      setState(() {
        _approvalInbox.removeWhere((i) => i['id'] == item['id']);
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✓ Approved ${item['title']} and generated PO'),
            backgroundColor: AppTheme.success,
            action: SnackBarAction(
              label: 'Share PO',
              textColor: Colors.white,
              onPressed: () {
                final poNumber = item['data']?['po_number'] ?? 'PO-$reqId';
                Share.share('📋 Purchase Order $poNumber for ${item['title']} has been approved for delivery.');
              },
            ),
          ),
        );
      }
      _fetchData();
    } catch (e) {
      debugPrint('Error approving material request: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to approve request: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showRejectDialog(Map<String, dynamic> item) {
    final noteController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reject ${item['title']}'),
        content: TextField(
          controller: noteController,
          decoration: const InputDecoration(
            labelText: 'Reason for rejection *',
            hintText: 'e.g. Rate too high, duplicate request, wrong spec',
            border: OutlineInputBorder(),
          ),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                if (item['type'] == 'material_request') {
                  await apiClient.patch('/materials/requests/${item['id']}/status', data: {
                    'status': 'rejected',
                    'notes': noteController.text.trim(),
                  });
                } else if (item['type'] == 'invoice_mismatch') {
                  await apiClient.patch('/materials/invoices/${item['id']}/payment-status', data: {
                    'payment_status': 'disputed',
                  });
                }
                setState(() {
                  _approvalInbox.removeWhere((i) => i['id'] == item['id']);
                });
                _fetchData();
              } catch (e) {
                debugPrint('Error rejecting item: $e');
              }
            },
            child: const Text('Confirm Reject'),
          ),
        ],
      ),
    );
  }

  void _showTransferInsteadDialog(Map<String, dynamic> item) {
    final data = item['data'] is Map ? Map<String, dynamic>.from(item['data'] as Map) : <String, dynamic>{};
    final arb = data['arbitrage_suggestion'] is Map ? Map<String, dynamic>.from(data['arbitrage_suggestion'] as Map) : null;
    final siblingName = arb?['sibling_project_name'] ?? 'Sibling Site';
    final surplusQty = arb?['surplus_qty'] ?? arb?['available_qty'] ?? 0;
    final unit = arb?['unit'] ?? 'units';
    final recommendation = arb?['recommendation'] ?? 'Surplus stock detected at sibling project.';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.swap_horiz, color: Colors.blue),
            SizedBox(width: 8),
            Text('Transfer Instead (Arbitrage)'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Item: ${item['title']}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text('Destination Site: ${item['project_name']}'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 15, color: Colors.blue),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Surplus at: $siblingName',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.blue),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Available Surplus: $surplusQty $unit'),
                  const SizedBox(height: 6),
                  Text(
                    recommendation,
                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Dismiss'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.blue.shade700),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final reqId = item['id'];
                final resp = await apiClient.post('/materials/requests/$reqId/arbitrage-transfer');
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(resp.data?['message'] ?? 'Inter-site transfer successfully initiated!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                  _fetchData();
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Failed to initiate transfer: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            icon: const Icon(Icons.swap_horiz, size: 16),
            label: Text('Transfer from $siblingName'),
          ),
        ],
      ),
    );
  }

  Color _parseAccentColor(String? hex) {
    if (hex == null || hex.isEmpty) return const Color(0xFF1E3A8A);
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('0xFF$clean'));
    } catch (_) {
      return const Color(0xFF1E3A8A);
    }
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  // ── CONTROL TOWER VIEW BUILDERS ──

  Widget _buildSummaryStrip(bool isDark) {
    final activeSites = _summary['total_active_sites'] ?? _projectCards.length;
    final criticalSites = _summary['critical_sites_count'] ?? 0;
    final atRiskSites = _summary['at_risk_sites_count'] ?? 0;
    final pendingApprovals = _summary['pending_approvals_count'] ?? _approvalInbox.length;
    final workersToday = _summary['total_workers_today'] ?? 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF142238) : Colors.white,
        border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                // View Switcher: Control Tower vs Activity Log
                Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F1A2A) : const Color(0xFFEEF2F7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      _buildViewTabButton(true, 'Control Tower'),
                      _buildViewTabButton(false, 'Activity Log'),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: _isDownloadingReport
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.table_chart_outlined, size: 16),
                  label: const Text('Weekly Excel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    minimumSize: const Size(0, 36),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: _isDownloadingReport ? null : _downloadWeeklyCompanyReport,
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  icon: const Icon(Icons.refresh, size: 18),
                  onPressed: _fetchData,
                  tooltip: 'Refresh Portfolio',
                ),
              ],
            ),
          ),
          if (_isControlTowerView) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildMetricPill(
                    icon: Icons.domain,
                    label: 'Active Sites',
                    value: '$activeSites',
                    color: AppTheme.primary,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  if (criticalSites > 0) ...[
                    _buildMetricPill(
                      icon: Icons.warning_amber_rounded,
                      label: 'Critical Sites',
                      value: '$criticalSites',
                      color: Colors.red,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (atRiskSites > 0) ...[
                    _buildMetricPill(
                      icon: Icons.error_outline,
                      label: 'At-Risk Sites',
                      value: '$atRiskSites',
                      color: Colors.amber.shade800,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 8),
                  ],
                  _buildMetricPill(
                    icon: Icons.approval,
                    label: 'Pending Approvals',
                    value: '$pendingApprovals',
                    color: pendingApprovals > 0 ? Colors.orange : Colors.teal,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildMetricPill(
                    icon: Icons.groups_outlined,
                    label: "Today's On-Site Crew",
                    value: '$workersToday',
                    color: Colors.blue.shade700,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildViewTabButton(bool isControlTower, String label) {
    final isSelected = _isControlTowerView == isControlTower;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => setState(() => _isControlTowerView = isControlTower),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? (isDark ? const Color(0xFF203250) : Colors.white) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected ? [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4)] : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? AppTheme.accent : (isDark ? Colors.white60 : Colors.black54),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricPill({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87),
          ),
          Text(
            value,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  // Section 1: Health-Sorted Active Projects Strip
  Widget _buildHealthSortedProjectsStrip(bool isDark) {
    if (_projectCards.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Icon(Icons.speed, size: 18, color: AppTheme.primary),
              const SizedBox(width: 8),
              const Text(
                'Health-Sorted Active Sites',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 6),
              Text(
                '(Auto-Ranked by Urgency Score)',
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 215,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            itemCount: _projectCards.length,
            itemBuilder: (ctx, i) {
              final proj = _projectCards[i];
              final name = proj['project_name'] ?? 'Project';
              final location = proj['location'] ?? '';
              final health = proj['health_status'] ?? 'healthy';
              final urgencyScore = proj['urgency_score'] ?? 0;
              final overdue = proj['overdue_tasks_count'] ?? 0;
              final blockers = proj['open_blockers_count'] ?? 0;
              final redStock = proj['red_stock_count'] ?? 0;
              final pendingPos = proj['pending_pos_count'] ?? 0;
              final crewTotal = proj['today_crew_total'] ?? 0;
              final completion = proj['completion_percentage'] ?? 0;
              final accentColor = _parseAccentColor(proj['accent_color']);

              Color healthBg = Colors.green.withValues(alpha: 0.15);
              Color healthFg = Colors.green;
              String healthText = 'HEALTHY';

              if (health == 'critical') {
                healthBg = Colors.red.withValues(alpha: 0.15);
                healthFg = Colors.red;
                healthText = 'CRITICAL';
              } else if (health == 'at_risk') {
                healthBg = Colors.amber.withValues(alpha: 0.15);
                healthFg = Colors.amber.shade800;
                healthText = 'AT RISK';
              }

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: health == 'critical'
                        ? Colors.red.withValues(alpha: 0.6)
                        : (isDark ? Colors.white12 : Colors.black12),
                    width: health == 'critical' ? 2 : 1,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _navigateToProjectDashboard(proj),
                  child: Container(
                    width: 290,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Accent color top tag + Status badge
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: healthBg,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                healthText,
                                style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: healthFg),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              'Urgency: $urgencyScore',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: healthFg,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),

                        // Project Name & Location
                        Text(
                          name,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (location.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            location,
                            style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 8),

                        // Progress Bar & Percentage
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: completion / 100.0,
                                  backgroundColor: isDark ? Colors.white12 : Colors.grey.shade200,
                                  color: accentColor,
                                  minHeight: 5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$completion%',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Risk summary chips
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            if (overdue > 0)
                              _buildMiniBadge('$overdue Overdue', Colors.red, isDark),
                            if (blockers > 0)
                              _buildMiniBadge('$blockers Blockers', Colors.deepOrange, isDark),
                            if (redStock > 0)
                              _buildMiniBadge('$redStock Out of Stock', Colors.red.shade700, isDark),
                            if (pendingPos > 0)
                              _buildMiniBadge('$pendingPos Pending PO', Colors.blue, isDark),
                            _buildMiniBadge('$crewTotal on-site crew', Colors.blueGrey, isDark),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMiniBadge(String text, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  // Section 2 & 3: Unified Approval Inbox & Master Milestone Calendar
  Widget _buildInboxAndMilestonesSection(bool isDark, {bool isExpanded = true}) {
    final filteredInbox = _approvalInbox.where((item) {
      if (_approvalFilter != 'all' && item['type'] != _approvalFilter) {
        return false;
      }
      return true;
    }).toList();

    final subContent = _showMilestonesTab
        ? _buildMilestoneCalendarView(isDark, isExpanded: isExpanded)
        : _buildApprovalInboxView(filteredInbox, isDark, isExpanded: isExpanded);

    return Column(
      children: [
        // Tab switcher: Approval Inbox vs Milestone Calendar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              ChoiceChip(
                selected: !_showMilestonesTab,
                label: Text(
                  'Approvals (${_approvalInbox.length})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                onSelected: (val) {
                  if (val) setState(() => _showMilestonesTab = false);
                },
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                selected: _showMilestonesTab,
                label: Text(
                  'Milestones (${_milestoneCalendar.length})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                onSelected: (val) {
                  if (val) setState(() => _showMilestonesTab = true);
                },
              ),
            ],
          ),
        ),

        // Sub-content
        if (isExpanded) Expanded(child: subContent) else subContent,
      ],
    );
  }

  Widget _buildApprovalInboxView(List<Map<String, dynamic>> items, bool isDark, {bool isExpanded = true}) {
    final listContent = items.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.done_all, size: 54, color: isDark ? Colors.white24 : Colors.black26),
                  const SizedBox(height: 12),
                  const Text(
                    'All cross-site approvals cleared',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'No pending material requests, flagged invoices, or open blockers',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          )
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            shrinkWrap: !isExpanded,
            physics: isExpanded ? null : const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (ctx, i) {
              final item = items[i];
              final type = item['type'] ?? 'material_request';
              final title = item['title'] ?? '';
              final subtitle = item['subtitle'] ?? '';
              final projectName = item['project_name'] ?? 'Project';
              final accentColor = _parseAccentColor(item['accent_color']);
              final urgency = (item['urgency'] ?? 'medium').toString();
              final created = item['created_at'] != null
                  ? DateFormat('dd MMM, hh:mm a').format(DateTime.parse(item['created_at'].toString()))
                  : '';

              IconData typeIcon = Icons.shopping_cart;
              Color typeColor = Colors.blue;
              String typeLabel = 'PO Requisition';

              if (type == 'invoice_mismatch') {
                typeIcon = Icons.receipt_long;
                typeColor = Colors.amber.shade800;
                typeLabel = 'Invoice Mismatch';
              } else if (type == 'task_blocker') {
                typeIcon = Icons.report_problem;
                typeColor = Colors.red;
                typeLabel = 'Task Blocker';
              }

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: urgency == 'urgent'
                        ? Colors.red.withValues(alpha: 0.5)
                        : (isDark ? Colors.white12 : Colors.black12),
                    width: urgency == 'urgent' ? 1.5 : 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top Row: Project tag with accent color + Type chip + Urgency
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: accentColor.withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  projectName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: accentColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: typeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(typeIcon, size: 12, color: typeColor),
                                const SizedBox(width: 4),
                                Text(
                                  typeLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: typeColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          Text(
                            created,
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white54 : Colors.black45,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Title & Subtitle
                      Text(
                        title,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                      ],
                      const Divider(height: 18),

                      // 1-Tap Direct Action Row (wrapped to prevent overflow)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (type == 'material_request') ...[
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red,
                                side: const BorderSide(color: Colors.red),
                                minimumSize: const Size(0, 34),
                              ),
                              onPressed: () => _showRejectDialog(item),
                              child: const Text('Reject', style: TextStyle(fontSize: 12)),
                            ),
                            Builder(
                              builder: (ctx) {
                                final rawData = item['data'];
                                final arbData = (rawData is Map && rawData['arbitrage_suggestion'] is Map)
                                    ? Map<String, dynamic>.from(rawData['arbitrage_suggestion'] as Map)
                                    : null;
                                final hasArb = arbData != null && arbData['sibling_project_name'] != null;
                                return OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: hasArb ? Colors.white : Colors.blue.shade700,
                                    backgroundColor: hasArb ? Colors.blue.shade600 : null,
                                    side: BorderSide(color: hasArb ? Colors.blue.shade700 : Colors.blue.shade300),
                                    minimumSize: const Size(0, 34),
                                  ),
                                  onPressed: () => _showTransferInsteadDialog(item),
                                  icon: const Icon(Icons.swap_horiz, size: 15),
                                  label: Text(
                                    hasArb
                                        ? 'Transfer from ${arbData['sibling_project_name']}'
                                        : 'Transfer Instead',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                );
                              },
                            ),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.success,
                                minimumSize: const Size(0, 34),
                              ),
                              onPressed: () => _approveMaterialRequest(item),
                              icon: const Icon(Icons.check, size: 16),
                              label: const Text(
                                'Approve & Gen PO',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ] else if (type == 'invoice_mismatch') ...[
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red,
                                side: const BorderSide(color: Colors.red),
                                minimumSize: const Size(0, 34),
                              ),
                              onPressed: () => _showRejectDialog(item),
                              child: const Text('Dispute', style: TextStyle(fontSize: 12)),
                            ),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.teal,
                                minimumSize: const Size(0, 34),
                              ),
                              onPressed: () async {
                                await apiClient.patch(
                                  '/materials/invoices/${item['id']}/payment-status',
                                  data: {'payment_status': 'paid'},
                                );
                                setState(() {
                                  _approvalInbox.removeWhere((i) => i['id'] == item['id']);
                                });
                                _fetchData();
                              },
                              icon: const Icon(Icons.check, size: 16),
                              label: const Text('Approve Payment', style: TextStyle(fontSize: 12)),
                            ),
                          ] else if (type == 'task_blocker') ...[
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.deepOrange,
                                minimumSize: const Size(0, 34),
                              ),
                              onPressed: () {
                                _navigateToFlatTasks(
                                  item['project_id'],
                                  item['data']?['flat_id'] ?? '',
                                  item['data']?['flat']?['flat_number'] ?? '-',
                                );
                              },
                              icon: const Icon(Icons.arrow_forward, size: 16),
                              label: const Text('Resolve on Site', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );

    return Column(
      children: [
        // Filter bar for inbox items
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildInboxFilterChip('all', 'All (${_approvalInbox.length})'),
                const SizedBox(width: 6),
                _buildInboxFilterChip(
                  'material_request',
                  'POs (${_approvalInbox.where((i) => i['type'] == 'material_request').length})',
                ),
                const SizedBox(width: 6),
                _buildInboxFilterChip(
                  'invoice_mismatch',
                  'Invoices (${_approvalInbox.where((i) => i['type'] == 'invoice_mismatch').length})',
                ),
                const SizedBox(width: 6),
                _buildInboxFilterChip(
                  'task_blocker',
                  'Blockers (${_approvalInbox.where((i) => i['type'] == 'task_blocker').length})',
                ),
              ],
            ),
          ),
        ),

        if (isExpanded) Expanded(child: listContent) else listContent,
      ],
    );
  }

  Widget _buildInboxFilterChip(String value, String label) {
    final isSelected = _approvalFilter == value;
    return ChoiceChip(
      selected: isSelected,
      label: Text(
        label,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
      onSelected: (val) {
        if (val) setState(() => _approvalFilter = value);
      },
    );
  }

  // Section 3: Master Milestone Calendar View
  Widget _buildMilestoneCalendarView(bool isDark, {bool isExpanded = true}) {
    if (_milestoneCalendar.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 36),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.calendar_month, size: 54, color: isDark ? Colors.white24 : Colors.black26),
              const SizedBox(height: 12),
              const Text('No milestones scheduled across active sites', style: TextStyle(fontSize: 14)),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      shrinkWrap: !isExpanded,
      physics: isExpanded ? null : const NeverScrollableScrollPhysics(),
      itemCount: _milestoneCalendar.length,
      itemBuilder: (ctx, i) {
        final m = _milestoneCalendar[i];
        final title = m['title'] ?? 'Milestone';
        final projectName = m['project_name'] ?? 'Project';
        final accentColor = _parseAccentColor(m['accent_color']);
        final status = m['status'] ?? 'pending';
        final hasCollision = m['has_collision'] == true;
        final targetDate = m['target_date'] != null
            ? DateFormat('dd MMM yyyy').format(DateTime.parse(m['target_date'].toString()))
            : 'No target date';

        Color statusColor = Colors.teal;
        if (status == 'completed') statusColor = AppTheme.success;
        if (status == 'pending') statusColor = Colors.amber.shade800;

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: hasCollision ? Colors.red.withValues(alpha: 0.6) : (isDark ? Colors.white12 : Colors.black12),
              width: hasCollision ? 1.8 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // Project accent circle
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),

                // Milestone Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            projectName,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: accentColor,
                            ),
                          ),
                          if (hasCollision) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                '⚠ Schedule Collision',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.event, size: 13, color: AppTheme.textSecondary),
                          const SizedBox(width: 4),
                          Text(
                            'Target: $targetDate',
                            style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Status Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    status.toString().toUpperCase(),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── PRESERVED ACTIVITY AUDIT LOG VIEW ──

  Widget _buildActivityTile(BuildContext context, ActivityEvent event) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color cardColor = isDark ? const Color(0xFF1E1E2C) : Colors.white;
    final theme = Theme.of(context);
    final Color accentColor = event.isCompletion ? AppTheme.success : theme.colorScheme.primary;
    final Color secondaryColor = isDark ? const Color(0xFFA7B5CB) : const Color(0xFF66758B);

    Widget tileContent = Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    style: AppTheme.body.copyWith(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 15,
                      height: 1.4,
                    ),
                    children: [
                      TextSpan(
                        text: '${event.userName} ',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextSpan(
                        text: event.isCompletion ? 'completed ' : 'added ',
                      ),
                      TextSpan(
                        text: event.taskTitle,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(Icons.apartment, size: 14, color: secondaryColor),
                    const SizedBox(width: 4),
                    Text(
                      'Flat ${event.flatNumber}  •  ',
                      style: AppTheme.body.copyWith(color: secondaryColor, fontSize: 13),
                    ),
                    DrawnAppIcon(
                      kind: DrawnAppIconKind.projects,
                      size: 15,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        event.projectName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body.copyWith(color: secondaryColor, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (isWindowsDesktop) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppTheme.buildGlassContainer(
          context,
          radius: 16,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _navigateToFlatTasks(event.projectId, event.flatId, event.flatNumber),
              child: tileContent,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.05),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _navigateToFlatTasks(event.projectId, event.flatId, event.flatNumber),
          child: tileContent,
        ),
      ),
    );
  }

  Widget _buildActivityLog() {
    if (_activityLog.isEmpty) {
      return const Center(child: Text('No recent activity.'));
    }

    final Map<String, List<ActivityEvent>> groupedEvents = {};
    for (var event in _activityLog) {
      final dateStr = _formatDate(event.timestamp);
      groupedEvents.putIfAbsent(dateStr, () => []).add(event);
    }

    final List<Widget> listItems = [];
    for (final dateStr in groupedEvents.keys) {
      listItems.add(
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 12, left: 4),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                dateStr,
                style: AppTheme.heading.copyWith(
                  fontSize: 15,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      );

      for (final event in groupedEvents[dateStr]!) {
        listItems.add(_buildActivityTile(context, event));
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: listItems.length,
      itemBuilder: (context, index) => listItems[index],
    );
  }

  Widget _buildPendingTasks() {
    if (_pendingTasksByProject.isEmpty) {
      return const Center(child: Text('No pending tasks.'));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color secondaryColor = isDark ? const Color(0xFFA7B5CB) : const Color(0xFF66758B);
    final projectNames = _pendingTasksByProject.keys.toList()..sort();

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: projectNames.length,
      itemBuilder: (context, index) {
        final projectName = projectNames[index];
        final tasks = _pendingTasksByProject[projectName]!;

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, bottom: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        projectName,
                        style: AppTheme.heading.copyWith(fontSize: 18),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${tasks.length} pending',
                        style: TextStyle(
                          color: AppTheme.warning,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ...tasks.map((task) {
                final taskTitle = task['title']?.toString() ?? 'Untitled';
                final flatNumber = task['flat']?['flat_number']?.toString() ?? '-';
                final projectId = task['project']?['id']?.toString() ?? '';
                final flatId = task['flat']?['id']?.toString() ?? '';
                String dateStr = '';
                if (task['created_at'] != null) {
                  try {
                    dateStr = _formatDate(DateTime.parse(task['created_at'].toString()));
                  } catch (_) {}
                }

                Widget tileContent = ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  title: Text(
                    taskTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(Icons.apartment, size: 14, color: secondaryColor),
                        const SizedBox(width: 4),
                        Text('Flat $flatNumber', style: AppTheme.body.copyWith(color: secondaryColor, fontSize: 13)),
                        if (dateStr.isNotEmpty) ...[
                          Text('  •  ', style: AppTheme.body.copyWith(color: secondaryColor, fontSize: 13)),
                          Icon(Icons.calendar_today, size: 12, color: secondaryColor),
                          const SizedBox(width: 4),
                          Text(dateStr, style: AppTheme.body.copyWith(color: secondaryColor, fontSize: 13)),
                        ],
                      ],
                    ),
                  ),
                );

                if (isWindowsDesktop) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppTheme.buildGlassContainer(
                      context,
                      radius: 16,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _navigateToFlatTasks(projectId, flatId, flatNumber),
                          child: tileContent,
                        ),
                      ),
                    ),
                  );
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E1E2C) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.05),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _navigateToFlatTasks(projectId, flatId, flatNumber),
                      child: tileContent,
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  // ── DESKTOP & MOBILE WRAPPERS ──

  Widget _buildDesktopLayout(bool isAdmin) {
    if (!isAdmin || !_isControlTowerView) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 1,
              child: AppTheme.buildGlassContainer(
                context,
                radius: 32,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                      child: Text(
                        'Activity Log',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 22,
                            ),
                      ),
                    ),
                    Expanded(child: _buildActivityLog()),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              flex: 1,
              child: AppTheme.buildGlassContainer(
                context,
                radius: 32,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                      child: Text(
                        'Pending Tasks',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 22,
                            ),
                      ),
                    ),
                    Expanded(child: _buildPendingTasks()),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DesktopSectionShell(
      title: 'Portfolio Control Tower',
      subtitle: 'Multi-site health ranking, cross-site approval inbox & master milestone calendar',
      child: Column(
        children: [
          if (_latestDailyDigest != null) _buildDailyAiDigestCard(isDark),
          _buildHealthSortedProjectsStrip(isDark),
          const SizedBox(height: 12),
          Expanded(child: _buildInboxAndMilestonesSection(isDark)),
        ],
      ),
    );
  }

  Widget _buildDailyAiDigestCard(bool isDark) {
    if (_latestDailyDigest == null) return const SizedBox.shrink();

    final title = _latestDailyDigest!['title']?.toString() ?? 'Daily AI Portfolio Briefing';
    final date = _latestDailyDigest!['date']?.toString() ?? '';
    final summary = _latestDailyDigest!['summary']?.toString() ?? '';
    final metrics = _latestDailyDigest!['metrics'] is Map
        ? Map<String, dynamic>.from(_latestDailyDigest!['metrics'] as Map)
        : <String, dynamic>{};
    final totalCrew = metrics['total_crew'] ?? 0;
    final tasksCompleted = metrics['tasks_completed'] ?? 0;
    final photosUploaded = metrics['photos_uploaded'] ?? 0;
    final openBlockers = metrics['open_blockers'] ?? 0;
    final topRisks = (_latestDailyDigest!['top_risks'] as List?)?.map((e) => e.toString()).toList() ?? [];

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14243C) : const Color(0xFFF0F6FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF2C4A70) : const Color(0xFFBFDBFE),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'AI Briefing',
                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF16324F),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (date.isNotEmpty)
                Text(
                  date,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            summary,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildDigestMiniChip(Icons.groups_outlined, '$totalCrew crew', Colors.blue, isDark),
                const SizedBox(width: 6),
                _buildDigestMiniChip(Icons.check_circle_outline, '$tasksCompleted done', Colors.green, isDark),
                const SizedBox(width: 6),
                _buildDigestMiniChip(Icons.camera_alt_outlined, '$photosUploaded photos', Colors.purple, isDark),
                if (openBlockers > 0) ...[
                  const SizedBox(width: 6),
                  _buildDigestMiniChip(Icons.warning_amber_rounded, '$openBlockers blockers', Colors.red, isDark),
                ],
              ],
            ),
          ),
          if (topRisks.isNotEmpty) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () => setState(() => _isDigestExpanded = !_isDigestExpanded),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      _isDigestExpanded ? Icons.expand_less : Icons.expand_more,
                      size: 16,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _isDigestExpanded ? 'Hide Identified Risks' : 'View Top Risks (${topRisks.length})',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.primary),
                    ),
                  ],
                ),
              ),
            ),
            if (_isDigestExpanded) ...[
              const SizedBox(height: 6),
              ...topRisks.map(
                (risk) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• ', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                      Expanded(
                        child: Text(
                          risk,
                          style: TextStyle(fontSize: 11.5, color: isDark ? Colors.red.shade200 : Colors.red.shade900),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildDigestMiniChip(IconData icon, String label, MaterialColor color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isDark ? color.shade900.withValues(alpha: 0.3) : color.shade50,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: isDark ? color.shade700 : color.shade200, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: isDark ? color.shade300 : color.shade700),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? color.shade200 : color.shade800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout(bool isAdmin) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (isAdmin && _isControlTowerView) {
      return RefreshIndicator(
        onRefresh: _fetchData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_latestDailyDigest != null) _buildDailyAiDigestCard(isDark),
              _buildHealthSortedProjectsStrip(isDark),
              const SizedBox(height: 6),
              _buildInboxAndMilestonesSection(isDark, isExpanded: false),
              const SizedBox(height: 32),
            ],
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            indicatorColor: AppTheme.primary,
            labelColor: AppTheme.primary,
            unselectedLabelColor: AppTheme.textSecondary,
            tabs: const [
              Tab(
                text: 'Activity Log',
                icon: DrawnAppIcon(kind: DrawnAppIconKind.activity),
              ),
              Tab(
                text: 'Pending Tasks',
                icon: DrawnAppIcon(kind: DrawnAppIconKind.pending),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                RefreshIndicator(
                  onRefresh: _fetchData,
                  child: _buildActivityLog(),
                ),
                RefreshIndicator(
                  onRefresh: _fetchData,
                  child: _buildPendingTasks(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AppTheme.syncWithContext(context);
    final user = ref.watch(authProvider).currentUser;
    final isAdmin = user?.role.isAdmin ?? false;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      appBar: AppBar(
        title: Image.asset(
          'assets/images/rppl.png',
          height: isWindowsDesktop ? 52 : 36,
          fit: BoxFit.contain,
        ),
        backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.surface,
        centerTitle: true,
        toolbarHeight: isWindowsDesktop ? 72 : kToolbarHeight,
        actions: [
          if (isAdmin)
            IconButton(
              icon: const Icon(Icons.admin_panel_settings, color: Colors.amber),
              onPressed: () => context.push('/super-admin'),
              tooltip: 'Super-Admin Console',
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchData,
            tooltip: 'Refresh Data',
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, color: Colors.red, size: 48),
                        const SizedBox(height: 16),
                        Text(
                          'Failed to load dashboard data:\n$_errorMessage',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(onPressed: _fetchData, child: const Text('Retry')),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      if (isAdmin)
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade700.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.amber.shade700.withValues(alpha: 0.3)),
                          ),
                          child: InkWell(
                            onTap: () => context.push('/super-admin'),
                            borderRadius: BorderRadius.circular(12),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade700,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.shield, color: Colors.white, size: 16),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Super-Admin Governance Dashboard',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      ),
                                      Text(
                                        'Material catalog & stock rates, verified vendors, orders & team permissions',
                                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.arrow_forward_ios, size: 14, color: AppTheme.textSecondary),
                              ],
                            ),
                          ),
                        ),
                      if (isAdmin) _buildSummaryStrip(isDark),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            if (constraints.maxWidth > 800 || isWindowsDesktop) {
                              return _buildDesktopLayout(isAdmin);
                            }
                            return _buildMobileLayout(isAdmin);
                          },
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
