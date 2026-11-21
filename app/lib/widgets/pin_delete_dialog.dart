import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    } catch (_) {
      if (mounted) {
        setState(() => _isCheckingPinStatus = false);
      }
    }
  }

  Future<void> _submit() async {
    final typedName = _nameConfirmController.text.trim();
    if (typedName != widget.projectName.trim()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Typed project name does not match.')),
      );
      return;
    }

    final pin = _pinController.text.trim();
    if (pin.length != 4 || int.tryParse(pin) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your 4-digit Admin PIN.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await apiClient.delete(
        '/projects/${widget.projectId}',
        data: {
          'projectName': typedName,
          'pin': pin,
        },
      );

      ref.invalidate(projectsProvider);
      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Project "${widget.projectName}" permanently deleted.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: ${extractErrorMessage(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingPinStatus) {
      return const AlertDialog(
        content: SizedBox(
          height: 100,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return AlertDialog(
      backgroundColor: AppTheme.surface,
      title: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppTheme.danger, size: 28),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Permanent Project Deletion',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This action is irreversible. All flats, milestones, checklists, attendance, and material records will be permanently removed.',
              style: TextStyle(fontSize: 13, color: AppTheme.danger, height: 1.4),
            ),
            const SizedBox(height: 16),
            Text(
              'Step 1: Type the exact project name "${widget.projectName}" to confirm:',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _nameConfirmController,
              decoration: InputDecoration(
                hintText: widget.projectName,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _hasPinSet
                  ? 'Step 2: Enter your 4-digit Admin PIN:'
                  : 'Step 2: Set your 4-digit Admin PIN to secure this and future deletions:',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: InputDecoration(
                hintText: '••••',
                filled: true,
                counterText: '',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Confirm Permanent Delete'),
        ),
      ],
    );
  }
}
