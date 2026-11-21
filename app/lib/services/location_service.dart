import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'platform_utils.dart';

class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  /// Check if location services and permissions are granted
  Future<bool> hasPermission() async {
    if (isWindowsDesktop || kIsWeb) return false;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return false;

      var permission = await Geolocator.checkPermission();
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (e) {
      debugPrint('LocationService.hasPermission error: $e');
      return false;
    }
  }

  /// Request location permission from the operating system
  Future<bool> requestPermission() async {
    if (isWindowsDesktop || kIsWeb) return false;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return false;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return false;
      }

      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (e) {
      debugPrint('LocationService.requestPermission error: $e');
      return false;
    }
  }

  /// Retrieve current device GPS coordinates safely
  Future<Position?> getCurrentLocation() async {
    if (isWindowsDesktop || kIsWeb) return null;
    try {
      final granted = await hasPermission();
      if (!granted) {
        final requested = await requestPermission();
        if (!requested) return null;
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (e) {
      debugPrint('LocationService.getCurrentLocation error: $e');
      return null;
    }
  }

  /// Distance in meters between two lat/lng pairs
  double distanceBetween({
    required double startLatitude,
    required double startLongitude,
    required double endLatitude,
    required double endLongitude,
  }) {
    return Geolocator.distanceBetween(
      startLatitude,
      startLongitude,
      endLatitude,
      endLongitude,
    );
  }

  /// Checks if coordinates fall inside project radius
  bool isWithinGeofence({
    required double currentLat,
    required double currentLng,
    required double projectLat,
    required double projectLng,
    double radiusMeters = 200,
  }) {
    final distance = distanceBetween(
      startLatitude: currentLat,
      startLongitude: currentLng,
      endLatitude: projectLat,
      endLongitude: projectLng,
    );
    return distance <= radiusMeters;
  }

  /// Identifies the project geographically closest to the user
  Map<String, dynamic>? findNearestProject(
    Position position,
    List<Map<String, dynamic>> projects,
  ) {
    if (projects.isEmpty) return null;

    Map<String, dynamic>? closest;
    double minDistance = double.infinity;

    for (final p in projects) {
      final lat = p['geofence_lat'];
      final lng = p['geofence_lng'];
      if (lat == null || lng == null) continue;

      final pLat = lat is num ? lat.toDouble() : double.tryParse(lat.toString());
      final pLng = lng is num ? lng.toDouble() : double.tryParse(lng.toString());
      if (pLat == null || pLng == null) continue;

      final dist = distanceBetween(
        startLatitude: position.latitude,
        startLongitude: position.longitude,
        endLatitude: pLat,
        endLongitude: pLng,
      );

      if (dist < minDistance) {
        minDistance = dist;
        closest = p;
      }
    }

    return closest;
  }
}
