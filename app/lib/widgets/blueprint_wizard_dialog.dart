import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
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
    return AppTheme.showAdaptiveSheet<void>(
      context: context,
      maxWidth: 540,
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
  String _selectedBlueprint = 'blank';
  String? _sourceProjectId;
  double? _gpsLat;
  double? _gpsLng;

  bool _isFetchingLocation = false;
  bool _isSubmitting = false;
  String? _nameError;
  String? _sourceProjectError;

  @override
  void dispose() {
    _nameController.dispose();
    _locationController.dispose();
    _radiusController.dispose();
    super.dispose();
  }

  Future<void> _fetchCurrentLocation() async {
    final l = AppLocalizations.of(context)!;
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.gpsUnavailableError)));
    }
  }

  Future<void> _submit() async {
    final l = AppLocalizations.of(context)!;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = l.enterProjectNameError);
      return;
    }

    if (_selectedBlueprint == 'clone_existing' && _sourceProjectId == null) {
      setState(() {
        _nameError = null;
        _sourceProjectError = l.selectProjectToCopyError;
      });
      return;
    }

    setState(() {
      _nameError = null;
      _sourceProjectError = null;
      _isSubmitting = true;
    });

    try {
      final radius = double.tryParse(_radiusController.text.trim()) ?? 200;
      final res = await apiClient.post(
        '/projects/clone-template',
        data: {
          'name': name,
          'location': _locationController.text.trim(),
          'accent_color': AppTheme.colorToHex(_selectedAccent),
          'geofence_lat': _gpsLat,
          'geofence_lng': _gpsLng,
          'geofence_radius_m': radius,
          'blueprint_type': _selectedBlueprint,
          'source_project_id': _sourceProjectId,
        },
      );

      if (res.data is Map) {
        await ref
            .read(projectsProvider.notifier)
            .upsertProject(Map<String, dynamic>.from(res.data as Map));
      } else {
        await ref.read(projectsProvider.notifier).refresh();
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.createProjectFailed(extractErrorMessage(e))),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final projects =
        ref.watch(activeProjectsProvider).asData?.value ?? const [];

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.createProject,
                                style: theme.textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l.newProjectSubtitle,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: l.cancel,
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    AppTextField(
                      label: l.projectName,
                      hint: l.projectNameHint,
                      controller: _nameController,
                      errorText: _nameError,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      label: l.projectLocation,
                      hint: l.projectLocationHint,
                      controller: _locationController,
                      textInputAction: TextInputAction.done,
                    ),
                    const SizedBox(height: 18),
                    Text(
                      l.projectColorLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: AppTheme.projectAccentPalette.map((color) {
                        final isSelected = _selectedAccent == color;
                        return Semantics(
                          button: true,
                          selected: isSelected,
                          label: l.projectColorLabel,
                          child: InkWell(
                            onTap: () =>
                                setState(() => _selectedAccent = color),
                            customBorder: const CircleBorder(),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? theme.colorScheme.onSurface
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                              child: isSelected
                                  ? const Icon(
                                      Icons.check,
                                      color: Colors.white,
                                      size: 20,
                                    )
                                  : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      l.templateLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _TemplateOptionTile(
                      title: l.templateEmpty,
                      subtitle: l.templateEmptyDesc,
                      icon: Icons.check_box_outline_blank_rounded,
                      selected: _selectedBlueprint == 'blank',
                      accent: _selectedAccent,
                      onTap: () => setState(() => _selectedBlueprint = 'blank'),
                    ),
                    const SizedBox(height: 8),
                    _TemplateOptionTile(
                      title: l.templateResidential,
                      subtitle: l.templateResidentialDesc,
                      icon: Icons.apartment_rounded,
                      selected: _selectedBlueprint == 'g_plus_4',
                      accent: _selectedAccent,
                      onTap: () =>
                          setState(() => _selectedBlueprint = 'g_plus_4'),
                    ),
                    const SizedBox(height: 8),
                    _TemplateOptionTile(
                      title: l.templateCommercial,
                      subtitle: l.templateCommercialDesc,
                      icon: Icons.storefront_outlined,
                      selected: _selectedBlueprint == 'commercial',
                      accent: _selectedAccent,
                      onTap: () =>
                          setState(() => _selectedBlueprint = 'commercial'),
                    ),
                    if (projects.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _TemplateOptionTile(
                        title: l.templateCopyExisting,
                        subtitle: l.templateCopyExistingDesc,
                        icon: Icons.copy_all_outlined,
                        selected: _selectedBlueprint == 'clone_existing',
                        accent: _selectedAccent,
                        onTap: () => setState(
                          () => _selectedBlueprint = 'clone_existing',
                        ),
                      ),
                    ],
                    if (_selectedBlueprint == 'clone_existing' &&
                        projects.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: _sourceProjectId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          hintText: l.selectProjectToCopy,
                          errorText: _sourceProjectError,
                        ),
                        items: projects.map<DropdownMenuItem<String>>((p) {
                          return DropdownMenuItem<String>(
                            value: p['id'].toString(),
                            child: Text(
                              p['name']?.toString() ?? l.untitled,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) => setState(() {
                          _sourceProjectId = val;
                          _sourceProjectError = null;
                        }),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Theme(
                      data: theme.copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(
                          top: 4,
                          bottom: 8,
                        ),
                        leading: Icon(
                          Icons.location_on_outlined,
                          color: _selectedAccent,
                        ),
                        title: Text(
                          l.siteLocationOptional,
                          style: theme.textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          _gpsLat != null
                              ? l.gpsCoordsLabel(
                                  _gpsLat!.toStringAsFixed(4),
                                  _gpsLng!.toStringAsFixed(4),
                                )
                              : l.gpsPinNotSet,
                          style: theme.textTheme.bodySmall,
                        ),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _isFetchingLocation
                                      ? null
                                      : _fetchCurrentLocation,
                                  icon: _isFetchingLocation
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.my_location, size: 18),
                                  label: Text(
                                    _gpsLat == null ? l.getGps : l.updateGps,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_gpsLat != null) ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _radiusController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: l.gpsRadiusLabel,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppTheme.outlineColor(context)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => Navigator.pop(context),
                      child: Text(l.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      text: l.createProjectButton,
                      isLoading: _isSubmitting,
                      onPressed: _submit,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TemplateOptionTile extends StatelessWidget {
  const _TemplateOptionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? accent.withValues(alpha: 0.08)
          : theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? accent : AppTheme.outlineColor(context),
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                icon,
                color: selected ? accent : theme.textTheme.bodySmall?.color,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: selected ? accent : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_circle, color: accent, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
