import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_client.dart';
import 'auth_provider.dart';

class NotificationsInboxState {
  final bool isLoading;
  final List<Map<String, dynamic>> notifications;
  final int unreadCount;
  final String? error;

  const NotificationsInboxState({
    this.isLoading = false,
    this.notifications = const [],
    this.unreadCount = 0,
    this.error,
  });

  NotificationsInboxState copyWith({
    bool? isLoading,
    List<Map<String, dynamic>>? notifications,
    int? unreadCount,
    String? error,
  }) {
    return NotificationsInboxState(
      isLoading: isLoading ?? this.isLoading,
      notifications: notifications ?? this.notifications,
      unreadCount: unreadCount ?? this.unreadCount,
      error: error,
    );
  }
}

class NotificationsInboxNotifier extends Notifier<NotificationsInboxState> {
  @override
  NotificationsInboxState build() {
    final auth = ref.watch(authProvider);
    if (auth.isAuthenticated && auth.currentUser != null) {
      Future.microtask(refresh);
      return const NotificationsInboxState(isLoading: true);
    }
    return const NotificationsInboxState();
  }

  Future<void> refresh() async {
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated) return;

    try {
      final res = await apiClient.get('/notifications/my');
      final data = res.data;
      if (data is Map) {
        final rawList = (data['notifications'] as List?) ?? const [];
        final list = rawList
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        final unread = (data['unreadCount'] as num?)?.toInt() ??
            list.where((n) => n['is_read'] != true).length;

        state = NotificationsInboxState(
          isLoading: false,
          notifications: list,
          unreadCount: unread,
        );
      } else {
        state = state.copyWith(isLoading: false);
      }
    } catch (e) {
      debugPrint('Failed to load user notifications: $e');
      state = state.copyWith(
        isLoading: false,
        error: 'Could not load notifications',
      );
    }
  }

  Future<void> markAsRead(String notificationId) async {
    final updatedList = state.notifications.map((n) {
      final nid = (n['id'] ?? n['_id'] ?? '').toString();
      if (nid == notificationId) {
        return {...n, 'is_read': true};
      }
      return n;
    }).toList();
    final newUnread = updatedList.where((n) => n['is_read'] != true).length;
    state = state.copyWith(
      notifications: updatedList,
      unreadCount: newUnread,
    );

    try {
      await apiClient.patch('/notifications/$notificationId/read');
    } catch (e) {
      debugPrint('Failed to mark notification read: $e');
    }
  }

  Future<void> markAllAsRead() async {
    final updatedList = state.notifications
        .map((n) => {...n, 'is_read': true})
        .toList();
    state = state.copyWith(notifications: updatedList, unreadCount: 0);

    try {
      await apiClient.patch('/notifications/read-all');
    } catch (e) {
      debugPrint('Failed to mark all notifications read: $e');
    }
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsInboxNotifier, NotificationsInboxState>(
      NotificationsInboxNotifier.new,
    );
