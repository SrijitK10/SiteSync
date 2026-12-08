import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import 'app_text_field.dart';

/// Bulk or single-task notification + direct WhatsApp update sheet for
/// Admins and Super Admins.
class TaskRemindersSheet extends StatefulWidget {
  final String? initialProjectId;
  final String? initialUserId;
  final String? initialUserName;

  const TaskRemindersSheet({
    super.key,
    this.initialProjectId,
    this.initialUserId,
    this.initialUserName,
  });

  /// Opens the adaptive task reminder composer sheet.
  static Future<void> show(
    BuildContext context, {
    String? initialProjectId,
    String? initialUserId,
    String? initialUserName,
  }) {
    return AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 680,
      builder: (_) => TaskRemindersSheet(
        initialProjectId: initialProjectId,
        initialUserId: initialUserId,
        initialUserName: initialUserName,
      ),
    );
  }

  static List<Map<String, dynamic>> extractAssignees(
    Map<String, dynamic> task,
  ) {
    final result = <Map<String, dynamic>>[];
    final seenIds = <String>{};

    void addCandidate(dynamic raw) {
      if (raw is! Map) return;
      final map = Map<String, dynamic>.from(raw);
      final id = (map['id'] ?? map['_id'] ?? '').toString();
      final key = id.isNotEmpty ? id : (map['name'] ?? '').toString();
      if (key.isEmpty || seenIds.contains(key)) return;
      seenIds.add(key);
      result.add(map);
    }

    if (task['assignees'] is List) {
      for (final raw in task['assignees'] as List) {
        addCandidate(raw);
      }
    }
    addCandidate(task['assignee']);
    return result;
  }

  static String _formatLocation(
    BuildContext context,
    Map<String, dynamic> task,
  ) {
    final l = AppLocalizations.of(context)!;
    final flat = task['flat'];
    if (flat is Map) {
      final flatNum = (flat['flat_number'] ?? '').toString().trim();
      if (flatNum.isNotEmpty) {
        return flat['area_type'] == 'common_area'
            ? flatNum
            : '${l.flat} $flatNum';
      }
    }
    final flatNumber = (task['flat_number'] ?? '').toString().trim();
    if (flatNumber.isNotEmpty) {
      return '${l.flat} $flatNumber';
    }
    final areaName = (task['area_name'] ?? '').toString().trim();
    if (areaName.isNotEmpty) return areaName;
    if (task['area_type'] == 'common_area') return l.commonAreaLabel;
    return l.projectWideLabel;
  }

  static String _formatStatus(AppLocalizations l, String status) =>
      switch (status) {
        'completed' => l.statusCompleted,
        'in_progress' => l.statusInProgress,
        _ => l.statusPending,
      };

  static String buildTaskUpdateWhatsAppMessage(
    BuildContext context, {
    required Map<String, dynamic> task,
    required String assigneeName,
    String? projectName,
    String? customNote,
  }) {
    final l = AppLocalizations.of(context)!;
    final resolvedProject = (projectName?.trim().isNotEmpty == true
        ? projectName!.trim()
        : (task['project']?['name'] ?? task['project_name'] ?? 'SiteSync')
              .toString()
              .trim());
    final resolvedLocation = _formatLocation(context, task);
    final taskTitle = (task['title'] ?? l.untitled).toString().trim();
    final statusStr = _formatStatus(
      l,
      (task['status'] ?? 'todo').toString().toLowerCase(),
    );
    final dueDt = DateTime.tryParse((task['due_date'] ?? '').toString());
    final note = (customNote ?? '').trim();

    final lines = <String>[
      if (assigneeName.trim().isNotEmpty) 'Hi ${assigneeName.trim()},',
      if (note.isNotEmpty) note,
      if (resolvedProject.isNotEmpty) '${l.projectLabel}: $resolvedProject',
      '${l.flatOrAreaLabel}: $resolvedLocation',
      '${l.taskTitleLabel}: $taskTitle',
      '${l.statusLabel}: $statusStr',
      if (dueDt != null)
        l.dueOnDate(DateFormat('dd MMM yyyy').format(dueDt.toLocal())),
    ];
    return lines.join('\n');
  }

  static String _formatReminderFeedback(AppLocalizations l, dynamic rawData) {
    if (rawData is Map) {
      final usersCount = (rawData['notifiedUsersCount'] as num?)?.toInt() ?? 0;
      final tasksCount = (rawData['tasksCount'] as num?)?.toInt() ?? 0;
      final noTokenCount =
          (rawData['usersWithoutPushTokenCount'] as num?)?.toInt() ?? 0;
      if (usersCount == 0) {
        final serverMsg = rawData['message']?.toString().trim();
        if (serverMsg != null && serverMsg.isNotEmpty) return serverMsg;
        return l.noPendingReminders;
      }
      final base = l.reminderSentSummary(usersCount, tasksCount);
      if (noTokenCount > 0) {
        return '$base ${l.reminderInboxOnlyNote(noTokenCount)}';
      }
      return base;
    }
    return l.reminderSentSuccess;
  }

  /// Opens WhatsApp directly to [assignee]'s saved phone number with a
  /// structured update covering project, flat/area, task, status, and note.
  static Future<bool> launchTaskWhatsApp(
    BuildContext context, {
    required Map<String, dynamic> task,
    required Map<String, dynamic> assignee,
    String? projectName,
    String? customNote,
  }) async {
    final l = AppLocalizations.of(context)!;
    final rawPhone = (assignee['phone'] ?? '').toString();
    final digits = rawPhone.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.noPhoneSavedMsg)));
      }
      return false;
    }

    final formatted = digits.length == 10 ? '91$digits' : digits;
    final name = (assignee['name'] ?? '').toString();
    final message = buildTaskUpdateWhatsAppMessage(
      context,
      task: task,
      assigneeName: name,
      projectName: projectName,
      customNote: customNote,
    );
    final uri = Uri.parse(
      'https://wa.me/$formatted?text=${Uri.encodeComponent(message)}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    return true;
  }

  /// Opens a focused adaptive sheet so Admins/Super Admins can send an in-app +
  /// push notification or message an assignee directly on WhatsApp for [task].
  static Future<bool> showSingleTaskReminderDialog(
    BuildContext context, {
    required Map<String, dynamic> task,
    String? projectName,
  }) async {
    final l = AppLocalizations.of(context)!;
    final taskId = (task['id'] ?? task['_id'] ?? '').toString();
    final taskTitle = (task['title'] ?? l.untitled).toString();
    final assignees = extractAssignees(task);

    if (taskId.isEmpty) return false;
    if (assignees.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.unassignedLabel)));
      return false;
    }

    final resolvedProject = (projectName?.trim().isNotEmpty == true
        ? projectName!.trim()
        : (task['project']?['name'] ?? task['project_name'] ?? '')
              .toString()
              .trim());
    final resolvedLocation = _formatLocation(context, task);
    final statusStr = _formatStatus(
      l,
      (task['status'] ?? 'todo').toString().toLowerCase(),
    );

    final messageController = TextEditingController();
    String selectedUserId = assignees.length == 1
        ? (assignees.first['id'] ?? assignees.first['_id'] ?? '').toString()
        : 'all';
    bool isSending = false;
    bool sent = false;
    final rootMessenger = ScaffoldMessenger.of(context);

    await AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 540,
      builder: (sheetCtx) {
        return ModalDisposeScope(
          disposables: [messageController],
          child: StatefulBuilder(
            builder: (ctx, setSheetState) {
              final cs = Theme.of(ctx).colorScheme;
              Map<String, dynamic>? primaryWhatsAppAssignee;
              if (selectedUserId != 'all') {
                primaryWhatsAppAssignee = assignees
                    .cast<Map<String, dynamic>?>()
                    .firstWhere(
                      (a) =>
                          (a?['id'] ?? a?['_id'] ?? '').toString() ==
                          selectedUserId,
                      orElse: () => null,
                    );
              } else {
                primaryWhatsAppAssignee = assignees
                    .cast<Map<String, dynamic>?>()
                    .firstWhere(
                      (a) => (a?['phone'] ?? '')
                          .toString()
                          .replaceAll(RegExp(r'[^\d]'), '')
                          .isNotEmpty,
                      orElse: () => assignees.first,
                    );
              }

              final contextLine = [
                if (resolvedProject.isNotEmpty) resolvedProject,
                resolvedLocation,
                statusStr,
              ].join(' · ');

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  MediaQuery.viewInsetsOf(ctx).bottom + 24,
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
                                l.notifyAndMessageTitle,
                                style: Theme.of(ctx).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                taskTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                contextLine,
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
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: const Icon(Icons.close_rounded),
                          tooltip: l.cancel,
                          onPressed: isSending
                              ? null
                              : () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (assignees.length > 1) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(l.allAssigneesOption),
                            selected: selectedUserId == 'all',
                            onSelected: (sel) {
                              if (sel) {
                                setSheetState(() => selectedUserId = 'all');
                              }
                            },
                          ),
                          ...assignees.map((a) {
                            final uid = (a['id'] ?? a['_id'] ?? '').toString();
                            final name = (a['name'] ?? l.unknownUser)
                                .toString();
                            return ChoiceChip(
                              label: Text(name),
                              selected: selectedUserId == uid,
                              onSelected: (sel) {
                                if (sel) {
                                  setSheetState(() => selectedUserId = uid);
                                }
                              },
                            );
                          }),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    ...assignees.map((a) {
                      final name = (a['name'] ?? l.unknownUser).toString();
                      final phone = (a['phone'] ?? '').toString().trim();
                      final hasPhone = phone
                          .replaceAll(RegExp(r'[^\d]'), '')
                          .isNotEmpty;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: AppTheme.cardDecoration(ctx, radius: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    hasPhone ? phone : l.noPhoneSavedMsg,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 40),
                              ),
                              onPressed: hasPhone
                                  ? () => launchTaskWhatsApp(
                                      ctx,
                                      task: task,
                                      assignee: a,
                                      projectName: resolvedProject,
                                      customNote: messageController.text,
                                    )
                                  : null,
                              icon: const Icon(Icons.chat_outlined, size: 17),
                              label: Text(l.whatsappBtn),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 6),
                    AppTextField(
                      label: l.customMessageOptional,
                      hint: l.customMessageHint,
                      controller: messageController,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (primaryWhatsAppAssignee != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                              ),
                              onPressed: isSending
                                  ? null
                                  : () => launchTaskWhatsApp(
                                      ctx,
                                      task: task,
                                      assignee: primaryWhatsAppAssignee!,
                                      projectName: resolvedProject,
                                      customNote: messageController.text,
                                    ),
                              icon: const Icon(Icons.chat_outlined, size: 18),
                              label: Text(l.whatsappBtn),
                            ),
                          ),
                        if (primaryWhatsAppAssignee != null)
                          const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: isSending
                                ? null
                                : () async {
                                    setSheetState(() => isSending = true);
                                    try {
                                      final res = await apiClient.post(
                                        '/notifications/task-reminders/send',
                                        data: {
                                          'mode': 'task',
                                          'taskId': taskId,
                                          if (selectedUserId != 'all' &&
                                              selectedUserId.isNotEmpty)
                                            'targetUserId': selectedUserId,
                                          if (messageController.text
                                              .trim()
                                              .isNotEmpty)
                                            'customMessage': messageController
                                                .text
                                                .trim(),
                                        },
                                      );
                                      sent = true;
                                      final feedback = _formatReminderFeedback(
                                        l,
                                        res.data,
                                      );
                                      if (sheetCtx.mounted) {
                                        Navigator.pop(sheetCtx);
                                      }
                                      rootMessenger.showSnackBar(
                                        SnackBar(
                                          backgroundColor: AppTheme.success,
                                          content: Text(feedback),
                                        ),
                                      );
                                    } catch (e) {
                                      setSheetState(() => isSending = false);
                                      rootMessenger.showSnackBar(
                                        SnackBar(
                                          content: Text(extractErrorMessage(e)),
                                        ),
                                      );
                                    }
                                  },
                            icon: isSending
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.notifications_active_outlined,
                                    size: 18,
                                  ),
                            label: Text(l.sendNotificationBtn),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );

    return sent;
  }

  @override
  State<TaskRemindersSheet> createState() => _TaskRemindersSheetState();
}

class _TaskRemindersSheetState extends State<TaskRemindersSheet> {
  final TextEditingController _customMessageController =
      TextEditingController();

  bool _isLoading = true;
  bool _isSending = false;
  String? _errorMessage;
  String _selectedProjectId = 'all';
  final String _selectedStatus = 'incomplete';
  String? _targetUserId;

  List<Map<String, dynamic>> _projects = [];
  List<Map<String, dynamic>> _recipients = [];
  final Set<String> _selectedTaskIds = {};

  @override
  void initState() {
    super.initState();
    _selectedProjectId = widget.initialProjectId ?? 'all';
    _targetUserId = widget.initialUserId;
    _loadProjectsAndPreview();
  }

  @override
  void dispose() {
    _customMessageController.dispose();
    super.dispose();
  }

  Future<void> _loadProjectsAndPreview() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        apiClient.get('/projects'),
        apiClient.get(
          '/notifications/task-reminders/preview',
          queryParameters: {
            'projectId': _selectedProjectId,
            'status': _selectedStatus,
            if (_targetUserId != null && _targetUserId!.isNotEmpty)
              'userId': _targetUserId,
          },
        ),
      ]);

      final rawProjects = results[0].data is List
          ? results[0].data as List
          : const [];
      final previewData = results[1].data is Map
          ? results[1].data as Map
          : const {};
      final rawRecipients = previewData['recipients'] is List
          ? previewData['recipients'] as List
          : const [];

      if (!mounted) return;
      setState(() {
        _projects = rawProjects
            .whereType<Map>()
            .map((p) => Map<String, dynamic>.from(p))
            .toList();
        _recipients = rawRecipients
            .whereType<Map>()
            .map((r) => Map<String, dynamic>.from(r))
            .toList();
        _selectedTaskIds.clear();
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = extractErrorMessage(e);
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadPreviewOnly() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await apiClient.get(
        '/notifications/task-reminders/preview',
        queryParameters: {
          'projectId': _selectedProjectId,
          'status': _selectedStatus,
          if (_targetUserId != null && _targetUserId!.isNotEmpty)
            'userId': _targetUserId,
        },
      );

      final previewData = res.data is Map ? res.data as Map : const {};
      final rawRecipients = previewData['recipients'] is List
          ? previewData['recipients'] as List
          : const [];

      if (!mounted) return;
      setState(() {
        _recipients = rawRecipients
            .whereType<Map>()
            .map((r) => Map<String, dynamic>.from(r))
            .toList();
        _selectedTaskIds.clear();
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = extractErrorMessage(e);
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _sendReminderPayload(Map<String, dynamic> payload) async {
    final l = AppLocalizations.of(context)!;
    setState(() => _isSending = true);
    final messenger = ScaffoldMessenger.of(context);
    final customMsg = _customMessageController.text.trim();
    if (customMsg.isNotEmpty) payload['customMessage'] = customMsg;

    try {
      final res = await apiClient.post(
        '/notifications/task-reminders/send',
        data: payload,
      );
      if (!mounted) return;
      final feedback = TaskRemindersSheet._formatReminderFeedback(l, res.data);
      setState(() => _isSending = false);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.success,
          content: Text(feedback),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isSending = false);
        messenger.showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  List<Map<String, dynamic>> _buildUniqueTasks() {
    final map = <String, Map<String, dynamic>>{};
    for (final rec in _recipients) {
      final userName = (rec['name'] ?? '').toString();
      final phone = (rec['phone'] ?? '').toString();
      final tasks = (rec['tasks'] as List?) ?? const [];
      for (final rawTask in tasks) {
        if (rawTask is! Map) continue;
        final t = Map<String, dynamic>.from(rawTask);
        final tid = (t['id'] ?? '').toString();
        if (tid.isEmpty) continue;
        final entry = map.putIfAbsent(tid, () {
          return {
            ...t,
            '_assigneeNames': <String>[],
            '_assignees': <Map<String, dynamic>>[],
          };
        });
        if (userName.isNotEmpty) {
          (entry['_assigneeNames'] as List<String>).add(userName);
          (entry['_assignees'] as List<Map<String, dynamic>>).add({
            'id': (rec['userId'] ?? '').toString(),
            'name': userName,
            'phone': phone,
          });
        }
      }
    }
    return map.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tasks = _buildUniqueTasks();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.sendTaskRemindersTitle,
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
                  onPressed: _isSending ? null : () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_projects.length > 1) ...[
              DropdownButtonFormField<String>(
                initialValue: _selectedProjectId,
                decoration: InputDecoration(
                  labelText: l.selectProjectLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(value: 'all', child: Text(l.filterAll)),
                  ..._projects.map(
                    (p) => DropdownMenuItem(
                      value: p['id']?.toString() ?? '',
                      child: Text((p['name'] ?? '').toString()),
                    ),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _selectedProjectId = v);
                    _loadPreviewOnly();
                  }
                },
              ),
              const SizedBox(height: 10),
            ],
            AppTextField(
              label: l.customMessageOptional,
              hint: l.customMessageHint,
              controller: _customMessageController,
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_errorMessage != null)
              Column(
                children: [
                  Text(_errorMessage!, style: TextStyle(color: cs.error)),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _loadPreviewOnly,
                    child: Text(l.retry),
                  ),
                ],
              )
            else if (tasks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  l.noPendingReminders,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: tasks.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final task = tasks[idx];
                    final tid = task['id'].toString();
                    final names = (task['_assigneeNames'] as List<String>).join(
                      ', ',
                    );
                    final assignees =
                        (task['_assignees'] as List<Map<String, dynamic>>);
                    final withPhone = assignees
                        .where(
                          (a) => (a['phone'] ?? '')
                              .toString()
                              .replaceAll(RegExp(r'[^\d]'), '')
                              .isNotEmpty,
                        )
                        .toList();
                    final flatNum = (task['flat_number'] ?? '')
                        .toString()
                        .trim();
                    final projName = (task['project_name'] ?? '')
                        .toString()
                        .trim();
                    final subtitleParts = <String>[
                      if (names.isNotEmpty) names,
                      if (flatNum.isNotEmpty) flatNum,
                      if (projName.isNotEmpty) projName,
                    ];

                    return Container(
                      decoration: AppTheme.cardDecoration(context, radius: 10),
                      child: CheckboxListTile(
                        value: _selectedTaskIds.contains(tid),
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _selectedTaskIds.add(tid);
                            } else {
                              _selectedTaskIds.remove(tid);
                            }
                          });
                        },
                        title: Text(
                          (task['title'] ?? l.untitled).toString(),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: subtitleParts.isNotEmpty
                            ? Text(
                                subtitleParts.join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              )
                            : null,
                        secondary: withPhone.isNotEmpty
                            ? IconButton(
                                tooltip: l.whatsappBtn,
                                icon: const Icon(Icons.chat_outlined, size: 20),
                                onPressed: () =>
                                    TaskRemindersSheet.launchTaskWhatsApp(
                                      context,
                                      task: task,
                                      assignee: withPhone.first,
                                      projectName: projName,
                                      customNote: _customMessageController.text,
                                    ),
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
            if (tasks.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: _isSending
                          ? null
                          : () => _sendReminderPayload({
                              'mode': _targetUserId != null ? 'user' : 'all',
                              if (_targetUserId != null)
                                'targetUserId': _targetUserId,
                              'projectId': _selectedProjectId,
                              'status': _selectedStatus,
                            }),
                      child: Text(l.remindAllMatchingBtn),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: (_isSending || _selectedTaskIds.isEmpty)
                          ? null
                          : () => _sendReminderPayload({
                              'mode': 'all',
                              'taskIds': _selectedTaskIds.toList(),
                              if (_targetUserId != null)
                                'targetUserId': _targetUserId,
                              'projectId': _selectedProjectId,
                              'status': _selectedStatus,
                            }),
                      child: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              l.sendReminderSelectedBtn(
                                _selectedTaskIds.length,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
