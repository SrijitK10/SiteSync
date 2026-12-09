import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/file_export.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/projects_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/notifications_inbox_sheet.dart';
import '../widgets/task_reminders_sheet.dart';
import 'flat_tasks_screen.dart';

class _ActivityItem {
  final String title;
  final String subtitle;
  final String projectId;
  final String projectName;
  final String flatId;
  final String flatNumber;
  final bool isCompleted;
  final DateTime timestamp;

  const _ActivityItem({
    required this.title,
    required this.subtitle,
    required this.projectId,
    required this.projectName,
    required this.flatId,
    required this.flatNumber,
    required this.isCompleted,
    required this.timestamp,
  });
}

/// Overview screen focused on active site progress, pending approvals (admins),
/// upcoming phases, recent site activity, and weekly company Excel export.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _isLoading = true;
  bool _isDownloadingReport = false;
  String? _errorMessage;

  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _projectCards = [];
  List<Map<String, dynamic>> _approvalInbox = [];
  List<Map<String, dynamic>> _milestoneCalendar = [];
  Map<String, dynamic>? _latestDailyDigest;
  List<_ActivityItem> _recentActivity = [];

  @override
  void initState() {
    super.initState();
    final initialProjects = ref.read(projectsProvider).asData?.value;
    if (initialProjects != null) {
      _applyProjectsSnapshot(initialProjects);
    }
    _fetchData();
  }

  Map<String, dynamic> _projectCardStub(Map<String, dynamic> proj) {
    final pid = (proj['id'] ?? proj['_id'] ?? '').toString();
    return {
      'project_id': pid,
      'project_name': (proj['name'] ?? 'Project').toString(),
      'location': (proj['location'] ?? '').toString(),
      'accent_color': (proj['accent_color'] ?? '#1E3A8A').toString(),
      'status': (proj['status'] ?? 'active').toString(),
      'health_status': 'healthy',
      'urgency_score': 0,
      'overdue_tasks_count': 0,
      'open_blockers_count': 0,
      'pending_pos_count': 0,
      'today_crew_total': 0,
      'total_tasks': 0,
      'completed_tasks': 0,
      'completion_percentage': 0,
      'completion_pct': 0,
      'overdue_tasks': 0,
      'open_blockers': 0,
      'workers_today': 0,
    };
  }

  void _applyProjectsSnapshot(List<Map<String, dynamic>> allProjects) {
    final activeProjects =
        allProjects.where((p) => !isProjectArchived(p)).toList();
    final activeById = <String, Map<String, dynamic>>{};
    for (final p in activeProjects) {
      final id = (p['id'] ?? p['_id'] ?? '').toString();
      if (id.isNotEmpty) activeById[id] = p;
    }

    final existingIds = <String>{};
    final updatedCards = <Map<String, dynamic>>[];
    for (final card in _projectCards) {
      final pid = (card['project_id'] ?? card['id'] ?? '').toString();
      final live = activeById[pid];
      if (live == null) continue;
      existingIds.add(pid);
      updatedCards.add({
        ...card,
        'project_name': live['name'] ?? card['project_name'],
        'location': live['location'] ?? card['location'],
        'accent_color': live['accent_color'] ?? card['accent_color'],
      });
    }

    for (final proj in activeProjects) {
      final pid = (proj['id'] ?? proj['_id'] ?? '').toString();
      if (pid.isNotEmpty && !existingIds.contains(pid)) {
        updatedCards.insert(0, _projectCardStub(proj));
      }
    }

    final updatedInbox = _approvalInbox.where((item) {
      final pid = (item['project_id'] ?? '').toString();
      return pid.isEmpty || activeById.containsKey(pid);
    }).toList();

    final updatedMilestones = _milestoneCalendar.where((m) {
      final pid = (m['project_id'] ?? '').toString();
      return pid.isEmpty || activeById.containsKey(pid);
    }).toList();

    final updatedActivity = _recentActivity.where((a) {
      return a.projectId.isEmpty || activeById.containsKey(a.projectId);
    }).toList();

    _projectCards = updatedCards;
    _approvalInbox = updatedInbox;
    _milestoneCalendar = updatedMilestones;
    _recentActivity = updatedActivity;
    _summary = {
      ..._summary,
      'total_active_sites': updatedCards.length,
      'active_projects': updatedCards.length,
      'pending_approvals_count': updatedInbox.length,
    };
  }

  Future<void> _fetchData({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) {
      setState(() {
        _isLoading = _recentActivity.isEmpty && _projectCards.isEmpty;
        _errorMessage = null;
      });
    }

    final user = ref.read(authProvider).currentUser;
    final isAdmin = user?.role.isAdmin ?? false;

    try {
      final futures = <Future<dynamic>>[apiClient.get('/tasks/global/all')];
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

      Map<String, dynamic>? parseMap(dynamic raw) {
        if (raw == null) return null;
        if (raw is Map<String, dynamic>) return raw;
        if (raw is Map) return Map<String, dynamic>.from(raw);
        if (raw is String && raw.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map) return Map<String, dynamic>.from(decoded);
          } catch (_) {}
        }
        return null;
      }

      var rawTasks = results[0]?.data;
      if (rawTasks is String && rawTasks.trim().isNotEmpty) {
        try {
          rawTasks = jsonDecode(rawTasks);
        } catch (_) {}
      }

      final activityList = <_ActivityItem>[];
      if (rawTasks is List) {
        for (final t in rawTasks.whereType<Map>()) {
          final task = Map<String, dynamic>.from(t);
          final dt = DateTime.tryParse(
            (task['updated_at'] ?? task['created_at'] ?? '').toString(),
          );
          if (dt == null) continue;
          final proj = task['project'] is Map
              ? task['project'] as Map
              : const {};
          final flat = task['flat'] is Map ? task['flat'] as Map : const {};
          final pName = (proj['name'] ?? '').toString();
          final fNum = (flat['flat_number'] ?? '').toString();
          activityList.add(
            _ActivityItem(
              title: (task['title'] ?? '').toString(),
              subtitle: fNum.isNotEmpty ? '$pName · $fNum' : pName,
              projectId: (proj['id'] ?? task['project_id'] ?? '').toString(),
              projectName: pName,
              flatId: (flat['id'] ?? task['flat_id'] ?? '').toString(),
              flatNumber: fNum,
              isCompleted: task['status'] == 'completed',
              timestamp: dt.toLocal(),
            ),
          );
        }
        activityList.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      }

      Map<String, dynamic> summary = {};
      List<Map<String, dynamic>> projects = [];
      List<Map<String, dynamic>> inbox = [];
      List<Map<String, dynamic>> milestones = [];
      Map<String, dynamic>? digest;

      if (isAdmin && results.length > 1 && results[1] != null) {
        final ctData = parseMap(results[1].data);
        if (ctData != null) {
          summary = ctData['summary'] is Map
              ? Map<String, dynamic>.from(ctData['summary'] as Map)
              : {};
          projects = (ctData['projects'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          inbox = (ctData['approval_inbox'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          milestones = (ctData['milestone_calendar'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }

      if (isAdmin && results.length > 2 && results[2] != null) {
        digest = parseMap(results[2].data);
      }

      setState(() {
        _recentActivity = activityList.take(25).toList();
        _summary = summary;
        _projectCards = projects;
        _approvalInbox = inbox;
        _milestoneCalendar = milestones;
        _latestDailyDigest = digest;
        final latestProjects = ref.read(projectsProvider).asData?.value;
        if (latestProjects != null) {
          _applyProjectsSnapshot(latestProjects);
        }
        _isLoading = false;
      });
    } catch (e) {
      if (isUnauthorizedError(e)) {
        await ref.read(authProvider.notifier).logout();
        if (mounted) context.go('/login');
        return;
      }
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _downloadWeeklyReport() async {
    final l = AppLocalizations.of(context)!;
    if (_isDownloadingReport) return;
    setState(() => _isDownloadingReport = true);

    try {
      final response = await apiClient.get<List<int>>(
        '/reports/weekly-company-excel',
        options: Options(responseType: ResponseType.bytes),
      );

      if (response.data != null && response.data!.isNotEmpty) {
        final dateStr = DateFormat('yyyyMMdd').format(DateTime.now());
        final fileName = 'SiteSync_Weekly_Report_$dateStr.xlsx';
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
      if (mounted) setState(() => _isDownloadingReport = false);
    }
  }

  Future<void> _approveMaterialRequest(Map<String, dynamic> item) async {
    final l = AppLocalizations.of(context)!;
    final reqId = item['id'].toString();
    final title = (item['title'] ?? '').toString();
    final poNumber = (item['data']?['po_number'] ?? 'PO-$reqId').toString();

    final prevInbox = List<Map<String, dynamic>>.from(_approvalInbox);
    final prevSummary = Map<String, dynamic>.from(_summary);
    setState(() {
      _approvalInbox = _approvalInbox
          .where((entry) => entry['id'].toString() != reqId)
          .toList();
      _summary = {
        ..._summary,
        'pending_approvals_count': _approvalInbox.length,
      };
    });

    try {
      await apiClient.patch(
        '/materials/requests/$reqId/status',
        data: {'status': 'approved'},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${l.approvedStatus}: $title'),
          backgroundColor: AppTheme.success,
          action: SnackBarAction(
            label: l.sharePoBtn,
            textColor: Colors.white,
            onPressed: () => SharePlus.instance.share(
              ShareParams(text: 'Purchase Order $poNumber: $title'),
            ),
          ),
        ),
      );
      unawaited(_fetchData(silent: true));
    } catch (e) {
      if (mounted) {
        setState(() {
          _approvalInbox = prevInbox;
          _summary = prevSummary;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _showRejectDialog(Map<String, dynamic> item) async {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final noteController = TextEditingController();
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => ModalDisposeScope(
        disposables: [noteController],
        child: StatefulBuilder(
          builder: (dCtx, setDialogState) => AlertDialog(
            title: Text('${l.rejectBtn}: ${item['title'] ?? ''}'),
            content: AppTextField(
              label: l.rejectReasonLabel,
              hint: l.rejectReasonHint,
              controller: noteController,
              maxLines: 2,
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: Text(l.cancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: cs.error),
                onPressed: submitting
                    ? null
                    : () async {
                        setDialogState(() => submitting = true);
                        try {
                          if (item['type'] == 'material_request') {
                            await apiClient.patch(
                              '/materials/requests/${item['id']}/status',
                              data: {
                                'status': 'rejected',
                                'notes': noteController.text.trim(),
                              },
                            );
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            setState(() {
                              _approvalInbox = _approvalInbox
                                  .where(
                                    (entry) =>
                                        entry['id'].toString() !=
                                        item['id'].toString(),
                                  )
                                  .toList();
                              _summary = {
                                ..._summary,
                                'pending_approvals_count':
                                    _approvalInbox.length,
                              };
                            });
                            unawaited(_fetchData(silent: true));
                          }
                        } catch (e) {
                          setDialogState(() => submitting = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(extractErrorMessage(e))),
                            );
                          }
                        }
                      },
                child: Text(l.confirmBtn),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _parseColor(String? hex, Color fallback) {
    if (hex == null || hex.isEmpty) return fallback;
    try {
      final clean = hex.replaceAll('#', '');
      return Color(
        int.parse(clean.length == 6 ? 'FF$clean' : clean, radix: 16),
      );
    } catch (_) {
      return fallback;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final user = ref.watch(authProvider).currentUser;
    final isAdmin = user?.role.isAdmin ?? false;
    final isWide = MediaQuery.sizeOf(context).width >= 640;

    ref.listen<AsyncValue<List<Map<String, dynamic>>>>(
      projectsProvider,
      (_, next) {
        final list = next.asData?.value;
        if (list != null && mounted) {
          setState(() => _applyProjectsSnapshot(list));
          unawaited(_fetchData(silent: true));
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l.overviewTitle),
        actions: [
          if (isAdmin && isWide) ...[
            OutlinedButton.icon(
              onPressed: _isDownloadingReport ? null : _downloadWeeklyReport,
              icon: _isDownloadingReport
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined, size: 18),
              label: Text(l.weeklyReportBtn),
            ),
            const SizedBox(width: 8),
          ],
          PopupMenuButton<String>(
            tooltip: l.moreActionsLabel,
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'report') {
                _downloadWeeklyReport();
              } else if (value == 'reminders') {
                TaskRemindersSheet.show(context);
              } else if (value == 'admin') {
                context.push('/super-admin');
              } else if (value == 'notifications') {
                NotificationsInboxSheet.show(context);
              } else if (value == 'refresh') {
                _fetchData();
              }
            },
            itemBuilder: (_) => [
              if (isAdmin && !isWide)
                PopupMenuItem(
                  value: 'report',
                  child: Row(
                    children: [
                      const Icon(Icons.download_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(l.weeklyReportBtn),
                    ],
                  ),
                ),
              if (isAdmin)
                PopupMenuItem(
                  value: 'reminders',
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_active_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(l.sendRemindersMenu),
                    ],
                  ),
                ),
              if (isAdmin)
                PopupMenuItem(
                  value: 'admin',
                  child: Row(
                    children: [
                      const Icon(Icons.admin_panel_settings_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(l.adminConsoleTitle),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 'notifications',
                child: Row(
                  children: [
                    const Icon(Icons.inbox_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(l.notificationsTitle),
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null &&
                _recentActivity.isEmpty &&
                _projectCards.isEmpty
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
                    Text(_errorMessage!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _fetchData, child: Text(l.retry)),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: RefreshIndicator(
                  onRefresh: _fetchData,
                  child: ListView(
                    padding: EdgeInsets.all(isWide ? 24 : 16),
                    children: [
                      if (isAdmin) ...[
                        _buildSummaryStrip(l, cs),
                        const SizedBox(height: 16),
                        if (_latestDailyDigest != null &&
                            (_latestDailyDigest!['summary'] ?? '')
                                .toString()
                                .trim()
                                .isNotEmpty) ...[
                          _buildDigestBanner(l, cs),
                          const SizedBox(height: 16),
                        ],
                      ],
                      LayoutBuilder(
                        builder: (context, constraints) {
                          if (isAdmin && constraints.maxWidth >= 900) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 7,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildApprovalsSection(l, cs),
                                      const SizedBox(height: 20),
                                      _buildProjectHealthSection(l, cs, isWide),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (_milestoneCalendar.isNotEmpty) ...[
                                        _buildMilestonesSection(l, cs),
                                        const SizedBox(height: 20),
                                      ],
                                      _buildRecentActivitySection(l, cs),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (isAdmin) ...[
                                _buildApprovalsSection(l, cs),
                                const SizedBox(height: 20),
                                _buildProjectHealthSection(l, cs, isWide),
                                const SizedBox(height: 20),
                                if (_milestoneCalendar.isNotEmpty) ...[
                                  _buildMilestonesSection(l, cs),
                                  const SizedBox(height: 20),
                                ],
                              ],
                              _buildRecentActivitySection(l, cs),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildSummaryStrip(AppLocalizations l, ColorScheme cs) {
    final activeSites =
        (_summary['total_active_sites'] ??
                _summary['active_projects'] ??
                _projectCards.length)
            .toString();
    final workersToday =
        (_summary['total_workers_today'] ??
                _summary['today_workers_count'] ??
                0)
            .toString();
    final pendingApprovals =
        (_summary['pending_approvals_count'] ?? _approvalInbox.length)
            .toString();

    final items = [
      (
        l.sitesCountLabel(int.tryParse(activeSites) ?? 0),
        activeSites,
        cs.primary,
        Icons.apartment_rounded,
      ),
      (
        l.workersTodayLabel(int.tryParse(workersToday) ?? 0),
        workersToday,
        AppTheme.statusSuccess(context),
        Icons.groups_rounded,
      ),
      (
        l.pendingOrdersLabel(int.tryParse(pendingApprovals) ?? 0),
        pendingApprovals,
        _approvalInbox.isNotEmpty
            ? AppTheme.statusWarning(context)
            : cs.onSurfaceVariant,
        Icons.pending_actions_rounded,
      ),
    ];

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (int i = 0; i < items.length; i++) ...[
              if (i > 0)
                VerticalDivider(
                  width: 24,
                  thickness: 1,
                  color: AppTheme.outlineColor(context),
                ),
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: items[i].$3.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(items[i].$4, size: 18, color: items[i].$3),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            items[i].$2,
                            style: AppTheme.tabular(
                              Theme.of(context).textTheme.titleLarge!.copyWith(
                                fontWeight: FontWeight.w800,
                                color: items[i].$3,
                              ),
                            ),
                          ),
                          Text(
                            items[i].$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDigestBanner(AppLocalizations l, ColorScheme cs) {
    final summary = (_latestDailyDigest!['summary'] ?? '').toString().trim();
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.summarize_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text(
                l.dailySummaryBannerTitle,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(summary, style: const TextStyle(height: 1.4)),
        ],
      ),
    );
  }

  Widget _buildApprovalsSection(AppLocalizations l, ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${l.approvalsTitle} (${_approvalInbox.length})',
          style: AppTheme.tabular(
            Theme.of(
              context,
            ).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        if (_approvalInbox.isEmpty)
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              l.noApprovalsTitle,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          )
        else
          ..._approvalInbox.asMap().entries.map((entry) {
            final idx = entry.key;
            final item = entry.value;
            final type = (item['type'] ?? '').toString();
            final title = (item['title'] ?? '').toString();
            final subtitle = (item['subtitle'] ?? '').toString();
            final projectName = (item['project_name'] ?? '').toString();

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: StaggeredEntrance(
                index: idx,
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        projectName,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (type == 'material_request') ...[
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 42),
                              ),
                              onPressed: () => _approveMaterialRequest(item),
                              child: Text(l.approveAndPoBtn),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 42),
                                foregroundColor: cs.error,
                              ),
                              onPressed: () => _showRejectDialog(item),
                              child: Text(l.rejectBtn),
                            ),
                          ] else if (type == 'task_blocker') ...[
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 42),
                              ),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => FlatTasksScreen(
                                      projectId: (item['project_id'] ?? '')
                                          .toString(),
                                      flatId: (item['data']?['flat_id'] ?? '')
                                          .toString(),
                                      flatNumber:
                                          (item['data']?['flat']?['flat_number'] ??
                                                  '-')
                                              .toString(),
                                    ),
                                  ),
                                );
                              },
                              child: Text(l.resolveOnSiteBtn),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildProjectHealthSection(
    AppLocalizations l,
    ColorScheme cs,
    bool isWide,
  ) {
    if (_projectCards.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.projectHealthTitle,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final crossCount = constraints.maxWidth >= 540 ? 2 : 1;
            final cardWidth = crossCount == 2
                ? (constraints.maxWidth - 12) / 2
                : constraints.maxWidth;

            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _projectCards.asMap().entries.map((entry) {
                final idx = entry.key;
                final proj = entry.value;
                final pid = (proj['project_id'] ?? proj['id'] ?? '').toString();
                final name = (proj['project_name'] ?? proj['name'] ?? '')
                    .toString();
                final location = (proj['location'] ?? '').toString();
                final totalTasks =
                    (proj['total_tasks'] ?? proj['total_tasks_count'] ?? 0)
                        as num;
                final completedTasks =
                    (proj['completed_tasks'] ??
                            proj['completed_tasks_count'] ??
                            0)
                        as num;
                final pct = totalTasks > 0
                    ? (completedTasks / totalTasks).clamp(0.0, 1.0)
                    : ((proj['completion_percentage'] ?? 0) as num) / 100.0;
                final accent = _parseColor(
                  proj['accent_color']?.toString(),
                  cs.primary,
                );

                return SizedBox(
                  width: cardWidth,
                  child: StaggeredEntrance(
                    index: idx,
                    child: AppCard(
                      padding: const EdgeInsets.all(14),
                      accentBandColor: accent,
                      accentBandSide: AppCardAccentSide.top,
                      onTap: pid.isEmpty
                          ? null
                          : () => context.push(
                              '/projects/$pid',
                              extra: {'name': name, 'location': location},
                            ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${(pct * 100).round()}%',
                                style: AppTheme.tabular(
                                  TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (location.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: pct.toDouble(),
                              minHeight: 6,
                            ),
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
    );
  }

  Widget _buildMilestonesSection(AppLocalizations l, ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.upcomingMilestonesTitle,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        ..._milestoneCalendar.take(8).map((m) {
          final title = (m['title'] ?? '').toString();
          final pName = (m['project_name'] ?? '').toString();
          final targetDt = DateTime.tryParse(
            (m['target_date'] ?? '').toString(),
          );
          final dateLabel = targetDt != null
              ? DateFormat('dd MMM yyyy').format(targetDt.toLocal())
              : l.noDueDate;

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              radius: 10,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          pName,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    dateLabel,
                    style: AppTheme.tabular(
                      TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildRecentActivitySection(AppLocalizations l, ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.recentActivityTitle,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (_recentActivity.isEmpty)
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              l.noTasksYet,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          )
        else
          ..._recentActivity.map((act) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                radius: 10,
                padding: const EdgeInsets.all(12),
                onTap: (act.projectId.isEmpty || act.flatId.isEmpty)
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FlatTasksScreen(
                            projectId: act.projectId,
                            flatId: act.flatId,
                            flatNumber: act.flatNumber,
                          ),
                        ),
                      ),
                child: Row(
                  children: [
                    Icon(
                      act.isCompleted
                          ? Icons.check_circle_rounded
                          : Icons.timelapse_rounded,
                      color: act.isCompleted
                          ? AppTheme.statusSuccess(context)
                          : AppTheme.statusWarning(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            act.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            act.subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      DateFormat('dd MMM').format(act.timestamp),
                      style: AppTheme.tabular(
                        TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
