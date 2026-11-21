import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_client.dart';
import '../models/user_role.dart';

export '../models/user_role.dart' show User, UserRole;

final usersProvider = FutureProvider<List<User>>((ref) async {
  List<dynamic> parseList(dynamic raw) {
    if (raw is List) return raw;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) return decoded;
      } catch (_) {}
    }
    return [];
  }

  try {
    final response = await apiClient.get('/users/assignable');
    final data = parseList(response.data);
    return data
        .whereType<Map>()
        .map((json) => User.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  } catch (e) {
    try {
      final response = await apiClient.get('/users');
      final data = parseList(response.data);
      return data
          .whereType<Map>()
          .map((json) => User.fromJson(Map<String, dynamic>.from(json)))
          .toList();
    } catch (_) {
      return [];
    }
  }
});
