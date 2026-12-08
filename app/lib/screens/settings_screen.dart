import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/settings_provider.dart';
import '../state/windows_update_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool? _hasAdminPin;
  bool _checkingPin = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAdminPinStatus();
    });
  }

  Future<void> _loadAdminPinStatus() async {
    final isAdmin = ref.read(authProvider).currentUser?.role.isAdmin ?? false;
    if (!isAdmin) return;
    setState(() => _checkingPin = true);
    try {
      final res = await apiClient.get('/users/me/has-admin-pin');
      if (mounted) {
        setState(() {
          _hasAdminPin = res.data['hasPin'] == true;
          _checkingPin = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _checkingPin = false);
    }
  }

  Future<void> _showAdminPinDialog(AppLocalizations l) async {
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorText;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return ModalDisposeScope(
          disposables: [pinController, confirmController],
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              Future<void> submit() async {
                final pin = pinController.text.trim();
                final confirm = confirmController.text.trim();
                if (pin.length != 4 || int.tryParse(pin) == null) {
                  setDialogState(() => errorText = l.pinMustBeFourDigits);
                  return;
                }
                if (pin != confirm) {
                  setDialogState(() => errorText = l.pinsDoNotMatch);
                  return;
                }
                setDialogState(() {
                  isSaving = true;
                  errorText = null;
                });
                try {
                  await apiClient.post(
                    '/users/me/admin-pin',
                    data: {'pin': pin},
                  );
                  if (!mounted || !dialogCtx.mounted) return;
                  Navigator.of(dialogCtx).pop();
                  setState(() => _hasAdminPin = true);
                  ScaffoldMessenger.of(
                    this.context,
                  ).showSnackBar(SnackBar(content: Text(l.adminPinSaved)));
                } catch (e) {
                  if (dialogCtx.mounted) {
                    setDialogState(() {
                      isSaving = false;
                      errorText = extractErrorMessage(e);
                    });
                  }
                }
              }

              return AlertDialog(
                title: Text(
                  _hasAdminPin == true ? l.changeAdminPin : l.setAdminPin,
                ),
                content: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: pinController,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        decoration: InputDecoration(
                          labelText: l.enterFourDigitPin,
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: confirmController,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        onSubmitted: (_) => submit(),
                        decoration: InputDecoration(
                          labelText: l.confirmFourDigitPin,
                          counterText: '',
                          errorText: errorText,
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: isSaving
                        ? null
                        : () => Navigator.of(dialogCtx).pop(),
                    child: Text(l.cancel),
                  ),
                  FilledButton(
                    onPressed: isSaving ? null : submit,
                    child: isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l.savePin),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  String _presetLabel(AppTextScalePreset preset, AppLocalizations l) {
    switch (preset) {
      case AppTextScalePreset.standard:
        return l.textScaleStandard;
      case AppTextScalePreset.large:
        return l.textScaleLarge;
      case AppTextScalePreset.extraLarge:
        return l.textScaleExtraLarge;
    }
  }

  String _presetDesc(AppTextScalePreset preset, AppLocalizations l) {
    switch (preset) {
      case AppTextScalePreset.standard:
        return l.textScaleStandardDesc;
      case AppTextScalePreset.large:
        return l.textScaleLargeDesc;
      case AppTextScalePreset.extraLarge:
        return l.textScaleExtraLargeDesc;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final currentUser = ref.watch(authProvider).currentUser;
    final isAdmin = currentUser?.role.isAdmin ?? false;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l = AppLocalizations.of(context)!;

    Widget buildAdminCard() {
      if (!isAdmin) return const SizedBox.shrink();
      return AppCard(
        onTap: () => context.push('/super-admin'),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colorScheme.secondary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.admin_panel_settings_outlined,
                color: colorScheme.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.adminConsoleTitle, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    l.adminConsoleSubtitle,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: theme.textTheme.bodySmall?.color),
          ],
        ),
      );
    }

    Widget buildAdminPinCard() {
      if (!isAdmin) return const SizedBox.shrink();
      return AppCard(
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.pin_outlined,
                color: colorScheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.adminPinTitle, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    _hasAdminPin == true
                        ? l.adminPinSubtitleSet
                        : l.adminPinSubtitleNotSet,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (_checkingPin)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              OutlinedButton(
                onPressed: () => _showAdminPinDialog(l),
                child: Text(
                  _hasAdminPin == true ? l.changeAdminPin : l.setAdminPin,
                ),
              ),
          ],
        ),
      );
    }

    Widget buildAppearanceCard() {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.appearance, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(l.appearanceDescription, style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.system,
                    label: Text(l.systemTheme),
                    icon: const Icon(Icons.brightness_auto_outlined),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.light,
                    label: Text(l.lightTheme),
                    icon: const Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.dark,
                    label: Text(l.darkTheme),
                    icon: const Icon(Icons.dark_mode_outlined),
                  ),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (selection) {
                  notifier.setThemeMode(selection.first);
                },
              ),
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
            Text(l.languageLabel, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(l.languageDescription, style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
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
            Text(l.textSize, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(l.textSizeDescription, style: theme.textTheme.bodySmall),
            const SizedBox(height: 14),
            ...AppTextScalePreset.values.map((preset) {
              final isSelected = settings.textScalePreset == preset;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: isSelected
                      ? colorScheme.primary.withValues(alpha: 0.08)
                      : AppTheme.secondarySurfaceColor(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: isSelected
                          ? colorScheme.primary
                          : AppTheme.outlineColor(context),
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => notifier.setTextScalePreset(preset),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: isSelected
                                ? colorScheme.primary
                                : theme.textTheme.bodySmall?.color,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_presetLabel(preset, l)} (${(preset.scale * 100).round()}%)',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _presetDesc(preset, l),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.secondarySurfaceColor(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.preview,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(l.previewHeading, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(l.previewBody, style: theme.textTheme.bodySmall),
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
            Text(l.notificationPreferences, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              l.notificationPreferencesDesc,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                Icons.priority_high_rounded,
                color: AppTheme.statusDanger(context),
              ),
              title: Text(
                l.urgentAlertsTitle,
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(
                l.urgentAlertsDesc,
                style: theme.textTheme.bodySmall,
              ),
              value: settings.notifyInstantCritical,
              onChanged: notifier.setNotifyInstantCritical,
            ),
            const Divider(height: 16),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                Icons.summarize_outlined,
                color: colorScheme.primary,
              ),
              title: Text(
                l.dailySummaryTitle,
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(
                l.dailySummaryDesc,
                style: theme.textTheme.bodySmall,
              ),
              value: settings.notifyDailyDigest,
              onChanged: notifier.setNotifyDailyDigest,
            ),
          ],
        ),
      );
    }

    Widget buildAppUpdatesCard() {
      if (!isWindowsDesktop) return const SizedBox.shrink();
      final updateState = ref.watch(windowsUpdateProvider);
      final updateNotifier = ref.read(windowsUpdateProvider.notifier);
      final installedVersion = updateNotifier.installedBuild.displayVersion;

      String statusMessage = l.currentVersionLabel(installedVersion);
      if (updateState.phase == WindowsUpdatePhase.checking) {
        statusMessage = l.checkingForUpdatesLabel;
      } else if (updateState.phase == WindowsUpdatePhase.upToDate) {
        statusMessage = l.appUpToDateLabel(installedVersion);
      } else if (updateState.phase == WindowsUpdatePhase.available &&
          updateState.availableRelease != null) {
        statusMessage = l.updateAvailableTitle(
          updateState.availableRelease!.fullVersion,
        );
      } else if (updateState.phase == WindowsUpdatePhase.downloading) {
        statusMessage = l.downloadingUpdateLabel(
          (updateState.downloadProgress * 100).round(),
        );
      } else if (updateState.phase == WindowsUpdatePhase.verifying) {
        statusMessage = l.verifyingUpdateLabel;
      } else if (updateState.phase == WindowsUpdatePhase.installing) {
        statusMessage = l.installingUpdateLabel;
      } else if (updateState.phase == WindowsUpdatePhase.error &&
          updateState.errorMessage != null) {
        statusMessage = l.updateCheckFailedLabel(updateState.errorMessage!);
      }

      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.system_update_alt_rounded,
                    color: colorScheme.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.appUpdatesTitle, style: theme.textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        l.appUpdatesDesc,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.secondarySurfaceColor(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.currentVersionLabel(installedVersion),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.textTheme.bodySmall?.color,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    statusMessage,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: updateState.phase == WindowsUpdatePhase.error
                          ? AppTheme.statusDanger(context)
                          : null,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (updateState.phase == WindowsUpdatePhase.downloading ||
                      updateState.phase == WindowsUpdatePhase.verifying) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: updateState.phase ==
                                  WindowsUpdatePhase.downloading &&
                              updateState.downloadProgress > 0
                          ? updateState.downloadProgress
                          : null,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (updateState.availableRelease != null &&
                    (updateState.phase == WindowsUpdatePhase.available ||
                        updateState.phase == WindowsUpdatePhase.error))
                  FilledButton.icon(
                    onPressed: updateState.isBusy
                        ? null
                        : updateNotifier.downloadAndInstall,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(l.updateNowBtn),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: updateState.isBusy
                        ? null
                        : () => updateNotifier.checkForUpdates(),
                    icon: updateState.phase == WindowsUpdatePhase.checking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l.checkForUpdatesBtn),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(title: Text(l.settingsTitle)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (isAdmin) ...[
                  buildAdminCard(),
                  const SizedBox(height: 14),
                  buildAdminPinCard(),
                  const SizedBox(height: 14),
                ],
                if (isWindowsDesktop) ...[
                  buildAppUpdatesCard(),
                  const SizedBox(height: 14),
                ],
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 760) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                buildAppearanceCard(),
                                const SizedBox(height: 14),
                                buildLanguageCard(),
                                const SizedBox(height: 14),
                                buildNotificationsCard(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(child: buildTextSizeCard()),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        buildAppearanceCard(),
                        const SizedBox(height: 14),
                        buildLanguageCard(),
                        const SizedBox(height: 14),
                        buildTextSizeCard(),
                        const SizedBox(height: 14),
                        buildNotificationsCard(),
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
}
