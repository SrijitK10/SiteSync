import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/projects_provider.dart';
import '../theme/app_theme.dart';

class PinDeleteDialog extends ConsumerStatefulWidget {
  final String projectId;
  final String projectName;

  const PinDeleteDialog({
    super.key,
    required this.projectId,
    required this.projectName,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String projectId,
    required String projectName,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => PinDeleteDialog(
        projectId: projectId,
        projectName: projectName,
      ),
    );
  }

  @override
  ConsumerState<PinDeleteDialog> createState() => _PinDeleteDialogState();
}

class _PinDeleteDialogState extends ConsumerState<PinDeleteDialog> {
  final _nameConfirmController = TextEditingController();
  final _pinController = TextEditingController();

  bool _isCheckingPinStatus = true;
  bool _hasPinSet = true;
  bool _isSubmitting = false;
  String? _nameError;
  String? _pinError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _checkAdminPinStatus();
  }

  @override
  void dispose() {
    _nameConfirmController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _checkAdminPinStatus() async {
    try {
      final res = await apiClient.get('/users/me/has-admin-pin');
      if (mounted) {
        setState(() {
          _hasPinSet = res.data['hasPin'] == true;
          _isCheckingPinStatus = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCheckingPinStatus = false;
          _submitError = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _submit() async {
    final l = AppLocalizations.of(context)!;
    final typedName = _nameConfirmController.text.trim();
    if (typedName.toLowerCase() != widget.projectName.trim().toLowerCase()) {
      setState(() {
        _nameError = l.projectNameMismatchError;
        _pinError = null;
      });
      return;
    }

    final pin = _pinController.text.trim();
    if (pin.length != 4 || int.tryParse(pin) == null) {
      setState(() {
        _nameError = null;
        _pinError = l.pinMustBeFourDigits;
      });
      return;
    }

    setState(() {
      _nameError = null;
      _pinError = null;
      _submitError = null;
      _isSubmitting = true;
    });

    try {
      await apiClient.delete(
        '/projects/${widget.projectId}',
        data: {
          'projectName': widget.projectName.trim(),
          'pin': pin,
        },
      );

      await ref
          .read(projectsProvider.notifier)
          .removeProject(widget.projectId);
      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.projectDeletedSuccess)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = l.deleteProjectFailed(extractErrorMessage(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dangerColor = AppTheme.statusDanger(context);

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: dangerColor, size: 24),
          const SizedBox(width: 10),
          Expanded(child: Text(l.deleteProjectTitle)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: _isCheckingPinStatus
            ? const SizedBox(
                height: 100,
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.deleteProjectPermanentNote,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: dangerColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _nameConfirmController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l.typeProjectNamePrompt(widget.projectName),
                        hintText: widget.projectName,
                        errorText: _nameError,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (!_hasPinSet) ...[
                      Text(
                        l.setPinInSettingsHint,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextField(
                      controller: _pinController,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: l.enterAdminPinLabel,
                        hintText: '••••',
                        counterText: '',
                        errorText: _pinError,
                      ),
                    ),
                    if (_submitError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _submitError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: dangerColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed:
              _isSubmitting ? null : () => Navigator.pop(context, false),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: (_isCheckingPinStatus || _isSubmitting) ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: dangerColor),
          child: _isSubmitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(l.confirmDeleteBtn),
        ),
      ],
    );
  }
}
