import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';
import '../services/platform_utils.dart';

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

  static Future<void> show(
    BuildContext context, {
    required String projectId,
    required List<Map<String, dynamic>> flats,
    String? initialFlatId,
    required VoidCallback onWorkflowApplied,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      builder: (ctx) => AiMilestoneGeneratorSheet(
        projectId: projectId,
        flats: flats,
        initialFlatId: initialFlatId,
        onWorkflowApplied: onWorkflowApplied,
      ),
    );
  }

  @override
  State<AiMilestoneGeneratorSheet> createState() => _AiMilestoneGeneratorSheetState();
}

class _AiMilestoneGeneratorSheetState extends State<AiMilestoneGeneratorSheet> {
  String _selectedScope = 'full_project'; // 'full_project', 'flat', 'common_area', 'custom'
  String? _selectedFlatId;
  final TextEditingController _customPromptController = TextEditingController();

  bool _isGenerating = false;
  bool _isApplying = false;
  Map<String, dynamic>? _generatedPlan;

  @override
  void initState() {
    super.initState();
    if (widget.initialFlatId != null) {
      _selectedFlatId = widget.initialFlatId;
      _selectedScope = 'flat';
    }
  }

  @override
  void dispose() {
    _customPromptController.dispose();
    super.dispose();
  }

  Future<void> _handleGenerate() async {
    setState(() {
      _isGenerating = true;
      _generatedPlan = null;
    });

    try {
      String? areaName;
      if (_selectedFlatId != null) {
        final f = widget.flats.firstWhere(
          (flat) => flat['id'].toString() == _selectedFlatId,
          orElse: () => {},
        );
        areaName = f['flat_number']?.toString();
      }

      final res = await apiClient.post('/assistant/workflow/generate', data: {
        'projectId': widget.projectId,
        'targetScope': _selectedScope == 'custom' ? 'full_project' : _selectedScope,
        'flatId': _selectedScope == 'flat' ? _selectedFlatId : null,
        'areaName': areaName,
        'prompt': _selectedScope == 'custom'
            ? _customPromptController.text.trim()
            : (_selectedScope == 'flat' ? 'Comprehensive interior and civil finishing with marble and tile work' : null),
      });

      if (mounted) {
        setState(() {
          _generatedPlan = Map<String, dynamic>.from(res.data as Map);
          _isGenerating = false;
        });
      }
    } catch (e) {
      debugPrint('Error generating workflow: $e');
      if (mounted) {
        setState(() => _isGenerating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to generate workflow: $e')),
        );
      }
    }
  }

  Future<void> _handleApply() async {
    if (_generatedPlan == null) return;
    setState(() => _isApplying = true);

    try {
      final milestones = _generatedPlan!['milestones'] as List? ?? [];
      await apiClient.post('/assistant/workflow/apply', data: {
        'projectId': widget.projectId,
        'flatId': _generatedPlan!['flat_id'],
        'areaName': _generatedPlan!['area_name'],
        'milestones': milestones,
      });

      widget.onWorkflowApplied();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.success,
            content: Text('Workflow milestones and subtasks successfully applied to pipeline!'),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error applying workflow: $e');
      if (mounted) {
        setState(() => _isApplying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to apply workflow: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final content = FractionallySizedBox(
      heightFactor: 0.92,
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.auto_awesome, color: AppTheme.accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'AI Construction Workflow Agent',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Auto-generate milestones & subtasks from foundation to completion',
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(height: 24),

            // Scope Selector
            const Text('Select Generation Scope', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildScopeChip('full_project', '🏗️ Foundation to Completion', 'Whole Project'),
                _buildScopeChip('flat', '🚪 Flat / Unit Finishes', 'Apartment Flat'),
                _buildScopeChip('common_area', '🏢 Common Infrastructure', 'Roof, Lift, Garage'),
                _buildScopeChip('custom', '✍️ Custom AI Prompt', 'Special Scope'),
              ],
            ),
            const SizedBox(height: 12),

            // Target flat dropdown if flat scope selected
            if (_selectedScope == 'flat' || _selectedScope == 'common_area') ...[
              DropdownButtonFormField<String>(
                initialValue: _selectedFlatId,
                decoration: InputDecoration(
                  labelText: _selectedScope == 'flat' ? 'Select Target Flat' : 'Select Common Facility',
                  filled: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
                items: widget.flats
                    .where((f) => _selectedScope == 'flat'
                        ? f['category'] != 'common_area'
                        : f['category'] == 'common_area')
                    .map((f) => DropdownMenuItem(
                          value: f['id'].toString(),
                          child: Text('${f['category'] == 'common_area' ? '🏢 ' : '🚪 Flat '}${f['flat_number']}'),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _selectedFlatId = v),
              ),
              const SizedBox(height: 12),
            ],

            // Custom prompt textfield if custom selected
            if (_selectedScope == 'custom') ...[
              TextField(
                controller: _customPromptController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Describe what you need AI to generate',
                  hintText: 'e.g. Detailed Italian marble flooring pipeline starting from material ordering to 5-stage polish...',
                  filled: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Generate Button
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton.icon(
                onPressed: _isGenerating ? null : _handleGenerate,
                icon: _isGenerating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.psychology_outlined, size: 20),
                label: Text(
                  _isGenerating ? 'AI Architect is Generating Milestones...' : 'Generate Milestones with AI',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
              ),
            ),
            const SizedBox(height: 16),

            // Preview Section
            Expanded(
              child: _generatedPlan == null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.hub_outlined, size: 54, color: isDark ? Colors.white24 : Colors.black26),
                          const SizedBox(height: 12),
                          Text(
                            'Click Generate to view the AI construction breakdown',
                            style: TextStyle(fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
                          ),
                        ],
                      ),
                    )
                  : _buildGeneratedPlanPreview(isDark),
            ),

            // Apply Button
            if (_generatedPlan != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _isApplying ? null : _handleApply,
                  icon: _isApplying
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_circle_outline),
                  label: Text(
                    _isApplying ? 'Applying to Project Pipeline...' : 'Add Generated Milestones to Project Pipeline',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (isWindowsDesktop) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Container(
            decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
            child: content,
          ),
        ),
      );
    }

    return content;
  }

  Widget _buildScopeChip(String value, String label, String subtitle) {
    final isSelected = _selectedScope == value;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ChoiceChip(
      selected: isSelected,
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      selectedColor: AppTheme.primary.withValues(alpha: isDark ? 0.35 : 0.15),
      onSelected: (val) {
        if (val) {
          setState(() {
            _selectedScope = value;
            _generatedPlan = null;
          });
        }
      },
    );
  }

  Widget _buildGeneratedPlanPreview(bool isDark) {
    final milestones = _generatedPlan!['milestones'] as List? ?? [];
    final summary = _generatedPlan!['summary'] ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.success.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.success.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle, size: 18, color: AppTheme.success),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  summary,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('Generated Milestones & Tasks Preview', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            itemCount: milestones.length,
            itemBuilder: (ctx, i) {
              final m = milestones[i];
              final mName = m['milestone_name'] ?? 'Milestone ${i + 1}';
              final tasks = (m['tasks'] as List?) ?? [];

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF142238) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                ),
                child: ExpansionTile(
                  initiallyExpanded: i == 0,
                  leading: CircleAvatar(
                    radius: 12,
                    backgroundColor: AppTheme.accent.withValues(alpha: 0.2),
                    child: Text('${i + 1}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.accent)),
                  ),
                  title: Text(mName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: Text('${tasks.length} major tasks', style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45)),
                  children: tasks.map<Widget>((t) {
                    final tTitle = t['title'] ?? 'Task';
                    final tDesc = t['description'] ?? '';
                    final subtasks = (t['subtasks'] as List?) ?? [];

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.radio_button_unchecked, size: 14, color: AppTheme.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(tTitle, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              ),
                            ],
                          ),
                          if (tDesc.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(left: 22, top: 2),
                              child: Text(tDesc, style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45)),
                            ),
                          if (subtasks.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(left: 22, top: 4, bottom: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: subtasks.map<Widget>((st) {
                                  final stTitle = typeof(st) == 'string' ? st : (st['title'] ?? '');
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                    child: Row(
                                      children: [
                                        const Text('• ', style: TextStyle(color: AppTheme.success, fontWeight: FontWeight.bold)),
                                        Expanded(
                                          child: Text(stTitle.toString(), style: const TextStyle(fontSize: 12)),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          const Divider(height: 12),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String typeof(dynamic val) {
    if (val is String) return 'string';
    return 'object';
  }
}
