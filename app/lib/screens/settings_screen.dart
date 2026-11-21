import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/settings_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/desktop_section_shell.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final currentUser = ref.watch(authProvider).currentUser;
    final isSuperAdmin = currentUser?.role.isSuperAdmin ?? false;
    final isAdmin = currentUser?.role.isAdmin ?? false;
    final colorScheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    final isWindows = isWindowsDesktop;

    Widget buildSuperAdminCard() {
      if (!isSuperAdmin && !isAdmin) return const SizedBox.shrink();
      return AppCard(
        onTap: () => context.push('/super-admin'),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade700.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.shield, color: Colors.amber, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Text(
                        'Super-Admin Governance',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      SizedBox(width: 6),
                      Icon(Icons.verified, color: Colors.amber, size: 16),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Materials catalog & stock rates, verified vendors, orders oversight & team roles.',
                    style: AppTheme.body.copyWith(color: AppTheme.textSecondary, fontSize: 13),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
          ],
        ),
      );
    }

    Widget buildAppearanceCard() {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.appearance, style: AppTheme.heading),
            const SizedBox(height: 8),
            Text(
              l.appearanceDescription,
              style: AppTheme.body.copyWith(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  label: Text(l.systemTheme),
                  icon: const Icon(Icons.brightness_auto),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  label: Text(l.lightTheme),
                  icon: const Icon(Icons.light_mode),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  label: Text(l.darkTheme),
                  icon: const Icon(Icons.dark_mode),
                ),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (selection) {
                notifier.setThemeMode(selection.first);
              },
            ),
          ],
        ),
      );
    }

    Widget buildLanguageCard() {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.languageLabel, style: AppTheme.heading),
            const SizedBox(height: 8),
            Text(
              l.languageDescription,
              style: AppTheme.body.copyWith(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment<String>(value: 'en', label: Text('English')),
                ButtonSegment<String>(value: 'hi', label: Text('हिंदी')),
                ButtonSegment<String>(value: 'bn', label: Text('বাংলা')),
              ],
              selected: {settings.locale.languageCode},
              onSelectionChanged: (selection) {
                notifier.setLocale(Locale(selection.first));
              },
            ),
          ],
        ),
      );
    }

    Widget buildTextSizeCard() {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.textSize, style: AppTheme.heading),
            const SizedBox(height: 8),
            Text(
              l.textSizeDescription,
              style: AppTheme.body.copyWith(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            ...AppTextScalePreset.values.map((preset) {
              final isSelected = settings.textScalePreset == preset;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => notifier.setTextScalePreset(preset),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colorScheme.primary.withValues(alpha: 0.08)
                          : AppTheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.primary.withValues(alpha: 0.25)
                            : AppTheme.textSecondary.withValues(alpha: 0.15),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            isSelected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: isSelected
                                ? AppTheme.primary
                                : AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${preset.label} (${(preset.scale * 100).round()}%)',
                                style: AppTheme.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                preset.description,
                                style: AppTheme.label.copyWith(
                                  color: AppTheme.textSecondary,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.preview,
                    style: AppTheme.label.copyWith(color: AppTheme.primary),
                  ),
                  const SizedBox(height: 8),
                  Text(l.previewHeading, style: AppTheme.heading),
                  const SizedBox(height: 4),
                  Text(
                    l.previewBody,
                    style: AppTheme.body.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    Widget buildNotificationsCard() {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.notifications_active_outlined, color: AppTheme.primary, size: 22),
                const SizedBox(width: 8),
                Text('Notification Preferences', style: AppTheme.heading),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Configure alerts for urgent site incidents and executive portfolio reports.',
              style: AppTheme.body.copyWith(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.warning_amber_rounded, color: Colors.red),
              title: const Text('🚨 Instant Critical Alerts', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                'Urgent red task blockers, OCR invoice rate mismatches, critical stock shortages, and pending PO approvals.',
                style: AppTheme.label.copyWith(color: AppTheme.textSecondary),
              ),
              value: settings.notifyInstantCritical,
              onChanged: (val) => notifier.setNotifyInstantCritical(val),
            ),
            const Divider(height: 24),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.nightlight_round, color: Colors.indigo),
              title: const Text('🌙 Daily AI Digest (8:00 PM IST)', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                'Consolidated evening portfolio briefing synthesizing total crew deployed, tasks completed, photos uploaded, and top 2 risks.',
                style: AppTheme.label.copyWith(color: AppTheme.textSecondary),
              ),
              value: settings.notifyDailyDigest,
              onChanged: (val) => notifier.setNotifyDailyDigest(val),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(l.settingsTitle),
        backgroundColor: isWindows
            ? AppTheme.surface.withValues(alpha: 0.76)
            : AppTheme.surface,
      ),
      body: isWindows
          ? DesktopSectionShell(
              eyebrow: 'Workspace preferences',
              title: l.settingsTitle,
              subtitle:
                  'Tune the desktop workspace visuals, language, reading density, and alerts for larger screens without losing mobile behavior.',
              metrics: [
                DesktopSectionMetric(
                  label: l.appearance,
                  value: settings.themeMode.name,
                  icon: Icons.palette_outlined,
                ),
                DesktopSectionMetric(
                  label: l.languageLabel,
                  value: settings.locale.languageCode.toUpperCase(),
                  icon: Icons.language_rounded,
                ),
                DesktopSectionMetric(
                  label: l.textSize,
                  value: '${(settings.textScalePreset.scale * 100).round()}%',
                  icon: Icons.format_size_rounded,
                ),
                DesktopSectionMetric(
                  label: 'Alerts',
                  value: settings.notifyInstantCritical ? 'Active' : 'Muted',
                  icon: Icons.notifications_active_outlined,
                ),
              ],
              child: Scrollbar(
                child: SingleChildScrollView(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth > 980) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  buildAppearanceCard(),
                                  const SizedBox(height: 18),
                                  buildLanguageCard(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                children: [
                                  buildNotificationsCard(),
                                  const SizedBox(height: 18),
                                  buildTextSizeCard(),
                                ],
                              ),
                            ),
                          ],
                        );
                      }

                      return Column(
                        children: [
                          buildSuperAdminCard(),
                          if (isSuperAdmin || isAdmin) const SizedBox(height: 16),
                          buildAppearanceCard(),
                          const SizedBox(height: 16),
                          buildLanguageCard(),
                          const SizedBox(height: 16),
                          buildNotificationsCard(),
                          const SizedBox(height: 16),
                          buildTextSizeCard(),
                        ],
                      );
                    },
                  ),
                ),
              ),
            )
          : SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  buildSuperAdminCard(),
                  if (isSuperAdmin || isAdmin) const SizedBox(height: 16),
                  buildAppearanceCard(),
                  const SizedBox(height: 16),
                  buildLanguageCard(),
                  const SizedBox(height: 16),
                  buildNotificationsCard(),
                  const SizedBox(height: 16),
                  buildTextSizeCard(),
                ],
              ),
            ),
    );
  }
}
