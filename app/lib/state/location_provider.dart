import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../services/location_service.dart';
import 'projects_provider.dart';

final locationServiceProvider = Provider<LocationService>((ref) {
  return LocationService();
});

/// Fetches the user's current GPS position
final userLocationProvider = FutureProvider<Position?>((ref) async {
  final service = ref.watch(locationServiceProvider);
  return await service.getCurrentLocation();
});

/// Resolves the nearest active project based on GPS coordinates
final nearestProjectProvider = Provider<Map<String, dynamic>?>((ref) {
  final posAsync = ref.watch(userLocationProvider);
  final projectsAsync = ref.watch(activeProjectsProvider);

  final position = posAsync.asData?.value;
  final projects = projectsAsync.asData?.value ?? const [];

  if (position == null || projects.isEmpty) return null;

  return ref.read(locationServiceProvider).findNearestProject(position, projects);
});

/// Checks if the user is currently inside another project's geofence (different from active project)
final activeGeofenceMismatchProvider =
    Provider.family<Map<String, dynamic>?, String>((ref, activeProjectId) {
  final posAsync = ref.watch(userLocationProvider);
  final projectsAsync = ref.watch(activeProjectsProvider);

  final position = posAsync.asData?.value;
  final projects = projectsAsync.asData?.value ?? const [];

  if (position == null || projects.isEmpty) return null;

  final locationService = ref.read(locationServiceProvider);

  for (final project in projects) {
    final pId = project['id']?.toString();
    if (pId == activeProjectId) continue;

    final lat = project['geofence_lat'];
    final lng = project['geofence_lng'];
    final radius = project['geofence_radius_m'] ?? 200;

    if (lat == null || lng == null) continue;
    final pLat = lat is num ? lat.toDouble() : double.tryParse(lat.toString());
    final pLng = lng is num ? lng.toDouble() : double.tryParse(lng.toString());
    final pRadius = radius is num ? radius.toDouble() : double.tryParse(radius.toString()) ?? 200;

    if (pLat == null || pLng == null) continue;

    final isInside = locationService.isWithinGeofence(
      currentLat: position.latitude,
      currentLng: position.longitude,
      projectLat: pLat,
      projectLng: pLng,
      radiusMeters: pRadius,
    );

    if (isInside) {
      return project;
    }
  }

  return null;
});
