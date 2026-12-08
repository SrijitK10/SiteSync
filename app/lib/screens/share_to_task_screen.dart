import 'dart:io';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/projects_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/photo_upload_sheet.dart'
    show cloudinaryCloudName, cloudinaryUploadPreset;

/// Share-extension destination screen for attaching files shared from outside apps
/// directly onto a site task.
class ShareToTaskScreen extends ConsumerStatefulWidget {
  final List<File> sharedFiles;

  const ShareToTaskScreen({super.key, required this.sharedFiles});

  @override
  ConsumerState<ShareToTaskScreen> createState() => _ShareToTaskScreenState();
}

class _ShareToTaskScreenState extends ConsumerState<ShareToTaskScreen> {
  List<dynamic> _projects = [];
  List<dynamic> _flats = [];
  List<dynamic> _tasks = [];

  String? _selectedProjectId;
  String? _selectedFlatId;
  String? _selectedTaskId;

  bool _isLoadingProjects = true;
  bool _isLoadingFlats = false;
  bool _isLoadingTasks = false;
  bool _isUploading = false;
  double _uploadProgress = 0;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _loadProjects();
  }

  Future<void> _loadProjects() async {
    final cachedActive = ref.read(activeProjectsProvider).asData?.value;
    if (cachedActive != null && cachedActive.isNotEmpty) {
      setState(() {
        _projects = List<dynamic>.from(cachedActive);
        _isLoadingProjects = false;
        _selectedProjectId = _projects[0]['id']?.toString();
      });
      if (_selectedProjectId != null) {
        _loadFlats(_selectedProjectId!);
      }
      return;
    }

    try {
      final res = await apiClient.get('/projects');
      if (mounted) {
        final list = res.data is List ? res.data as List : [];
        setState(() {
          _projects = list;
          _isLoadingProjects = false;
          if (_projects.isNotEmpty) {
            _selectedProjectId = _projects[0]['id']?.toString();
            if (_selectedProjectId != null) {
              _loadFlats(_selectedProjectId!);
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingProjects = false;
          _errorText = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _loadFlats(String projectId) async {
    setState(() {
      _isLoadingFlats = true;
      _flats = [];
      _tasks = [];
      _selectedFlatId = null;
      _selectedTaskId = null;
    });
    try {
      final res = await apiClient.get('/flats?projectId=$projectId');
      if (mounted) {
        final list = res.data is List ? res.data as List : [];
        setState(() {
          _flats = list;
          _isLoadingFlats = false;
          if (_flats.isNotEmpty) {
            _selectedFlatId = _flats[0]['id']?.toString();
            if (_selectedFlatId != null) {
              _loadTasks(projectId, _selectedFlatId!);
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingFlats = false;
          _errorText = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _loadTasks(String projectId, String flatId) async {
    setState(() {
      _isLoadingTasks = true;
      _tasks = [];
      _selectedTaskId = null;
    });
    try {
      final res = await apiClient.get(
        '/tasks?projectId=$projectId&flatId=$flatId',
      );
      if (mounted) {
        final list = res.data is List ? res.data as List : [];
        setState(() {
          _tasks = list;
          _isLoadingTasks = false;
          if (_tasks.isNotEmpty) {
            _selectedTaskId = _tasks[0]['id']?.toString();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingTasks = false;
          _errorText = extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _uploadAll() async {
    final l = AppLocalizations.of(context)!;
    if (_selectedTaskId == null) return;
    setState(() {
      _isUploading = true;
      _uploadProgress = 0;
      _errorText = null;
    });

    final cloudinary = CloudinaryPublic(
      cloudinaryCloudName,
      cloudinaryUploadPreset,
      cache: false,
    );
    final taskId = _selectedTaskId!;
    int success = 0;

    for (int i = 0; i < widget.sharedFiles.length; i++) {
      try {
        final file = widget.sharedFiles[i];
        final name = file.path.split(Platform.pathSeparator).last;
        final isImage = _isImageFile(name);

        final response = await cloudinary.uploadFile(
          CloudinaryFile.fromFile(
            file.path,
            resourceType: isImage
                ? CloudinaryResourceType.Image
                : CloudinaryResourceType.Auto,
            folder: 'sitesync/tasks/$taskId',
          ),
        );

        await apiClient.post(
          '/tasks/$taskId/attachments',
          data: {
            'url': response.secureUrl,
            'displayName': name,
            'originalName': name,
            'fileType': isImage ? 'image' : _classifyFile(name),
            'fileSize': file.lengthSync(),
          },
        );

        success++;
        if (mounted) {
          setState(
            () => _uploadProgress = (i + 1) / widget.sharedFiles.length,
          );
        }
      } catch (e) {
        debugPrint('Failed to upload shared file: $e');
      }
    }

    if (!mounted) return;
    setState(() => _isUploading = false);
    if (success > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.filesAttachedSuccess)),
      );
      Navigator.of(context).pop();
    } else {
      setState(() => _errorText = l.uploadFailedFile('files'));
    }
  }

  bool _isImageFile(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  String _classifyFile(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) return 'pdf';
    if (_isImageFile(lower)) return 'image';
    return 'document';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(l.shareToTaskTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: AppTheme.cardDecoration(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.filesReadyToAttach(widget.sharedFiles.length),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...widget.sharedFiles.map((f) {
                        final name = f.path.split(Platform.pathSeparator).last;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Icon(
                                _isImageFile(name)
                                    ? Icons.image_outlined
                                    : Icons.insert_drive_file_outlined,
                                size: 18,
                                color: cs.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l.shareToTaskSubtitle,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 16),

                if (_errorText != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.errorContainer.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _errorText!,
                      style: TextStyle(color: cs.error),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_isLoadingProjects)
                  const Center(child: CircularProgressIndicator())
                else if (_projects.isEmpty)
                  Text(
                    l.noProjectsAvailable,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  )
                else ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedProjectId,
                    decoration: InputDecoration(
                      labelText: l.selectProjectLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: _projects
                        .map(
                          (p) => DropdownMenuItem<String?>(
                            value: p['id']?.toString(),
                            child: Text((p['name'] ?? '').toString()),
                          ),
                        )
                        .toList(),
                    onChanged: _isUploading
                        ? null
                        : (val) {
                            if (val != null && val != _selectedProjectId) {
                              setState(() => _selectedProjectId = val);
                              _loadFlats(val);
                            }
                          },
                  ),
                  const SizedBox(height: 14),
                  if (_isLoadingFlats)
                    const Center(child: CircularProgressIndicator())
                  else if (_flats.isEmpty)
                    Text(
                      l.noFlatsAdded,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    )
                  else
                    DropdownButtonFormField<String?>(
                      initialValue: _selectedFlatId,
                      decoration: InputDecoration(
                        labelText: l.flatOrAreaLabel,
                        border: const OutlineInputBorder(),
                      ),
                      items: _flats
                          .map(
                            (f) => DropdownMenuItem<String?>(
                              value: f['id']?.toString(),
                              child: Text(
                                f['area_type'] == 'common_area'
                                    ? (f['flat_number'] ?? l.commonAreaLabel)
                                          .toString()
                                    : '${l.flat} ${f['flat_number'] ?? ''}',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _isUploading
                          ? null
                          : (val) {
                              if (val != null && _selectedProjectId != null) {
                                setState(() => _selectedFlatId = val);
                                _loadTasks(_selectedProjectId!, val);
                              }
                            },
                    ),
                  const SizedBox(height: 14),
                  if (_isLoadingTasks)
                    const Center(child: CircularProgressIndicator())
                  else if (_tasks.isEmpty)
                    Text(
                      l.noTasksInProject,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    )
                  else
                    DropdownButtonFormField<String?>(
                      initialValue: _selectedTaskId,
                      decoration: InputDecoration(
                        labelText: l.selectTaskLabel,
                        border: const OutlineInputBorder(),
                      ),
                      items: _tasks
                          .map(
                            (t) => DropdownMenuItem<String?>(
                              value: t['id']?.toString(),
                              child: Text((t['title'] ?? '').toString()),
                            ),
                          )
                          .toList(),
                      onChanged: _isUploading
                          ? null
                          : (val) => setState(() => _selectedTaskId = val),
                    ),
                  const SizedBox(height: 22),
                  if (_isUploading) ...[
                    LinearProgressIndicator(
                      value: _uploadProgress > 0 ? _uploadProgress : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.icon(
                    style:
                        FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: (_selectedTaskId == null || _isUploading)
                        ? null
                        : _uploadAll,
                    icon: const Icon(Icons.attach_file_rounded),
                    label: Text(
                      _isUploading ? l.uploadingLabel : l.attachFilesBtn,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
