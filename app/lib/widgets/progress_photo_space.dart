import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_localizations.dart';
import '../state/auth_provider.dart';
import '../theme/app_theme.dart';
import 'photo_upload_sheet.dart';

/// Displays stage-filtered progress photos for a task or area and opens the
/// unified [PhotoUploadSheet] and [PhotoViewerScreen].
class ProgressPhotoSpace extends ConsumerStatefulWidget {
  final String projectId;
  final String projectName;
  final String? flatOrTaskTitle;
  final String? flatNumber;
  final String? taskTitle;
  final String? taskId;
  final List<dynamic> images;
  final List<dynamic>? initialAttachments;
  final int dailyMediaLimit;
  final bool canUpload;
  final VoidCallback? onPhotoAdded;
  final dynamic onAttachmentAdded;

  const ProgressPhotoSpace({
    super.key,
    required this.projectId,
    required this.projectName,
    this.flatOrTaskTitle,
    this.flatNumber,
    this.taskTitle,
    this.taskId,
    this.images = const [],
    this.initialAttachments,
    this.dailyMediaLimit = 5,
    this.canUpload = true,
    this.onPhotoAdded,
    this.onAttachmentAdded,
  });

  @override
  ConsumerState<ProgressPhotoSpace> createState() =>
      _ProgressPhotoSpaceState();
}

class _ProgressPhotoSpaceState extends ConsumerState<ProgressPhotoSpace> {
  String _selectedStage = 'all';
  final List<Map<String, dynamic>> _localAdditions = [];

  List<dynamic> get _allImages {
    final base = widget.initialAttachments ?? widget.images;
    if (_localAdditions.isEmpty) return base;
    final seenSyncIds = base
        .map((e) => e is Map ? e['client_sync_id']?.toString() : null)
        .whereType<String>()
        .toSet();
    final unseen = _localAdditions
        .where((p) => !seenSyncIds.contains(p['client_sync_id']?.toString()))
        .toList();
    return [...unseen, ...base];
  }

  String get _displayTitle =>
      widget.flatOrTaskTitle ??
      widget.taskTitle ??
      widget.flatNumber ??
      widget.projectName;

  int get _todayUploadCount {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    return _allImages.where((img) {
      final dateStr = (img['date'] ?? img['created_at'])?.toString();
      if (dateStr == null) return false;
      final dt = DateTime.tryParse(dateStr);
      return dt != null && dt.isAfter(todayStart);
    }).length;
  }

  bool get _isDailyLimitReached {
    final user = ref.read(authProvider).currentUser;
    final isSiteManager = user != null && user.role.value == 'site_manager';
    if (!isSiteManager || widget.dailyMediaLimit <= 0) return false;
    return _todayUploadCount >= widget.dailyMediaLimit;
  }

  Future<void> _openUploadSheet() async {
    final l = AppLocalizations.of(context)!;
    if (_isDailyLimitReached) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.dailyLimitReachedTitle),
          content: Text(l.dailyLimitReachedMsg(widget.dailyMediaLimit)),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.understoodBtn),
            ),
          ],
        ),
      );
      return;
    }

    final result = await PhotoUploadSheet.show(
      context,
      projectId: widget.projectId,
      projectName: widget.projectName,
      taskId: widget.taskId,
      taskOrAreaTitle: _displayTitle,
      allowMultiple: false,
      allowVoiceNote: true,
      showCaption: true,
    );

    if (result == null || !mounted) return;
    setState(() {
      _localAdditions.insertAll(0, result.payloads);
    });
    widget.onPhotoAdded?.call();
    if (widget.onAttachmentAdded != null) {
      for (final payload in result.payloads) {
        try {
          widget.onAttachmentAdded(payload);
        } catch (_) {
          widget.onAttachmentAdded();
        }
      }
    }
  }

  void _openViewer(List<dynamic> images, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhotoViewerScreen(
          images: images,
          initialIndex: index,
          projectName: widget.projectName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final allImages = _allImages;
    final filtered = allImages.where((img) {
      if (_selectedStage == 'all') return true;
      return (img['stage'] ?? 'during').toString().toLowerCase() ==
          _selectedStage;
    }).toList();

    final limitColor =
        _isDailyLimitReached ? AppTheme.statusDanger(context) : cs.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: limitColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: limitColor.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.photo_camera_outlined, size: 15, color: limitColor),
                  const SizedBox(width: 6),
                  Text(
                    widget.dailyMediaLimit > 0
                        ? l.photosLimitCountToday(
                            _todayUploadCount,
                            widget.dailyMediaLimit,
                          )
                        : l.photosCountToday(_todayUploadCount),
                    style: AppTheme.tabular(
                      TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: limitColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.canUpload)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: _openUploadSheet,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: Text(l.addPhotoBtn),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _stageFilterChip('all', l.filterAllCount(allImages.length)),
              const SizedBox(width: 6),
              _stageFilterChip('before', l.stageBefore),
              const SizedBox(width: 6),
              _stageFilterChip('during', l.stageDuring),
              const SizedBox(width: 6),
              _stageFilterChip('after', l.stageAfter),
              const SizedBox(width: 6),
              _stageFilterChip('blocker', l.stageBlocker),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
            decoration: AppTheme.cardDecoration(context, radius: 10),
            child: Text(
              _selectedStage == 'all'
                  ? l.noPhotosYet
                  : l.noPhotosForStage(
                      PhotoUploadSheet.stageLabel(context, _selectedStage),
                    ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          )
        else
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, idx) {
                final img = filtered[idx] as Map? ?? const {};
                final url = (img['url'] ?? '').toString();
                final stage = (img['stage'] ?? 'during').toString();
                final hasVoice =
                    (img['voice_note_url'] ?? '').toString().isNotEmpty;

                return InkWell(
                  onTap: url.isEmpty ? null : () => _openViewer(filtered, idx),
                  borderRadius: BorderRadius.circular(10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(
                      children: [
                        Container(
                          width: 112,
                          height: 112,
                          color: AppTheme.secondarySurfaceColor(context),
                          child: url.isEmpty
                              ? Icon(
                                  Icons.schedule_rounded,
                                  color: cs.onSurfaceVariant,
                                )
                              : Image.network(
                                  url,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.broken_image_outlined,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                        ),
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              PhotoUploadSheet.stageLabel(context, stage),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        if (hasVoice)
                          Positioned(
                            bottom: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: cs.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.mic_rounded,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _stageFilterChip(String stageKey, String label) {
    final isSelected = _selectedStage == stageKey;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (val) {
        if (val) setState(() => _selectedStage = stageKey);
      },
    );
  }
}
