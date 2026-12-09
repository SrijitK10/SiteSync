import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'platform_env_stub.dart' if (dart.library.io) 'platform_env_io.dart';

const _uuid = Uuid();
String generateClientSyncId() => _uuid.v4();

const _secureStorage = FlutterSecureStorage();
const _kJwtKey = 'jwt';

// In-memory JWT cache — avoids hitting storage on every request.
String? _cachedJwt;

Future<String?> getJwt() => _loadJwt();

Future<String?> _loadJwt() async {
  if (isRunningInFlutterTest) {
    final prefs = await SharedPreferences.getInstance();
    _cachedJwt = prefs.getString(_kJwtKey);
    return _cachedJwt;
  }
  if (_cachedJwt != null) return _cachedJwt;
  if (!kIsWeb) {
    try {
      final secureToken = await _secureStorage.read(key: _kJwtKey);
      if (secureToken != null && secureToken.isNotEmpty) {
        _cachedJwt = secureToken;
        return _cachedJwt;
      }
      // One-time migration from legacy SharedPreferences storage
      final prefs = await SharedPreferences.getInstance();
      final legacyToken = prefs.getString(_kJwtKey);
      if (legacyToken != null && legacyToken.isNotEmpty) {
        await _secureStorage.write(key: _kJwtKey, value: legacyToken);
        await prefs.remove(_kJwtKey);
        _cachedJwt = legacyToken;
        return _cachedJwt;
      }
      return null;
    } catch (_) {
      // Fall back to SharedPreferences when secure storage plugin is unavailable (e.g. unit/widget tests).
    }
  }

  final prefs = await SharedPreferences.getInstance();
  _cachedJwt = prefs.getString(_kJwtKey);
  return _cachedJwt;
}

Future<void> setJwt(String? token) async {
  _cachedJwt = token;
  if (!kIsWeb && !isRunningInFlutterTest) {
    try {
      if (token == null) {
        await _secureStorage.delete(key: _kJwtKey);
      } else {
        await _secureStorage.write(key: _kJwtKey, value: token);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kJwtKey);
      return;
    } catch (_) {
      // Fall back to SharedPreferences when secure storage plugin is unavailable.
    }
  }

  final prefs = await SharedPreferences.getInstance();
  if (token == null) {
    await prefs.remove(_kJwtKey);
  } else {
    await prefs.setString(_kJwtKey, token);
  }
}

bool isUnauthorizedError(Object error) {
  return error is DioException && error.response?.statusCode == 401;
}

bool _isAllowedCustomBackendUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
  if (kReleaseMode) {
    return uri.scheme == 'https';
  }
  return uri.scheme == 'https' ||
      (uri.scheme == 'http' &&
          (uri.host == 'localhost' || uri.host == '127.0.0.1'));
}

const String kProductionBackendUrl = 'https://sitesync-backend.vercel.app';

String resolveApiBaseUrl({
  bool? useLocalOverride,
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
}) {
  final useLocal = useLocalOverride ??
      const bool.fromEnvironment(
        'LOCAL_BACKEND',
        defaultValue: !kReleaseMode,
      );
  if (!useLocal) return kProductionBackendUrl;
  if (isWeb) return 'http://localhost:3000';
  // For physical Android devices via USB (with `adb reverse tcp:3000 tcp:3000`)
  // and local emulators, localhost:3000 forwards directly to the Mac host.
  final targetPlatform = platform ?? defaultTargetPlatform;
  if (targetPlatform == TargetPlatform.android) return 'http://localhost:3000';
  return 'http://127.0.0.1:3000';
}

String get _resolvedBaseUrl => resolveApiBaseUrl();

final Dio apiClient =
    Dio(
        BaseOptions(
          baseUrl: const String.fromEnvironment('API_URL', defaultValue: ''),
          connectTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
        ),
      )
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.baseUrl.isEmpty) {
              final prefs = await SharedPreferences.getInstance();
              final customUrl = prefs.getString('custom_backend_url');
              options.baseUrl = (customUrl != null &&
                      customUrl.isNotEmpty &&
                      _isAllowedCustomBackendUrl(customUrl))
                  ? customUrl.trim()
                  : _resolvedBaseUrl;
            }
            final token = await _loadJwt();
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }

            final prefs = await SharedPreferences.getInstance();
            final locale = prefs.getString('app_locale') ?? 'en';
            options.headers['Accept-Language'] = locale;

            debugPrint('[API Request] ${options.method} ${options.uri}');
            return handler.next(options);
          },
          onError: (DioException e, handler) async {
            debugPrint('[API Error] ${e.requestOptions.method} ${e.requestOptions.uri} -> [${e.type}] ${e.message} (status: ${e.response?.statusCode})');
            return handler.next(e);
          },
        ),
      );
