import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

class DesktopAuthMethodSelector extends StatelessWidget {
  const DesktopAuthMethodSelector({
    super.key,
    required this.useMobileOtp,
    required this.onChanged,
  });

  final bool useMobileOtp;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment<bool>(
            value: false,
            icon: const Icon(Icons.email_outlined, size: 18),
            label: Text(l.authMethodEmail, overflow: TextOverflow.ellipsis),
          ),
          ButtonSegment<bool>(
            value: true,
            icon: const Icon(Icons.sms_outlined, size: 18),
            label: Text(l.authMethodMobileOtp, overflow: TextOverflow.ellipsis),
          ),
        ],
        selected: {useMobileOtp},
        onSelectionChanged: (selection) => onChanged(selection.first),
      ),
    );
  }
}

class DesktopOtpWaitingCard extends StatelessWidget {
  const DesktopOtpWaitingCard({
    super.key,
    required this.phoneNumber,
    required this.onReopenBrowser,
    required this.onCancel,
  });

  final String phoneNumber;
  final VoidCallback onReopenBrowser;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.secondarySurfaceColor(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.outlineColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l.browserOtpWaitingTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            l.browserOtpWaitingSubtitle(phoneNumber),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: onCancel,
                child: Text(l.cancel),
              ),
              OutlinedButton.icon(
                onPressed: onReopenBrowser,
                icon: const Icon(Icons.open_in_browser_rounded, size: 18),
                label: Text(l.openBrowserAgain),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
