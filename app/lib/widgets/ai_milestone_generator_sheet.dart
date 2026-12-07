import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import 'app_text_field.dart';

/// Suggests structured work phases and checklist tasks for a project or flat,
/// letting the user review and select which phases to add before applying.
class AiMilestoneGeneratorSheet extends StatefulWidget {
  final String projectId;
  final List<Map<String, dynamic>> flats;
  final String? initialFlatId;
  final VoidCallback onWorkflowApplied;

  const AiMilestoneGeneratorSheet({
    super.key,
    required this.projectId,
    required this.flats,
    this.initialFlatId,
    required this.onWorkflowApplied,
  });

  /// Opens the adaptive work-plan sheet.
  static Future<void> show(
    BuildContext context, {
    required String projectId,
    required List<Map<String, dynamic>> flats,
    String? initialFlatId,
    required VoidCallback onWorkflowApplied,
  }) {
    return AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 620,
      builder: (_) => AiMilestoneGeneratorSheet(
        projectId: projectId,
        flats: flats,
        initialFlatId: initialFlatId,
        onWorkflowApplied: onWorkflowApplied,
      ),
    );
  }

  @override
  State<AiMilestoneGeneratorSheet> createState() =>
      _AiMilestoneGeneratorSheetState();
}

class _AiMilestoneGeneratorSheetState extends State<AiMilestoneGeneratorSheet> {
  final TextEditingController _promptController = TextEditingController();

  late String _selectedScope;
  String? _selectedFlatId;
  bool _isGenerating = false;
  bool _isApplying = false;
  String? _errorText;
  Map<String, dynamic>? _generatedPlan;
  final Set<int> _selectedMilestoneIndices = {};

  @override
  void initState() {
    super.initState();
    _selectedScope = widget.initialFlatId != null && widget.flats.isNotEmpty
        ? 'flat'
        : 'full_project';
    _selectedFlatId = widget.initialFlatId ??
        (widget.flats.isNotEmpty ? widget.flats.first['id']?.toString() : null);
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _generatePlan() async {
    setState(() {
      _isGenerating = true;
      _errorText = null;
      _generatedPlan = null;
      _selectedMilestoneIndices.clear();
    });

    String? areaName;
    if (_selectedScope == 'flat' && _selectedFlatId != null) {
      final flat = widget.flats.cast<Map<String, dynamic>?>().firstWhere(
        (f) => f?['id']?.toString() == _selectedFlatId,
        orElse: () => null,
      );
      areaName = flat?['flat_number']?.toString();
    }

    try {
      final customPrompt = _promptController.text.trim();
      final res = await apiClient.post(
        '/assistant/workflow/generate',
        data: {
          'projectId': widget.projectId,
          'targetScope': _selectedScope,
          'flatId': _selectedScope == 'flat' ? _selectedFlatId : null,
          'areaName': areaName,
          if (customPrompt.isNotEmpty)
            'prompt': customPrompt
          else if (_selectedScope == 'flat')
            'prompt': 'Interior and civil finishing tasks',
        },
      );

      final plan = Map<String, dynamic>.from(res.data as Map);
      final milestones = (plan['milestones'] as List?) ?? [];

      if (mounted) {
        setState(() {
          _generatedPlan = plan;
          _selectedMilestoneIndices.addAll(
            List<int>.generate(milestones.length, (i) => i),
          );
          _isGenerating = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isGenerating = false;
          _errorText = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _applySelected() async {
    if (_generatedPlan == null || _selectedMilestoneIndices.isEmpty) return;
    final allMilestones = (_generatedPlan!['milestones'] as List?) ?? [];
    final chosenMilestones = _selectedMilestoneIndices
        .where((i) => i >= 0 && i < allMilestones.length)
        .map((i) => allMilestones[i])
        .toList();
    if (chosenMilestones.isEmpty) return;

    setState(() {
      _isApplying = true;
      _errorText = null;
    });

    try {
      await apiClient.post(
        '/assistant/workflow/apply',
        data: {
          'projectId': widget.projectId,
          'flatId':
              _selectedScope == 'flat' ? (_generatedPlan!['flat_id'] ?? _selectedFlatId) : null,
          'areaName': _generatedPlan!['area_name'],
          'milestones': chosenMilestones,
        },
      );

      widget.onWorkflowApplied();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isApplying = false;
          _errorText = extractErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final milestones = (_generatedPlan?['milestones'] as List?) ?? [];

    int selectedTaskCount = 0;
    for (final idx in _selectedMilestoneIndices) {
      if (idx >= 0 && idx < milestones.length && milestones[idx] is Map) {
        final tasks = (milestones[idx]['tasks'] as List?) ?? [];
        selectedTaskCount += tasks.isEmpty ? 1 : tasks.length;
      }
    }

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
                    l.suggestWorkPlanTitle,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: l.closeBtn,
                  onPressed:
                      (_isGenerating || _isApplying) ? null : () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l.workScopeLabel,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(l.wholeProjectOption),
                          selected: _selectedScope == 'full_project',
                          onSelected: (sel) {
                            if (sel) {
                              setState(() {
                                _selectedScope = 'full_project';
                                _generatedPlan = null;
                              });
                            }
                          },
                        ),
                        if (widget.flats.isNotEmpty)
                          ChoiceChip(
                            label: Text(l.specificFlatOption),
                            selected: _selectedScope == 'flat',
                            onSelected: (sel) {
                              if (sel) {
                                setState(() {
                                  _selectedScope = 'flat';
                                  _selectedFlatId ??=
                                      widget.flats.first['id']?.toString();
                                  _generatedPlan = null;
                                });
                              }
                            },
                          ),
                      ],
                    ),
                    if (_selectedScope == 'flat' && widget.flats.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String?>(
                        initialValue: _selectedFlatId,
                        decoration: InputDecoration(
                          labelText: l.flatOrAreaLabel,
                          border: const OutlineInputBorder(),
                        ),
                        items: widget.flats
                            .map(
                              (f) => DropdownMenuItem<String?>(
                                value: f['id']?.toString(),
                                child: Text(
                                  f['area_type'] == 'common_area'
                                      ? (f['flat_number'] ?? l.commonAreaLabel)
                                            .toString()
                                      : '${l.flat} ${f['flat_number'] ?? ''}',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _selectedFlatId = v),
                      ),
                    ],
                    const SizedBox(height: 12),
                    AppTextField(
                      label: l.notesLabel,
                      hint: l.buildingTypeHint,
                      controller: _promptController,
                      maxLines: 2,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      style:
                          FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                      onPressed: _isGenerating ? null : _generatePlan,
                      icon: _isGenerating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.playlist_add_check_rounded),
                      label: Text(l.generatePlanBtn),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _errorText!,
                        style: TextStyle(color: cs.error),
                      ),
                    ],
                    if (milestones.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        l.suggestedTasksCount(selectedTaskCount),
                        style: AppTheme.tabular(
                          Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...milestones.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final m = entry.value as Map? ?? const {};
                        final mTitle = (m['title'] ?? '').toString();
                        final tasks = (m['tasks'] as List?) ?? [];
                        final isSelected = _selectedMilestoneIndices.contains(idx);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            decoration: AppTheme.cardDecoration(context, radius: 10),
                            child: CheckboxListTile(
                              value: isSelected,
                              onChanged: (val) {
                                setState(() {
                                  if (val == true) {
                                    _selectedMilestoneIndices.add(idx);
                                  } else {
                                    _selectedMilestoneIndices.remove(idx);
                                  }
                                });
                              },
                              title: Text(
                                mTitle,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: tasks
                                    .take(4)
                                    .map(
                                      (t) => Text(
                                        '• ${t is Map ? t['title'] ?? '' : t}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 10),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed:
                            (_selectedMilestoneIndices.isEmpty || _isApplying)
                                ? null
                                : _applySelected,
                        child: _isApplying
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(l.applySelectedTasksBtn(selectedTaskCount)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
