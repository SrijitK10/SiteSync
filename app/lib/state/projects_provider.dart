import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_client.dart';
import 'auth_provider.dart';

const _kLegacyCachedProjectsKey = 'cached_projects';
const _kCachedProjectsPrefix = 'cached_projects_v2_';

bool isProjectArchived(Map<String, dynamic> project) {
  return (project['status'] ?? 'active').toString() == 'archived';
}

String _projectIdOf(Map<String, dynamic> project) {
  return (project['id'] ?? project['_id'] ?? '').toString();
}

class ProjectsNotifier extends AsyncNotifier<List<Map<String, dynamic>>> {
  int _mutationVersion = 0;

  @override
  Future<List<Map<String, dynamic>>> build() async {
    final userId = ref.watch(authProvider.select((s) => s.currentUser?.id));
    if (userId == null || userId.isEmpty) {
      return const [];
    }

    final versionAtStart = ++_mutationVersion;

    // STEP 1: Try cache first — return instantly so the UI can render.
    final cached = await _loadCache(userId);
    if (cached != null) {
      // STEP 2: Refresh in background without blocking the current response.
      Future.microtask(() => _refreshInBackground(userId, versionAtStart));
      return cached;
    }

    // No cache — fetch fresh. The server may be cold (slow first hit).
    return await _fetchAndCache(userId, expectedVersion: versionAtStart);
  }

  String _cacheKeyFor(String userId) => '$_kCachedProjectsPrefix$userId';

  Future<List<Map<String, dynamic>>?> _loadCache(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKeyFor(userId));
      if (raw == null) return null;
      final List<dynamic> decoded = jsonDecode(raw);
      return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCache(
    String userId,
    List<Map<String, dynamic>> data,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKeyFor(userId), jsonEncode(data));
    } catch (_) {}
  }

  List<Map<String, dynamic>> _parseProjectList(dynamic raw) {
    List<dynamic> data;
    if (raw is List) {
      data = raw;
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        data = decoded is List ? decoded : [];
      } catch (_) {
        data = [];
      }
    } else {
      data = [];
    }
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<Map<String, dynamic>>> _fetchAndCache(
    String userId, {
    int? expectedVersion,
  }) async {
    try {
      final response = await apiClient.get(
        '/projects',
        queryParameters: {'status': 'all'},
      );
      final list = _parseProjectList(response.data);
      if (expectedVersion == null || expectedVersion == _mutationVersion) {
        await _saveCache(userId, list);
      }
      return list;
    } catch (e, st) {
      // ignore: avoid_print
      print('Failed to load projects: $e\n$st');
      throw Exception(
        'Failed to load projects. Are you connected to the Backend? ($e)',
      );
    }
  }

  Future<void> _refreshInBackground(String userId, int versionAtStart) async {
    try {
      final fresh = await _fetchAndCache(
        userId,
        expectedVersion: versionAtStart,
      );
      if (versionAtStart != _mutationVersion) return;
      state = AsyncValue.data(fresh);
    } catch (_) {
      // Keep cached data on background refresh failure.
    }
  }

  /// Manual refresh (e.g., pull-to-refresh or refresh button).
  Future<void> refresh() async {
    final userId = ref.read(authProvider).currentUser?.id;
    if (userId == null || userId.isEmpty) {
      state = const AsyncValue.data([]);
      return;
    }

    final versionAtStart = ++_mutationVersion;
    if (state.asData == null) {
      state = const AsyncValue.loading();
    }
    try {
      final fresh = await _fetchAndCache(
        userId,
        expectedVersion: versionAtStart,
      );
      if (versionAtStart != _mutationVersion) return;
      state = AsyncValue.data(fresh);
    } catch (e, st) {
      if (state.asData == null) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  /// Optimistically archives or restores [projectId] so UI & cache update instantly,
  /// then persists via the backend and rolls back only if the request fails.
  Future<void> toggleArchive(String projectId, bool archive) async {
    final userId = ref.read(authProvider).currentUser?.id;
    final current = List<Map<String, dynamic>>.from(
      state.asData?.value ?? const [],
    );

    String? previousStatus;
    bool found = false;
    final optimistic = current.map((p) {
      if (_projectIdOf(p) == projectId) {
        found = true;
        previousStatus = (p['status'] ?? 'active').toString();
        return {
          ...p,
          'status': archive ? 'archived' : 'active',
        };
      }
      return p;
    }).toList();

    _mutationVersion++;
    if (found) {
      state = AsyncValue.data(optimistic);
      if (userId != null && userId.isNotEmpty) {
        unawaited(_saveCache(userId, optimistic));
      }
    }

    try {
      final response = await apiClient.patch(
        '/projects/$projectId/archive',
        data: {'archive': archive},
      );

      final updatedProject = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{
              'id': projectId,
              'status': archive ? 'archived' : 'active',
            };
      await upsertProject(updatedProject);
    } catch (_) {
      if (found && previousStatus != null) {
        final latest = List<Map<String, dynamic>>.from(
          state.asData?.value ?? current,
        );
        final rolledBack = latest.map((p) {
          if (_projectIdOf(p) == projectId) {
            return {...p, 'status': previousStatus};
          }
          return p;
        }).toList();
        _mutationVersion++;
        state = AsyncValue.data(rolledBack);
        if (userId != null && userId.isNotEmpty) {
          await _saveCache(userId, rolledBack);
        }
      }
      rethrow;
    }
  }

  /// Immediately inserts or updates [project] in memory and local cache.
  Future<void> upsertProject(Map<String, dynamic> project) async {
    final userId = ref.read(authProvider).currentUser?.id;
    final targetId = _projectIdOf(project);
    if (targetId.isEmpty) return;

    final current = List<Map<String, dynamic>>.from(
      state.asData?.value ?? const [],
    );
    final idx = current.indexWhere((p) => _projectIdOf(p) == targetId);
    if (idx >= 0) {
      current[idx] = {...current[idx], ...project};
    } else {
      current.insert(0, project);
    }

    _mutationVersion++;
    state = AsyncValue.data(current);
    if (userId != null && userId.isNotEmpty) {
      await _saveCache(userId, current);
    }
  }

  /// Immediately removes [projectId] from memory and local cache.
  Future<void> removeProject(String projectId) async {
    final userId = ref.read(authProvider).currentUser?.id;
    final current = List<Map<String, dynamic>>.from(
      state.asData?.value ?? const [],
    );
    final updated =
        current.where((p) => _projectIdOf(p) != projectId).toList();

    _mutationVersion++;
    state = AsyncValue.data(updated);
    if (userId != null && userId.isNotEmpty) {
      await _saveCache(userId, updated);
    }
  }

  static Future<void> clearCacheForUser(
    SharedPreferences prefs,
    String? userId,
  ) async {
    await prefs.remove(_kLegacyCachedProjectsKey);
    if (userId != null && userId.isNotEmpty) {
      await prefs.remove('$_kCachedProjectsPrefix$userId');
    }
  }
}

final projectsProvider =
    AsyncNotifierProvider<ProjectsNotifier, List<Map<String, dynamic>>>(
  ProjectsNotifier.new,
);

/// Non-archived projects derived synchronously from [projectsProvider].
final activeProjectsProvider =
    Provider<AsyncValue<List<Map<String, dynamic>>>>((ref) {
  return ref.watch(projectsProvider).whenData(
        (projects) => projects.where((p) => !isProjectArchived(p)).toList(),
      );
});
