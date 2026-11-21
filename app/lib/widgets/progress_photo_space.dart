import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import '../services/api_client.dart';
import '../services/watermark_service.dart';
import '../state/auth_provider.dart';
import '../state/location_provider.dart';
import '../state/sync_queue_provider.dart';
import '../theme/app_theme.dart';
import 'defect_markup_dialog.dart';

const String _kCloudName = 'decj8mbhf';
const String _kUploadPreset = 'rupayan';

class ProgressPhotoSpace extends ConsumerStatefulWidget {
  final String projectId;
  final String projectName;
  final String? flatOrTaskTitle;
  final String? flatNumber;
  final String? taskTitle;
  final String? taskId; // If linked to a specific task
  final List<dynamic> images;
  final List<dynamic>? initialAttachments;
  final int dailyMediaLimit; // default 5; 0 = unlimited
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
  ConsumerState<ProgressPhotoSpace> createState() => _ProgressPhotoSpaceState();
}

class _ProgressPhotoSpaceState extends ConsumerState<ProgressPhotoSpace> {
  String _selectedStage = 'all'; // 'all', 'before', 'during', 'after', 'blocker'
  bool _isUploading = false;
  final ImagePicker _picker = ImagePicker();

  List<dynamic> get _allImages => widget.initialAttachments ?? widget.images;
  String get _displayTitle => widget.flatOrTaskTitle ?? widget.taskTitle ?? widget.flatNumber ?? 'Site Progress';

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

  Future<void> _captureAndUploadPhoto() async {
    if (_isDailyLimitReached) {
      _showLimitReachedDialog();
      return;
    }

    // Step 1: Prompt for Stage
    final chosenStage = await _promptStageSelection();
    if (chosenStage == null) return;

    // Step 2: Pick or take photo
    final source = await _promptSourceSelection();
    if (source == null) return;

    final picked = await _picker.pickImage(source: source, imageQuality: 85);
    if (picked == null) return;

    var imageFile = File(picked.path);

    // Step 3: Defect Markup Canvas (Optional)
    if (mounted) {
      final markedUp = await DefectMarkupDialog.show(context, imageFile: imageFile);
      if (markedUp != null) {
        imageFile = markedUp;
      }
    }

    // Step 4: Acquire GPS and Watermark
    final position = ref.read(userLocationProvider).asData?.value;
    final isOffSite = ref.read(activeGeofenceMismatchProvider(widget.projectId)) != null;

    final watermarkedFile = await WatermarkService.watermarkImage(
      imageFile: imageFile,
      projectName: widget.projectName,
      taskOrAreaTitle: _displayTitle,
      stage: chosenStage,
      latitude: position?.latitude,
      longitude: position?.longitude,
      isOffSite: isOffSite,
    );

    // Step 5: Optional 10-second voice note
    String? voiceNotePath;
    if (mounted) {
      voiceNotePath = await _showVoiceNoteRecorderSheet();
    }

    // Step 6: Upload or Queue Offline
    await _commitPhoto(
      watermarkedFile: watermarkedFile,
      stage: chosenStage,
      voiceNotePath: voiceNotePath,
      latitude: position?.latitude,
      longitude: position?.longitude,
      isOffSite: isOffSite,
    );
  }

  Future<void> _commitPhoto({
    required File watermarkedFile,
    required String stage,
    String? voiceNotePath,
    double? latitude,
    double? longitude,
    required bool isOffSite,
  }) async {
    setState(() => _isUploading = true);

    final syncId = generateClientSyncId();
    final userId = ref.read(authProvider).currentUser?.id;

    final endpoint = widget.taskId != null
        ? '/tasks/${widget.taskId}/attachments'
        : '/projects/${widget.projectId}/images';

    final payload = <String, dynamic>{
      'stage': stage,
      'project_id': widget.projectId,
      'uploaded_by': userId,
      'gps_lat': latitude,
      'gps_lng': longitude,
      'off_site_logged': isOffSite,
      'client_sync_id': syncId,
      'date': DateTime.now().toIso8601String(),
    };

    if (widget.taskId != null) {
      payload['task_id'] = widget.taskId;
      payload['display_name'] = 'Photo_${stage.toUpperCase()}';
      payload['file_type'] = 'image';
    }

    try {
      // Attempt online Cloudinary upload first
      final cloudinary = CloudinaryPublic(_kCloudName, _kUploadPreset, cache: false);
      final photoRes = await cloudinary.uploadFile(
        CloudinaryFile.fromFile(
          watermarkedFile.path,
          resourceType: CloudinaryResourceType.Image,
          folder: 'sitesync/${widget.projectId}',
        ),
      );
      payload['url'] = photoRes.secureUrl;

      if (voiceNotePath != null && File(voiceNotePath).existsSync()) {
        final audioRes = await cloudinary.uploadFile(
          CloudinaryFile.fromFile(
            voiceNotePath,
            resourceType: CloudinaryResourceType.Auto,
            folder: 'sitesync/${widget.projectId}/audio',
          ),
        );
        payload['voice_note_url'] = audioRes.secureUrl;
      }

      await apiClient.post(endpoint, data: payload);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Progress photo uploaded successfully!'), backgroundColor: AppTheme.success),
        );
      }
    } catch (e) {
      debugPrint('[ProgressPhotoSpace] Online upload failed, queueing offline: $e');
      // Enqueue into Drift SQLite local queue
      await ref.read(syncQueueServiceProvider).enqueue(
        clientSyncId: syncId,
        endpoint: endpoint,
        method: 'POST',
        payload: payload,
        localFilePath: watermarkedFile.path,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Offline: Progress photo saved locally. Will sync when connected.'),
            backgroundColor: Colors.amber,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
      widget.onPhotoAdded?.call();
      if (widget.onAttachmentAdded != null) {
        try {
          widget.onAttachmentAdded(payload);
        } catch (_) {
          widget.onAttachmentAdded();
        }
      }
    }
  }

  Future<String?> _promptStageSelection() {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Select Construction Stage', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            _stageSelectionTile(ctx, 'before', 'Before', 'Pre-work condition / bare layout', Icons.history),
            _stageSelectionTile(ctx, 'during', 'During', 'Active ongoing work / raw civil stage', Icons.construction),
            _stageSelectionTile(ctx, 'after', 'After', 'Finished execution / quality verified', Icons.task_alt),
            _stageSelectionTile(ctx, 'blocker', 'Blocker', 'Work hindered by defect, leakage, or materials', Icons.report_problem),
          ],
        ),
      ),
    );
  }

  Widget _stageSelectionTile(BuildContext ctx, String val, String title, String subtitle, IconData icon) {
    return ListTile(
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
        child: Icon(icon, color: AppTheme.primary, size: 18),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
      onTap: () => Navigator.pop(ctx, val),
    );
  }

  Future<ImageSource?> _promptSourceSelection() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('Open Camera'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  void _showLimitReachedDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 24),
            SizedBox(width: 8),
            Text('Daily Media Cap Reached', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: Text(
          'This site has reached its daily quota of ${widget.dailyMediaLimit} photos for today. Contact your administrator to increase the daily limit or upload more tomorrow.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Understood')),
        ],
      ),
    );
  }

  Future<String?> _showVoiceNoteRecorderSheet() async {
    final audioRecorder = AudioRecorder();
    bool isRecording = false;
    int secondsLeft = 10;
    Timer? countdownTimer;
    String? recordedAudioPath;

    return showModalBottomSheet<String>(
      context: context,
      isDismissible: false,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Optional Voice Caption (10s max)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text('Add a quick vernacular note describing the observation or defect.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 20),
                if (isRecording) ...[
                  Text(
                    '00:0$secondsLeft',
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.red),
                  ),
                  const SizedBox(height: 8),
                  const Text('Recording... Speak clearly near phone', style: TextStyle(fontSize: 12)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                    onPressed: () async {
                      countdownTimer?.cancel();
                      final path = await audioRecorder.stop();
                      setSheetState(() {
                        isRecording = false;
                        recordedAudioPath = path;
                      });
                    },
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop Recording'),
                  ),
                ] else if (recordedAudioPath != null) ...[
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle, color: AppTheme.success),
                      SizedBox(width: 8),
                      Text('Voice caption attached!', style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      TextButton(
                        onPressed: () => setSheetState(() => recordedAudioPath = null),
                        child: const Text('Re-record'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, recordedAudioPath),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ] else ...[
                  IconButton.filled(
                    iconSize: 36,
                    padding: const EdgeInsets.all(16),
                    icon: const Icon(Icons.mic, color: Colors.white),
                    style: IconButton.styleFrom(backgroundColor: AppTheme.primary),
                    onPressed: () async {
                      if (await audioRecorder.hasPermission()) {
                        final tempDir = await getTemporaryDirectory();
                        final path = '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
                        await audioRecorder.start(const RecordConfig(), path: path);
                        setSheetState(() {
                          isRecording = true;
                          secondsLeft = 10;
                        });

                        countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
                          if (secondsLeft <= 1) {
                            timer.cancel();
                            final p = await audioRecorder.stop();
                            setSheetState(() {
                              isRecording = false;
                              recordedAudioPath = p;
                            });
                          } else {
                            setSheetState(() => secondsLeft--);
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, null),
                    child: const Text('Skip Voice Note'),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _allImages.where((img) {
      if (_selectedStage == 'all') return true;
      return (img['stage'] ?? 'general') == _selectedStage;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Daily Limit & Add Bar
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Daily Limit Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: _isDailyLimitReached
                    ? Colors.red.withValues(alpha: 0.15)
                    : AppTheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _isDailyLimitReached ? Colors.red : AppTheme.primary.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.camera_alt_outlined,
                    size: 13,
                    color: _isDailyLimitReached ? Colors.red : AppTheme.primary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    widget.dailyMediaLimit > 0
                        ? '$_todayUploadCount/${widget.dailyMediaLimit} uploaded today'
                        : '$_todayUploadCount uploaded today',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _isDailyLimitReached ? Colors.red : AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),

            // Snap Button
            if (widget.canUpload)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _isUploading ? null : _captureAndUploadPhoto,
                icon: _isUploading
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.add_a_photo_rounded, size: 16),
                label: const Text('Snap Photo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              ),
          ],
        ),

        const SizedBox(height: 8),

        // Stage Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _stageFilterChip('all', 'All (${_allImages.length})'),
              const SizedBox(width: 6),
              _stageFilterChip('before', 'Before'),
              const SizedBox(width: 6),
              _stageFilterChip('during', 'During'),
              const SizedBox(width: 6),
              _stageFilterChip('after', 'After'),
              const SizedBox(width: 6),
              _stageFilterChip('blocker', 'Blocker 🚨'),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // Photo Grid Strip
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 20),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.02),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _selectedStage == 'all'
                  ? 'No progress photos captured yet. Tap "Snap Photo" above.'
                  : 'No $_selectedStage photos logged yet.',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          )
        else
          SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: filtered.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (ctx, idx) {
                final img = filtered[idx];
                final url = img['url'] ?? '';
                final stage = (img['stage'] ?? 'general').toString().toUpperCase();
                final hasVoice = (img['voice_note_url'] ?? '').toString().isNotEmpty;

                return ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    children: [
                      Container(
                        width: 110,
                        height: 110,
                        color: Colors.grey.shade800,
                        child: Image.network(
                          url,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => const Icon(Icons.broken_image, color: Colors.white54),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        left: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            stage,
                            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      if (hasVoice)
                        Positioned(
                          bottom: 4,
                          right: 4,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: AppTheme.accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.mic, size: 10, color: Colors.white),
                          ),
                        ),
                    ],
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
      label: Text(label, style: TextStyle(fontSize: 11, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
      selected: isSelected,
      onSelected: (val) {
        if (val) setState(() => _selectedStage = stageKey);
      },
    );
  }
}
