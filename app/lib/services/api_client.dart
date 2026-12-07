import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();
String generateClientSyncId() => _uuid.v4();

// In-memory JWT cache — avoids hitting SharedPreferences on every request.
String? _cachedJwt;

Future<String?> _loadJwt() async {
  if (_cachedJwt != null) return _cachedJwt;
  final prefs = await SharedPreferences.getInstance();
  _cachedJwt = prefs.getString('jwt');
  return _cachedJwt;
}

Future<void> setJwt(String? token) async {
  _cachedJwt = token;
  final prefs = await SharedPreferences.getInstance();
  if (token == null) {
    await prefs.remove('jwt');
  } else {
    await prefs.setString('jwt', token);
  }
}

bool isUnauthorizedError(Object error) {
  return error is DioException && error.response?.statusCode == 401;
}

String get _resolvedBaseUrl {
  const bool useLocal = bool.fromEnvironment('LOCAL_BACKEND', defaultValue: true);
  if (!useLocal) return 'https://sitesync-backend.vercel.app';
  if (kIsWeb) return 'http://localhost:3000';
  // For physical Android devices via USB (with `adb reverse tcp:3000 tcp:3000`)
  // and local emulators, localhost:3000 forwards directly to the Mac host.
  if (defaultTargetPlatform == TargetPlatform.android) return 'http://localhost:3000';
  return 'http://127.0.0.1:3000';
}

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
              options.baseUrl = (customUrl != null && customUrl.isNotEmpty)
                  ? customUrl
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
