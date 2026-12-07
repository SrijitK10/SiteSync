import 'dart:async';
import 'dart:io';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/watermark_service.dart';
import '../state/auth_provider.dart';
import '../state/location_provider.dart';
import '../state/sync_queue_provider.dart';
import '../theme/app_theme.dart';
import 'app_text_field.dart';
import 'defect_markup_dialog.dart';

const String cloudinaryCloudName = 'decj8mbhf';
const String cloudinaryUploadPreset = 'rupayan';

/// Result returned when [PhotoUploadSheet] commits photos online or queues offline.
class PhotoUploadResult {
  final List<Map<String, dynamic>> payloads;
  final bool queuedOffline;

  const PhotoUploadResult({
    required this.payloads,
    required this.queuedOffline,
  });
}

/// Single cohesive sheet for adding site or task progress photos:
/// Source (Camera / Gallery) -> Stage -> Optional Defect Markup & 10s Voice Note -> Caption -> Upload.
class PhotoUploadSheet extends ConsumerStatefulWidget {
  final String projectId;
  final String projectName;
  final String? taskId;
  final String? taskOrAreaTitle;
  final bool allowMultiple;
  final bool allowVoiceNote;
  final bool showCaption;

  const PhotoUploadSheet({
    super.key,
    required this.projectId,
    required this.projectName,
    this.taskId,
    this.taskOrAreaTitle,
    this.allowMultiple = true,
    this.allowVoiceNote = true,
    this.showCaption = true,
  });

  /// Opens the single-sheet photo uploader via [AppTheme.showAdaptiveSheet].
  static Future<PhotoUploadResult?> show(
    BuildContext context, {
    required String projectId,
    required String projectName,
    String? taskId,
    String? taskOrAreaTitle,
    bool allowMultiple = true,
    bool allowVoiceNote = true,
    bool showCaption = true,
  }) {
    return AppTheme.showAdaptiveSheet<PhotoUploadResult>(
      context: context,
      maxWidth: 560,
      builder: (_) => PhotoUploadSheet(
        projectId: projectId,
        projectName: projectName,
        taskId: taskId,
        taskOrAreaTitle: taskOrAreaTitle,
        allowMultiple: allowMultiple,
        allowVoiceNote: allowVoiceNote,
        showCaption: showCaption,
      ),
    );
  }

  /// Localized label helper for stage slugs (`before`, `during`, `after`, `blocker`).
  static String stageLabel(BuildContext context, String stage) {
    final l = AppLocalizations.of(context)!;
    switch (stage.toLowerCase()) {
      case 'before':
        return l.stageBefore;
      case 'after':
        return l.stageAfter;
      case 'blocker':
        return l.stageBlocker;
      case 'during':
      default:
        return l.stageDuring;
    }
  }

  /// Semantic tint color for stage pills (`before`, `during`, `after`, `blocker`).
  static Color stageColor(BuildContext context, String stage) {
    final cs = Theme.of(context).colorScheme;
    switch (stage.toLowerCase()) {
      case 'before':
        return cs.onSurfaceVariant;
      case 'after':
        return AppTheme.statusSuccess(context);
      case 'blocker':
        return AppTheme.statusDanger(context);
      case 'during':
      default:
        return cs.primary;
    }
  }

  @override
  ConsumerState<PhotoUploadSheet> createState() => _PhotoUploadSheetState();
}

class _PhotoUploadSheetState extends ConsumerState<PhotoUploadSheet> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _captionController = TextEditingController();
  final AudioRecorder _audioRecorder = AudioRecorder();

  final List<File> _selectedFiles = [];
  final Set<int> _markedIndices = {};
  String _selectedStage = 'during';
  bool _isRecording = false;
  int _secondsLeft = 10;
  Timer? _countdownTimer;
  String? _voiceNotePath;
  bool _isUploading = false;
  String? _errorText;

  bool get _supportsCamera =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _audioRecorder.dispose();
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pickFromCamera() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _errorText = null;
        if (!widget.allowMultiple) {
          _selectedFiles.clear();
          _markedIndices.clear();
        }
        _selectedFiles.add(File(picked.path));
      });
    } catch (_) {
      if (mounted) {
        setState(() => _errorText = AppLocalizations.of(context)!.couldNotOpenFile);
      }
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      if (widget.allowMultiple) {
        final picked = await _picker.pickMultiImage(imageQuality: 80);
        if (picked.isEmpty || !mounted) return;
        setState(() {
          _errorText = null;
          _selectedFiles.addAll(picked.map((x) => File(x.path)));
        });
      } else {
        final picked = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
        );
        if (picked == null || !mounted) return;
        setState(() {
          _errorText = null;
          _selectedFiles.clear();
          _markedIndices.clear();
          _selectedFiles.add(File(picked.path));
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorText = AppLocalizations.of(context)!.couldNotOpenFile);
      }
    }
  }

  Future<void> _markDefect(int index) async {
    final marked = await DefectMarkupDialog.show(
      context,
      imageFile: _selectedFiles[index],
    );
    if (marked == null || !mounted) return;
    setState(() {
      if (marked.path != _selectedFiles[index].path) {
        _selectedFiles[index] = marked;
        _markedIndices.add(index);
      }
    });
  }

  Future<void> _startVoiceRecording() async {
    final l = AppLocalizations.of(context)!;
    final hasPermission = await _audioRecorder.hasPermission();
    if (!hasPermission) {
      if (mounted) {
        setState(() => _errorText = l.micPermissionDenied);
      }
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final path =
        '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _audioRecorder.start(const RecordConfig(), path: path);

    if (!mounted) return;
    setState(() {
      _errorText = null;
      _isRecording = true;
      _secondsLeft = 10;
    });

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        await _stopVoiceRecording();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _stopVoiceRecording() async {
    _countdownTimer?.cancel();
    final path = await _audioRecorder.stop();
    if (mounted) {
      setState(() {
        _isRecording = false;
        if (path != null && path.isNotEmpty) {
          _voiceNotePath = path;
        }
      });
    }
  }

  Future<void> _submit() async {
    if (_selectedFiles.isEmpty || _isUploading) return;
    final l = AppLocalizations.of(context)!;

    if (_isRecording) {
      await _stopVoiceRecording();
    }

    setState(() {
      _isUploading = true;
      _errorText = null;
    });

    final position = ref.read(userLocationProvider).asData?.value;
    final isOffSite =
        ref.read(activeGeofenceMismatchProvider(widget.projectId)) != null;
    final userId = ref.read(authProvider).currentUser?.id;
    final caption = _captionController.text.trim();
    final endpoint = widget.taskId != null
        ? '/tasks/${widget.taskId}/attachments'
        : '/projects/${widget.projectId}/images';
    final folder = widget.taskId != null
        ? 'sitesync/${widget.projectId}'
        : widget.projectName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');

    final cloudinary = CloudinaryPublic(
      cloudinaryCloudName,
      cloudinaryUploadPreset,
      cache: false,
    );

    String? uploadedVoiceUrl;
    bool anyQueuedOffline = false;
    final List<Map<String, dynamic>> payloads = [];

    for (final rawFile in _selectedFiles) {
      final watermarked = await WatermarkService.watermarkImage(
        imageFile: rawFile,
        projectName: widget.projectName,
        taskOrAreaTitle: widget.taskOrAreaTitle ?? widget.projectName,
        stage: _selectedStage,
        latitude: position?.latitude,
        longitude: position?.longitude,
        isOffSite: isOffSite,
      );

      final syncId = generateClientSyncId();
      final payload = <String, dynamic>{
        'stage': _selectedStage,
        'project_id': widget.projectId,
        'uploaded_by': userId,
        'gps_lat': position?.latitude,
        'gps_lng': position?.longitude,
        'off_site_logged': isOffSite,
        'client_sync_id': syncId,
        'date': DateTime.now().toIso8601String(),
      };

      if (caption.isNotEmpty) {
        payload['caption'] = caption;
      }

      if (widget.taskId != null) {
        payload['task_id'] = widget.taskId;
        payload['display_name'] = 'Photo_${_selectedStage.toUpperCase()}';
        payload['file_type'] = 'image';
      }

      try {
        final photoRes = await cloudinary.uploadFile(
          CloudinaryFile.fromFile(
            watermarked.path,
            resourceType: CloudinaryResourceType.Image,
            folder: folder,
          ),
        );
        payload['url'] = photoRes.secureUrl;

        if (uploadedVoiceUrl == null &&
            _voiceNotePath != null &&
            File(_voiceNotePath!).existsSync()) {
          final audioRes = await cloudinary.uploadFile(
            CloudinaryFile.fromFile(
              _voiceNotePath!,
              resourceType: CloudinaryResourceType.Auto,
              folder: 'sitesync/${widget.projectId}/audio',
            ),
          );
          uploadedVoiceUrl = audioRes.secureUrl;
        }
        if (uploadedVoiceUrl != null) {
          payload['voice_note_url'] = uploadedVoiceUrl;
        }

        await apiClient.post(endpoint, data: payload);
      } catch (e) {
        debugPrint('[PhotoUploadSheet] Online upload failed, queueing offline: $e');
        anyQueuedOffline = true;
        await ref.read(syncQueueServiceProvider).enqueue(
          clientSyncId: syncId,
          endpoint: endpoint,
          method: 'POST',
          payload: payload,
          localFilePath: watermarked.path,
        );
      }

      payloads.add(payload);
    }

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(
      context,
      PhotoUploadResult(payloads: payloads, queuedOffline: anyQueuedOffline),
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          anyQueuedOffline ? l.photoQueuedOffline : l.photoUploadedSuccess,
        ),
        backgroundColor: anyQueuedOffline
            ? AppTheme.warning
            : AppTheme.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.allowMultiple ? l.addPhotosBtn : l.addPhotoBtn,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.close_rounded),
                tooltip: l.closeBtn,
                onPressed: _isUploading ? null : () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_errorText != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.errorContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.error.withValues(alpha: 0.4)),
              ),
              child: Text(
                _errorText!,
                style: TextStyle(color: cs.error, fontSize: 13),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Source buttons
          if (_selectedFiles.isEmpty) ...[
            Text(
              l.photoSourceLabel,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              if (_supportsCamera) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: _isUploading ? null : _pickFromCamera,
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(l.takePhotoCamera),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: _isUploading ? null : _pickFromGallery,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(l.chooseFromGallery),
                ),
              ),
            ],
          ),

          if (_selectedFiles.isNotEmpty) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 136,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _selectedFiles.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (ctx, index) {
                  final isMarked = _markedIndices.contains(index);
                  return SizedBox(
                    width: 128,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  _selectedFiles[index],
                                  fit: BoxFit.cover,
                                ),
                              ),
                              if (isMarked)
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cs.error,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      l.defectMarkedBadge,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              if (_selectedFiles.length > 1)
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: IconButton(
                                    style: IconButton.styleFrom(
                                      backgroundColor: Colors.black54,
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(36, 36),
                                      padding: EdgeInsets.zero,
                                    ),
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                    onPressed: _isUploading
                                        ? null
                                        : () {
                                            setState(() {
                                              _selectedFiles.removeAt(index);
                                              _markedIndices.clear();
                                            });
                                          },
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed:
                              _isUploading ? null : () => _markDefect(index),
                          icon: const Icon(Icons.gesture_rounded, size: 16),
                          label: Text(
                            l.markDefectBtn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 16),
            Text(
              l.workStageLabel,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ['before', 'during', 'after', 'blocker'].map((stage) {
                return ChoiceChip(
                  label: Text(PhotoUploadSheet.stageLabel(context, stage)),
                  selected: _selectedStage == stage,
                  onSelected: _isUploading
                      ? null
                      : (selected) {
                          if (selected) setState(() => _selectedStage = stage);
                        },
                );
              }).toList(),
            ),

            if (widget.allowVoiceNote) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: AppTheme.cardDecoration(context),
                child: _isRecording
                    ? Row(
                        children: [
                          Icon(Icons.graphic_eq_rounded, color: cs.error),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              l.recordingSecondsLeft(_secondsLeft),
                              style: AppTheme.tabular(
                                TextStyle(
                                  color: cs.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: cs.error,
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: _stopVoiceRecording,
                            child: Text(l.stopRecordingBtn),
                          ),
                        ],
                      )
                    : _voiceNotePath != null
                        ? Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                color: AppTheme.statusSuccess(context),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  l.voiceNoteAttached,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _isUploading
                                    ? null
                                    : () => setState(() => _voiceNotePath = null),
                                child: Text(l.rerecordBtn),
                              ),
                            ],
                          )
                        : InkWell(
                            onTap: _isUploading ? null : _startVoiceRecording,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Icon(Icons.mic_none_rounded, color: cs.primary),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      l.recordVoiceNoteBtn,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
              ),
            ],

            if (widget.showCaption) ...[
              const SizedBox(height: 14),
              AppTextField(
                label: l.captionLabel,
                hint: l.captionHint,
                controller: _captionController,
                maxLines: 2,
              ),
            ],

            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _isUploading ? null : _submit,
              icon: _isUploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: Text(
                _isUploading
                    ? l.uploadingLabel
                    : (_selectedFiles.length > 1
                          ? l.uploadPhotosCountBtn(_selectedFiles.length)
                          : l.uploadPhotoBtn),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shared swipeable, zoomable fullscreen viewer for project and task photos.
class PhotoViewerScreen extends StatefulWidget {
  final List<dynamic> images;
  final int initialIndex;
  final String projectName;

  const PhotoViewerScreen({
    super.key,
    required this.images,
    required this.initialIndex,
    required this.projectName,
  });

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final PageController _pageController;
  late int _currentIndex;
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.images.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _shareCurrentImage(
    String url,
    String dateString,
    String caption,
  ) async {
    if (url.isEmpty || _isSharing) return;
    final l = AppLocalizations.of(context)!;
    setState(() => _isSharing = true);
    try {
      final tempDir = await getTemporaryDirectory();
      final safeTag = DateTime.now().millisecondsSinceEpoch;
      final savePath = '${tempDir.path}/progress_$safeTag.jpg';
      await Dio().download(url, savePath);
      final shareText = caption.isNotEmpty ? caption : widget.projectName;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(savePath)],
          text: shareText,
          subject: shareText,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.shareFailed(e.toString()))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _openVoiceNote(String voiceUrl) async {
    final uri = Uri.tryParse(voiceUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final img = widget.images[_currentIndex] as Map? ?? const {};
    final dateString = (img['date'] ?? img['created_at'] ?? '').toString();
    final parsedDate = DateTime.tryParse(dateString);
    final dateFormatted = parsedDate != null
        ? DateFormat('dd MMM yyyy, h:mm a').format(parsedDate.toLocal())
        : '';
    final caption = img['caption']?.toString().trim() ?? '';
    final uploader =
        img['uploadedBy']?['name']?.toString().trim() ?? l.unknownUser;
    final stage = (img['stage'] ?? '').toString();
    final voiceUrl = (img['voice_note_url'] ?? '').toString().trim();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${_currentIndex + 1} / ${widget.images.length}',
          style: AppTheme.tabular(
            const TextStyle(color: Colors.white, fontSize: 15),
          ),
        ),
        actions: [
          if (voiceUrl.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.play_circle_outline_rounded),
              tooltip: l.playVoiceNote,
              onPressed: () => _openVoiceNote(voiceUrl),
            ),
          IconButton(
            icon: _isSharing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.share_rounded),
            tooltip: l.shareBtn,
            onPressed: _isSharing
                ? null
                : () => _shareCurrentImage(
                      (img['url'] ?? '').toString(),
                      dateString,
                      caption,
                    ),
          ),
        ],
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _currentIndex = i),
            itemBuilder: (context, index) {
              final url = (widget.images[index]['url'] ?? '').toString();
              return InteractiveViewer(
                minScale: 0.8,
                maxScale: 5.0,
                child: Center(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 56,
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              color: Colors.black.withValues(alpha: 0.72),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (stage.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          PhotoUploadSheet.stageLabel(context, stage),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (caption.isNotEmpty) ...[
                      Text(
                        caption,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      dateFormatted.isNotEmpty
                          ? '$uploader · $dateFormatted'
                          : uploader,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
