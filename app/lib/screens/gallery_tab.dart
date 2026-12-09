import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../state/unread_tracker_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/photo_upload_sheet.dart';
import '../widgets/sync_status_pill.dart';

export '../widgets/photo_upload_sheet.dart'
    show cloudinaryCloudName, cloudinaryUploadPreset;

/// Project-wide progress photo feed backed by [PhotoUploadSheet] (Camera +
/// Gallery + Defect Markup + Voice Note) and [PhotoViewerScreen].
class GalleryTab extends ConsumerStatefulWidget {
  final String projectId;
  final String projectName;
  final ValueChanged<List<dynamic>>? onImagesViewed;

  const GalleryTab({
    super.key,
    required this.projectId,
    required this.projectName,
    this.onImagesViewed,
  });

  @override
  ConsumerState<GalleryTab> createState() => _GalleryTabState();
}

class _GalleryTabState extends ConsumerState<GalleryTab> {
  List<dynamic> _images = [];
  bool _isLoading = true;
  String? _loadError;
  String _selectedStage = 'all';
  int _dailyMediaLimit = 5;

  @override
  void initState() {
    super.initState();
    _fetchImages();
  }

  Future<void> _fetchImages() async {
    setState(() {
      _isLoading = _images.isEmpty;
      _loadError = null;
    });
    try {
      final res = await apiClient.get('/projects/${widget.projectId}/images');
      final images = res.data is List ? List<dynamic>.from(res.data) : [];
      try {
        final pRes = await apiClient.get('/projects/${widget.projectId}');
        if (pRes.data is Map && pRes.data['daily_media_limit'] != null) {
          _dailyMediaLimit = (pRes.data['daily_media_limit'] as num).toInt();
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          _images = images;
          _isLoading = false;
        });
      }
      final userId = ref.read(authProvider).currentUser?.id;
      if (userId != null) {
        await ref.read(unreadTrackerProvider.notifier).markProgressVisited(
          userId: userId,
          projectId: widget.projectId,
          images: images,
        );
      }
      widget.onImagesViewed?.call(images);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = extractErrorMessage(e);
        });
      }
    }
  }

  int get _todayUploadCount {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    return _images.where((img) {
      final dateStr = (img['date'] ?? img['created_at'])?.toString();
      if (dateStr == null) return false;
      final dt = DateTime.tryParse(dateStr);
      return dt != null && dt.isAfter(todayStart);
    }).length;
  }

  bool get _isDailyLimitReached {
    final user = ref.read(authProvider).currentUser;
    final isSiteManager = user != null && user.role.value == 'site_manager';
    if (!isSiteManager || _dailyMediaLimit <= 0) return false;
    return _todayUploadCount >= _dailyMediaLimit;
  }

  List<List<dynamic>> _groupByPost() {
    final List<List<dynamic>> posts = [];
    final filtered = _images.where((img) {
      if (_selectedStage == 'all') return true;
      return (img['stage'] ?? 'during').toString().toLowerCase() ==
          _selectedStage;
    }).toList();

    for (final img in filtered) {
      if (posts.isEmpty) {
        posts.add([img]);
        continue;
      }

      final lastImg = posts.last.last;
      final dt1 = DateTime.tryParse((img['date'] ?? '').toString());
      final dt2 = DateTime.tryParse((lastImg['date'] ?? '').toString());

      bool sameGroup = false;
      if (img['caption'] == lastImg['caption']) {
        if (dt1 != null && dt2 != null) {
          sameGroup = dt1.difference(dt2).inMinutes.abs() <= 5;
        } else if (dt1 == null && dt2 == null) {
          sameGroup = true;
        }
      }

      if (sameGroup) {
        posts.last.add(img);
      } else {
        posts.add([img]);
      }
    }
    return posts;
  }

  Future<void> _openAddPhotosSheet() async {
    final l = AppLocalizations.of(context)!;
    if (_isDailyLimitReached) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.dailyLimitReachedTitle),
          content: Text(l.dailyLimitReachedMsg(_dailyMediaLimit)),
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
      allowMultiple: true,
      allowVoiceNote: true,
      showCaption: true,
    );

    if (result != null && mounted) {
      await _fetchImages();
    }
  }

  Future<void> _shareImages(List<dynamic> images, String caption) async {
    final l = AppLocalizations.of(context)!;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.preparingShare)),
      );
    }
    try {
      final tempDir = await getTemporaryDirectory();
      final dio = Dio();
      final List<XFile> files = [];

      for (int i = 0; i < images.length; i++) {
        final savePath =
            '${tempDir.path}/share_${DateTime.now().millisecondsSinceEpoch}_$i.jpg';
        await dio.download(images[i]['url'].toString(), savePath);
        files.add(XFile(savePath));
      }

      final shareText = caption.isNotEmpty ? caption : widget.projectName;
      await SharePlus.instance.share(
        ShareParams(files: files, text: shareText, subject: shareText),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.shareFailed(e.toString()))),
        );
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
    final canEdit = ref.watch(authProvider).currentUser?.role.canEdit ?? false;
    final isWide = MediaQuery.sizeOf(context).width >= 640;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null && _images.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.connectionError, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _fetchImages, child: Text(l.retry)),
            ],
          ),
        ),
      );
    }

    final posts = _groupByPost();
    final limitColor =
        _isDailyLimitReached ? AppTheme.statusDanger(context) : cs.primary;

    return Scaffold(
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(
                bottom: BorderSide(color: AppTheme.outlineColor(context)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: limitColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: limitColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        _dailyMediaLimit > 0
                            ? l.photosLimitCountToday(
                                _todayUploadCount,
                                _dailyMediaLimit,
                              )
                            : l.photosCountToday(_todayUploadCount),
                        style: AppTheme.tabular(
                          TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: limitColor,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    const SyncStatusPill(),
                    IconButton(
                      tooltip: l.refresh,
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: _fetchImages,
                    ),
                    if (canEdit && isWide) ...[
                      const SizedBox(width: 4),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _openAddPhotosSheet,
                        icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                        label: Text(l.addPhotosBtn),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text(l.filterAllCount(_images.length)),
                        selected: _selectedStage == 'all',
                        onSelected: (val) {
                          if (val) setState(() => _selectedStage = 'all');
                        },
                      ),
                      const SizedBox(width: 8),
                      ...['before', 'during', 'after', 'blocker'].map((stage) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              PhotoUploadSheet.stageLabel(context, stage),
                            ),
                            selected: _selectedStage == stage,
                            onSelected: (val) {
                              if (val) setState(() => _selectedStage = stage);
                            },
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: posts.isEmpty
                ? RefreshIndicator(
                    onRefresh: _fetchImages,
                    child: ListView(
                      children: [
                        const SizedBox(height: 80),
                        Center(
                          child: Column(
                            children: [
                              Icon(
                                Icons.photo_library_outlined,
                                size: 48,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                l.galleryEmpty,
                                style: TextStyle(color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _fetchImages,
                    child: ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        16,
                        16,
                        isWide ? 24 : 96,
                      ),
                      itemCount: posts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (context, groupIndex) {
                        final groupImages = posts[groupIndex];
                        final first = groupImages.first as Map? ?? const {};
                        final parsedDate = DateTime.tryParse(
                          (first['date'] ?? first['created_at'] ?? '')
                              .toString(),
                        );
                        final dateFormatted = parsedDate != null
                            ? DateFormat(
                                'dd MMM yyyy · h:mm a',
                              ).format(parsedDate.toLocal())
                            : '';
                        final uploader =
                            first['uploadedBy']?['name']?.toString().trim() ??
                                l.unknownUser;
                        final caption =
                            first['caption']?.toString().trim() ?? '';
                        final stage = (first['stage'] ?? '').toString();

                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 960),
                            child: StaggeredEntrance(
                              index: groupIndex,
                              child: AppCard(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                  Row(
                                    children: [
                                      if (dateFormatted.isNotEmpty)
                                        Text(
                                          dateFormatted,
                                          style: AppTheme.tabular(
                                            TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: cs.primary,
                                            ),
                                          ),
                                        ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '· ${l.photoCountLabel(groupImages.length)}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                      if (stage.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: PhotoUploadSheet.stageColor(
                                              context,
                                              stage,
                                            ).withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            PhotoUploadSheet.stageLabel(
                                              context,
                                              stage,
                                            ),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  PhotoUploadSheet.stageColor(
                                                    context,
                                                    stage,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ],
                                      const Spacer(),
                                      IconButton(
                                        constraints: const BoxConstraints(
                                          minWidth: 44,
                                          minHeight: 44,
                                        ),
                                        tooltip: l.shareBtn,
                                        icon: const Icon(Icons.share_rounded),
                                        onPressed: () =>
                                            _shareImages(groupImages, caption),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  SizedBox(
                                    height: isWide ? 200 : 160,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: groupImages.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(width: 10),
                                      itemBuilder: (_, imgIndex) {
                                        final img =
                                            groupImages[imgIndex] as Map? ??
                                                const {};
                                        final url =
                                            (img['url'] ?? '').toString();
                                        final hasVoice =
                                            (img['voice_note_url'] ?? '')
                                                .toString()
                                                .isNotEmpty;
                                        return InkWell(
                                          onTap: () => _openViewer(
                                            groupImages,
                                            imgIndex,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            child: Stack(
                                              children: [
                                                Container(
                                                  width: isWide ? 200 : 160,
                                                  color: AppTheme
                                                      .secondarySurfaceColor(
                                                        context,
                                                      ),
                                                  child: Image.network(
                                                    url,
                                                    fit: BoxFit.cover,
                                                    errorBuilder:
                                                        (_, _, _) => Center(
                                                      child: Icon(
                                                        Icons
                                                            .broken_image_outlined,
                                                        color: cs
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                if (hasVoice)
                                                  Positioned(
                                                    bottom: 8,
                                                    right: 8,
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.all(
                                                            5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: cs.primary,
                                                        shape: BoxShape.circle,
                                                      ),
                                                      child: const Icon(
                                                        Icons.mic_rounded,
                                                        size: 14,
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
                                  if (caption.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Text(
                                      caption,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text(
                                    l.byUploader(uploader),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: (canEdit && !isWide)
          ? FloatingActionButton.extended(
              onPressed: _openAddPhotosSheet,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(l.addPhotosBtn),
            )
          : null,
    );
  }
}
