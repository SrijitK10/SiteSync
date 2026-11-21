import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_client.dart';
import '../services/location_service.dart';
import '../services/platform_utils.dart';
import '../state/projects_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text_field.dart';

class BlueprintWizardDialog extends ConsumerStatefulWidget {
  const BlueprintWizardDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindowsDesktop ? Colors.transparent : AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const BlueprintWizardDialog(),
    );
  }

  @override
  ConsumerState<BlueprintWizardDialog> createState() =>
      _BlueprintWizardDialogState();
}

class _BlueprintWizardDialogState extends ConsumerState<BlueprintWizardDialog> {
  final _nameController = TextEditingController();
  final _locationController = TextEditingController();
  final _radiusController = TextEditingController(text: '200');

  Color _selectedAccent = AppTheme.projectAccentPalette.first;
  String _selectedBlueprint = 'g_plus_4'; // 'g_plus_4', 'commercial', 'clone_existing', 'blank'
  String? _sourceProjectId;
  double? _gpsLat;
  double? _gpsLng;

  bool _isFetchingLocation = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _locationController.dispose();
    _radiusController.dispose();
    super.dispose();
  }

  Future<void> _fetchCurrentLocation() async {
    setState(() => _isFetchingLocation = true);
    final pos = await LocationService().getCurrentLocation();
    if (!mounted) return;
    setState(() {
      _isFetchingLocation = false;
      if (pos != null) {
        _gpsLat = pos.latitude;
        _gpsLng = pos.longitude;
      }
    });

    if (pos == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not obtain GPS coordinates. Ensure location is enabled.')),
      );
    }
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a project name.')),
      );
      return;
    }

    if (_selectedBlueprint == 'clone_existing' && _sourceProjectId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an existing project to clone.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final radius = double.tryParse(_radiusController.text.trim()) ?? 200;
      await apiClient.post('/projects/clone-template', data: {
        'name': name,
        'location': _locationController.text.trim(),
        'accent_color': AppTheme.colorToHex(_selectedAccent),
        'geofence_lat': _gpsLat,
        'geofence_lng': _gpsLng,
        'geofence_radius_m': radius,
        'blueprint_type': _selectedBlueprint,
        'source_project_id': _sourceProjectId,
      });

      ref.invalidate(projectsProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create project: ${extractErrorMessage(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final projects = ref.watch(projectsProvider).asData?.value ?? const [];

    final content = Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _selectedAccent.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.architecture_rounded, color: _selectedAccent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Start from Blueprint', style: AppTheme.heading),
                      Text(
                        'Create project with pre-seeded flats, milestones & checklists',
                        style: AppTheme.body.copyWith(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Blueprint selection cards
            Text('Select Blueprint Template', style: AppTheme.label),
            const SizedBox(height: 8),
            _buildBlueprintCard(
              id: 'g_plus_4',
              title: 'G+4 Residential Building',
              subtitle: '8 Flats (101–402) + 5 Common Areas + 9 Milestones + 10-Task Flat Fit-out Checklist',
              icon: Icons.apartment_rounded,
            ),
            const SizedBox(height: 8),
            _buildBlueprintCard(
              id: 'commercial',
              title: 'Commercial Fit-Out',
              subtitle: '6 Commercial Zones + 6 Fit-out Milestones (HVAC, Core, Life Safety)',
              icon: Icons.storefront_rounded,
            ),
            const SizedBox(height: 8),
            _buildBlueprintCard(
              id: 'clone_existing',
              title: 'Clone from Existing Project',
              subtitle: 'Copy all Flats, Milestones & Task checklists from an active site',
              icon: Icons.copy_all_rounded,
            ),
            if (_selectedBlueprint == 'clone_existing' && projects.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.textSecondary.withValues(alpha: 0.2)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    hint: const Text('Select Project to Clone'),
                    value: _sourceProjectId,
                    items: projects.map<DropdownMenuItem<String>>((p) {
                      return DropdownMenuItem<String>(
                        value: p['id'].toString(),
                        child: Text(p['name']?.toString() ?? 'Untitled Project'),
                      );
                    }).toList(),
                    onChanged: (val) => setState(() => _sourceProjectId = val),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _buildBlueprintCard(
              id: 'blank',
              title: 'Blank Canvas',
              subtitle: 'Start with an empty workspace without pre-seeded milestones',
              icon: Icons.crop_square_rounded,
            ),

            const SizedBox(height: 20),

            // Basic Info
            AppTextField(
              label: 'Project Name *',
              hint: 'e.g. Rupayan Aster, Lakeview Tower',
              controller: _nameController,
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: 'Site Address / Location',
              hint: 'e.g. Action Area II, New Town, Kolkata',
              controller: _locationController,
            ),
            const SizedBox(height: 18),

            // Project Identity Accent Color
            Text('Workspace Accent Color', style: AppTheme.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              children: AppTheme.projectAccentPalette.map((color) {
                final isSelected = _selectedAccent == color;
                return GestureDetector(
                  onTap: () => setState(() => _selectedAccent = color),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? (isDark ? Colors.white : Colors.black) : Colors.transparent,
                        width: 3,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: color.withValues(alpha: 0.5),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ]
                          : null,
                    ),
                    child: isSelected
                        ? const Icon(Icons.check, color: Colors.white, size: 20)
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            // GPS Geofencing Pin
            Text('GPS Geofencing (Optional)', style: AppTheme.label),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.textSecondary.withValues(alpha: 0.2)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined, color: _selectedAccent, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _gpsLat != null
                              ? 'Lat: ${_gpsLat!.toStringAsFixed(5)}, Lng: ${_gpsLng!.toStringAsFixed(5)}'
                              : 'No GPS pin set (tap to acquire current site location)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _gpsLat != null ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                      ),
                      if (_isFetchingLocation)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        TextButton.icon(
                          onPressed: _fetchCurrentLocation,
                          icon: const Icon(Icons.my_location, size: 16),
                          label: Text(_gpsLat == null ? 'Get GPS' : 'Update'),
                        ),
                    ],
                  ),
                  if (_gpsLat != null) ...[
                    const Divider(height: 16),
                    Row(
                      children: [
                        const Text('Radius (meters):', style: TextStyle(fontSize: 12)),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 80,
                          height: 36,
                          child: TextField(
                            controller: _radiusController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              border: OutlineInputBorder(),
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 28),
            _isSubmitting
                ? const Center(child: CircularProgressIndicator())
                : AppButton(
                    text: 'Create Project & Blueprint',
                    onPressed: _submit,
                  ),
          ],
        ),
      ),
    );

    if (isWindowsDesktop) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
          child: Container(
            decoration: AppTheme.desktopPaneDecoration(context, radius: 24),
            child: content,
          ),
        ),
      );
    }

    return content;
  }

  Widget _buildBlueprintCard({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _selectedBlueprint == id;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => setState(() => _selectedBlueprint = id),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? _selectedAccent.withValues(alpha: 0.12)
              : AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? _selectedAccent : (isDark ? Colors.white12 : Colors.black12),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? _selectedAccent : AppTheme.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      fontSize: 13,
                      color: isSelected ? _selectedAccent : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: _selectedAccent, size: 20),
          ],
        ),
      ),
    );
  }
}
