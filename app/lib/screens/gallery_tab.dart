import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text_field.dart';
import '../widgets/desktop_section_shell.dart';
import '../services/api_client.dart';
import '../state/auth_provider.dart';
import '../state/unread_tracker_provider.dart';
import '../services/watermark_service.dart';
import '../widgets/defect_markup_dialog.dart';
import '../widgets/sync_status_pill.dart';
import '../state/sync_queue_provider.dart';
import '../state/location_provider.dart';
import 'package:intl/intl.dart';

const String cloudinaryCloudName = 'decj8mbhf';
const String cloudinaryUploadPreset = 'rupayan';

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
  bool _isUploading = false;
  final ImagePicker _picker = ImagePicker();
  String _selectedStage = 'all'; // 'all', 'before', 'during', 'after', 'blocker'
  int _dailyMediaLimit = 5;

  @override
  void initState() {
    super.initState();
    _fetchImages();
  }

  Future<void> _fetchImages() async {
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
      await _markImagesAsViewed(images);
      widget.onImagesViewed?.call(images);
    } catch (e) {
      debugPrint('Failed to load images: $e');
      if (mounted) setState(() => _isLoading = false);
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

  Future<void> _markImagesAsViewed(List<dynamic> images) async {
    final userId = ref.read(authProvider).currentUser?.id;
    if (userId == null) return;

    await ref
        .read(unreadTrackerProvider.notifier)
        .markProgressVisited(
          userId: userId,
          projectId: widget.projectId,
          images: images,
        );
  }

  // Groups images by date, preserving insertion order (newest first)
  List<List<dynamic>> _groupByPost() {
    final List<List<dynamic>> posts = [];
    final filtered = _images.where((img) {
      if (_selectedStage == 'all') return true;
      return (img['stage'] ?? 'general') == _selectedStage;
    }).toList();

    for (final img in filtered) {
      if (posts.isEmpty) {
        posts.add([img]);
        continue;
      }

      final lastPost = posts.last;
      final lastImg = lastPost.last;

      final dt1 = DateTime.tryParse(img['date'] ?? '');
      final dt2 = DateTime.tryParse(lastImg['date'] ?? '');

      bool sameGroup = false;
      if (dt1 != null && dt2 != null && img['caption'] == lastImg['caption']) {
        if (dt1.difference(dt2).inMinutes.abs() <= 5) {
          sameGroup = true;
        }
      } else if (dt1 == null &&
          dt2 == null &&
          img['caption'] == lastImg['caption']) {
        sameGroup = true;
      }

      if (sameGroup) {
        lastPost.add(img);
      } else {
        posts.add([img]);
      }
    }
    return posts;
  }

  void _openFullscreen(List<dynamic> images, int initialIndex) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullscreenViewer(
          images: images,
          initialIndex: initialIndex,
          projectName: widget.projectName,
        ),
      ),
    );
  }

  Future<void> _pickAndUploadImage() async {
    if (_isDailyLimitReached) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Daily Limit Reached'),
          content: Text(
            'You have reached the daily photo proof limit of $_dailyMediaLimit photos for this site today.\n\nPlease contact an Admin if you need an override.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Understood'),
            ),
          ],
        ),
      );
      return;
    }

    List<XFile> images = await _picker.pickMultiImage(imageQuality: 70);
    if (images.isEmpty) return;

    final captionController = TextEditingController();
    String selectedStage = 'during';
    bool dialogCanceled = true;

    if (!mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: AppTheme.background,
              title: Text(
                'Preview (${images.length})',
                style: AppTheme.heading,
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 180),
                        child: GridView.builder(
                          shrinkWrap: true,
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                          itemCount: images.length,
                          itemBuilder: (context, index) {
                            return Stack(
                              children: [
                                Positioned.fill(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.file(
                                      File(images[index].path),
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  bottom: 2,
                                  right: 2,
                                  child: InkWell(
                                    onTap: () async {
                                      final marked = await DefectMarkupDialog.show(
                                        context,
                                        imageFile: File(images[index].path),
                                      );
                                      if (marked != null) {
                                        setDialogState(() {
                                          images[index] = XFile(marked.path);
                                        });
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Icon(Icons.edit, size: 12, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text('Stage / Phase:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        children: ['before', 'during', 'after', 'blocker'].map((s) {
                          final isSel = selectedStage == s;
                          return ChoiceChip(
                            label: Text(s.toUpperCase(), style: const TextStyle(fontSize: 10)),
                            selected: isSel,
                            onSelected: (val) {
                              if (val) setDialogState(() => selectedStage = s);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        label: 'GROUP CAPTION',
                        hint: 'Describe progress...',
                        controller: captionController,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: Colors.red)),
                ),
                TextButton(
                  onPressed: () async {
                    final List<XFile> newImgs = await _picker.pickMultiImage(imageQuality: 70);
                    if (newImgs.isNotEmpty) {
                      setDialogState(() => images = newImgs);
                    }
                  },
                  child: Text('Reselect', style: TextStyle(color: AppTheme.primary)),
                ),
                AppButton(
                  text: 'Upload',
                  onPressed: () {
                    dialogCanceled = false;
                    Navigator.pop(ctx);
                  },
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted || dialogCanceled) {
      captionController.dispose();
      return;
    }

    setState(() => _isUploading = true);

    try {
      final position = ref.read(userLocationProvider).asData?.value;
      final isOffSite = ref.read(activeGeofenceMismatchProvider(widget.projectId)) != null;

      final cloudinary = CloudinaryPublic(cloudinaryCloudName, cloudinaryUploadPreset, cache: false);

      for (var img in images) {
        // Watermark image
        final watermarked = await WatermarkService.watermarkImage(
          imageFile: File(img.path),
          projectName: widget.projectName,
          taskOrAreaTitle: 'Project Progress',
          stage: selectedStage,
          latitude: position?.latitude,
          longitude: position?.longitude,
          isOffSite: isOffSite,
        );

        final syncId = generateClientSyncId();
        final endpoint = '/projects/${widget.projectId}/images';
        final payload = {
          'caption': captionController.text.trim(),
          'stage': selectedStage,
          'gps_lat': position?.latitude,
          'gps_lng': position?.longitude,
          'off_site_logged': isOffSite,
          'client_sync_id': syncId,
          'date': DateTime.now().toIso8601String(),
        };

        try {
          final response = await cloudinary.uploadFile(
            CloudinaryFile.fromFile(
              watermarked.path,
              resourceType: CloudinaryResourceType.Image,
              folder: widget.projectName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_'),
            ),
          );
          payload['url'] = response.secureUrl;
          await apiClient.post(endpoint, data: payload);
        } catch (uploadErr) {
          debugPrint('[GalleryTab] Upload error, enqueuing offline: $uploadErr');
          await ref.read(syncQueueServiceProvider).enqueue(
            clientSyncId: syncId,
            endpoint: endpoint,
            method: 'POST',
            payload: payload,
            localFilePath: watermarked.path,
          );
        }
      }

      _fetchImages();
    } catch (e) {
      debugPrint('Error uploading image: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload process note: $e')),
        );
      }
    } finally {
      captionController.dispose();
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _shareImages(List<dynamic> images, String caption) async {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preparing images to share...')),
      );
    }
    try {
      final tempDir = await getTemporaryDirectory();
      final dio = Dio();
      final List<XFile> files = [];

      for (int i = 0; i < images.length; i++) {
        final savePath =
            '${tempDir.path}/share_${images[i]['date'] ?? 'img'}_$i.jpg';
        await dio.download(images[i]['url'], savePath);
        files.add(XFile(savePath));
      }

      final shareText = caption.isNotEmpty ? caption : widget.projectName;
      // ignore: deprecated_member_use
      await Share.shareXFiles(files, text: shareText, subject: shareText);
    } catch (e) {
      debugPrint('Error sharing images: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to share: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final posts = _groupByPost();
    final isWindows = isWindowsDesktop;

    Widget buildFeed({required bool desktop}) {
      final headerFilterBar = Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F1A2A) : const Color(0xFFF8FAFC),
          border: Border(bottom: BorderSide(color: Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
        ),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('All (${_images.length})', style: const TextStyle(fontSize: 11)),
                      selected: _selectedStage == 'all',
                      onSelected: (val) {
                        if (val) setState(() => _selectedStage = 'all');
                      },
                    ),
                    const SizedBox(width: 6),
                    ...['before', 'during', 'after', 'blocker'].map((s) {
                      final isSel = _selectedStage == s;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(s == 'blocker' ? 'Blockers' : s.toUpperCase(), style: const TextStyle(fontSize: 11)),
                          selected: isSel,
                          onSelected: (val) {
                            if (val) setState(() => _selectedStage = s);
                          },
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Daily Limit Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _isDailyLimitReached ? Colors.red.withValues(alpha: 0.15) : AppTheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _isDailyLimitReached ? Colors.red : AppTheme.primary.withValues(alpha: 0.3)),
              ),
              child: Text(
                _dailyMediaLimit > 0 ? '$_todayUploadCount/$_dailyMediaLimit today' : '$_todayUploadCount today',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: _isDailyLimitReached ? Colors.red : AppTheme.primary,
                ),
              ),
            ),
          ],
        ),
      );

      if (_images.isEmpty) {
        final emptyBody = CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'No progress images recorded.',
                  style: AppTheme.body.copyWith(color: AppTheme.textSecondary),
                ),
              ),
            ),
          ],
        );
        return Column(
          children: [
            headerFilterBar,
            Expanded(
              child: desktop
                  ? DesktopSurfaceCard(child: emptyBody)
                  : RefreshIndicator(onRefresh: _fetchImages, child: emptyBody),
            ),
          ],
        );
      }

      final listBody = RefreshIndicator(
        onRefresh: _fetchImages,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 16, 16, desktop ? 16 : 80),
          itemCount: posts.length,
          itemBuilder: (context, groupIndex) {
            final groupImages = posts[groupIndex];
            final rawDate = groupImages.first['date'] ?? 'Unknown';
            final dateFormatted = rawDate != 'Unknown' && rawDate.isNotEmpty
                ? DateFormat(
                    'MMM dd, yyyy  h:mm a',
                  ).format(DateTime.parse(rawDate).toLocal())
                : 'Unknown Date';
            final uploaderName =
                groupImages.first['uploadedBy']?['name'] ?? 'Unknown User';
            final caption = groupImages.first['caption']?.toString() ?? '';
            final stage = groupImages.first['stage']?.toString();

            final postContent = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      dateFormatted,
                      style: AppTheme.label.copyWith(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '· ${groupImages.length} photo${groupImages.length > 1 ? 's' : ''}',
                      style: AppTheme.label.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    if (stage != null && stage.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: stage == 'blocker'
                              ? Colors.red.withValues(alpha: 0.15)
                              : Colors.blue.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          stage.toUpperCase(),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: stage == 'blocker' ? Colors.red : Colors.blue,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    IconButton(
                      onPressed: () => _shareImages(groupImages, caption),
                      icon: Icon(
                        Icons.share,
                        size: 18,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: desktop ? 220 : 160,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: groupImages.length,
                    itemBuilder: (context, imgIndex) {
                      final img = groupImages[imgIndex];
                      return GestureDetector(
                        onTap: () => _openFullscreen(groupImages, imgIndex),
                        child: Container(
                          width: desktop ? 220 : 160,
                          margin: EdgeInsets.only(
                            right: imgIndex < groupImages.length - 1 ? 10 : 0,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              desktop ? 16 : 10,
                            ),
                            child: Image.network(
                              img['url'],
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(
                                    color: Colors.grey[200],
                                    child: const Icon(
                                      Icons.broken_image,
                                      color: Colors.grey,
                                    ),
                                  ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                if (caption.isNotEmpty)
                  Text(
                    caption,
                    style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                const SizedBox(height: 4),
                Text(
                  'By $uploaderName',
                  style: AppTheme.label.copyWith(color: AppTheme.textSecondary),
                ),
              ],
            );

            return Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: desktop
                  ? DesktopSurfaceCard(child: postContent)
                  : postContent,
            );
          },
        ),
      );

      return Column(
        children: [
          headerFilterBar,
          Expanded(child: listBody),
        ],
      );
    }

    if (isWindows) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: DesktopSectionShell(
          title: 'Project gallery',
          actions: [
            const SyncStatusPill(),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _fetchImages,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Refresh feed'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
            FilledButton.icon(
              onPressed: _isUploading ? null : _pickAndUploadImage,
              icon: const Icon(Icons.add_a_photo_rounded),
              label: Text(_isUploading ? 'Uploading...' : 'Add photos'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ],
          child: buildFeed(desktop: true),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppTheme.primary,
        onPressed: _isUploading ? null : _pickAndUploadImage,
        child: _isUploading
            ? SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  color: AppTheme.surface,
                  strokeWidth: 2,
                ),
              )
            : Icon(Icons.add_a_photo, color: AppTheme.surface),
      ),
      body: buildFeed(desktop: false),
    );
  }
}

// ─── Full-Screen Viewer ───────────────────────────────────────────────────────

class _FullscreenViewer extends StatefulWidget {
  final List<dynamic> images;
  final int initialIndex;
  final String projectName;

  const _FullscreenViewer({
    required this.images,
    required this.initialIndex,
    required this.projectName,
  });

  @override
  State<_FullscreenViewer> createState() => _FullscreenViewerState();
}

class _FullscreenViewerState extends State<_FullscreenViewer> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _shareImage(
    String url,
    String dateString,
    String caption,
  ) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final savePath = '${tempDir.path}/progress_$dateString.jpg';
      await Dio().download(url, savePath);
      final shareText = caption.isNotEmpty ? caption : widget.projectName;
      // ignore: deprecated_member_use
      await Share.shareXFiles(
        [XFile(savePath)],
        text: shareText,
        subject: shareText,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to share: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = widget.images[_currentIndex];
    final dateString = img['date'] ?? '';
    final dateFormatted = dateString.isNotEmpty
        ? DateFormat('MMM dd, yyyy').format(DateTime.parse(dateString))
        : 'Unknown Date';
    final caption = img['caption']?.toString() ?? '';
    final uploader = img['uploadedBy']?['name'] ?? 'Unknown';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${_currentIndex + 1} / ${widget.images.length}',
          style: const TextStyle(color: Colors.white, fontSize: 14),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: Colors.white),
            onPressed: () => _shareImage(img['url'], dateString, caption),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Swipeable + zoomable images
          PageView.builder(
            controller: _pageController,
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _currentIndex = i),
            itemBuilder: (context, index) {
              return InteractiveViewer(
                minScale: 0.8,
                maxScale: 5.0,
                child: Center(
                  child: Image.network(
                    widget.images[index]['url'],
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.broken_image,
                      color: Colors.grey,
                      size: 60,
                    ),
                  ),
                ),
              );
            },
          ),
          // Bottom info overlay
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (caption.isNotEmpty)
                    Text(
                      caption,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    '$uploader · $dateFormatted',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
