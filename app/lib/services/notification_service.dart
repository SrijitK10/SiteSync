import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'platform_utils.dart';

const String _webVapidKey =
    'BJNt00XCDiEsjEznVjFLbqgDjwPU5m6c3MfydPidyy36FWeTPqSoUcEVSg4hIrVeIC526LPO9vOE2bYnN3jJ7AE';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Handling a background message: ${message.messageId}');
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  FirebaseMessaging get _firebaseMessaging => FirebaseMessaging.instance;

  final StreamController<String> _routeController =
      StreamController<String>.broadcast();
  Stream<String> get onRoute => _routeController.stream;

  final StreamController<RemoteMessage> _foregroundMessageController =
      StreamController<RemoteMessage>.broadcast();
  Stream<RemoteMessage> get onForegroundMessage =>
      _foregroundMessageController.stream;

  final StreamController<String> _tokenRefreshController =
      StreamController<String>.broadcast();
  Stream<String> get onTokenRefresh => _tokenRefreshController.stream;

  String? _pendingInitialRoute;

  String? consumePendingInitialRoute() {
    final route = _pendingInitialRoute;
    _pendingInitialRoute = null;
    return route;
  }

  Future<void> initialize() async {
    if (isWindowsDesktop) {
      return;
    }

    try {
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(
          _firebaseMessagingBackgroundHandler,
        );
      }

      final settings = await _firebaseMessaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('User granted notification permission');
      }

      if (!kIsWeb) {
        await _firebaseMessaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );

        const initializationSettingsAndroid =
            AndroidInitializationSettings('@mipmap/ic_launcher');
        const initializationSettingsIOS = DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        );
        const initializationSettings = InitializationSettings(
          android: initializationSettingsAndroid,
          iOS: initializationSettingsIOS,
        );

        await _localNotifications.initialize(
          initializationSettings,
          onDidReceiveNotificationResponse: (NotificationResponse response) {
            final payload = response.payload;
            if (payload != null && payload.isNotEmpty) {
              _routeController.add(payload);
            }
          },
        );

        final androidImpl = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();

        if (androidImpl != null) {
          const channels = [
            AndroidNotificationChannel(
              'task_notifications',
              'Task Assignments & Reminders',
              description:
                  'Notifications when tasks are assigned or reminded by admins.',
              importance: Importance.max,
            ),
            AndroidNotificationChannel(
              'critical_alerts',
              'Critical Site Alerts',
              description:
                  'Urgent task blockers, stock-outs, and invoice alerts.',
              importance: Importance.max,
            ),
            AndroidNotificationChannel(
              'high_importance_channel',
              'High Importance Notifications',
              description:
                  'This channel is used for important notifications.',
              importance: Importance.max,
            ),
            AndroidNotificationChannel(
              'daily_digest',
              'Daily AI Briefing',
              description: 'Daily portfolio summary alerts.',
              importance: Importance.defaultImportance,
            ),
          ];

          for (final ch in channels) {
            await androidImpl.createNotificationChannel(ch);
          }
        }
      }

      // Foreground message listener
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        _foregroundMessageController.add(message);

        final notification = message.notification;
        final isAndroid =
            !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

        if (notification != null && isAndroid) {
          final type = message.data['type']?.toString() ?? '';
          final priority = message.data['priority']?.toString() ?? '';
          final channelId =
              (type == 'task_assigned' ||
                      type == 'task_reminder' ||
                      type == 'task_created' ||
                      type == 'task_completed')
                  ? 'task_notifications'
                  : (priority == 'critical' ||
                          type == 'task_blocker' ||
                          type == 'material_request')
                      ? 'critical_alerts'
                      : (type == 'daily_digest' || type == 'weekly_report_ready')
                          ? 'daily_digest'
                          : 'high_importance_channel';
          final channelName = switch (channelId) {
            'task_notifications' => 'Task Assignments & Reminders',
            'critical_alerts' => 'Critical Site Alerts',
            'daily_digest' => 'Daily AI Briefing',
            _ => 'High Importance Notifications',
          };

          final bodyText = notification.body ?? '';
          final styleInfo = bodyText.isNotEmpty
              ? BigTextStyleInformation(
                  bodyText,
                  contentTitle: notification.title,
                )
              : null;

          _localNotifications.show(
            notification.hashCode,
            notification.title,
            notification.body,
            NotificationDetails(
              android: AndroidNotificationDetails(
                channelId,
                channelName,
                icon: '@mipmap/ic_launcher',
                importance: channelId == 'daily_digest'
                    ? Importance.defaultImportance
                    : Importance.max,
                priority: channelId == 'daily_digest'
                    ? Priority.defaultPriority
                    : Priority.high,
                styleInformation: styleInfo,
              ),
              iOS: const DarwinNotificationDetails(),
            ),
            payload: message.data['route']?.toString() ?? '/my-tasks',
          );
        }
      });

      // Token rotation listener
      _firebaseMessaging.onTokenRefresh.listen((newToken) {
        if (newToken.isNotEmpty) {
          _tokenRefreshController.add(newToken);
        }
      });

      // Opened from background state
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        final route = message.data['route']?.toString();
        if (route != null && route.isNotEmpty) {
          _routeController.add(route);
        }
      });

      // Launched from terminated state
      final initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      final initialRoute = initialMessage?.data['route']?.toString();
      if (initialRoute != null && initialRoute.isNotEmpty) {
        _pendingInitialRoute = initialRoute;
        Future.delayed(const Duration(milliseconds: 600), () {
          final pending = consumePendingInitialRoute();
          if (pending != null && pending.isNotEmpty) {
            _routeController.add(pending);
          }
        });
      }
    } catch (e) {
      debugPrint('Failed to initialize notifications: $e');
    }
  }

  Future<String?> getToken() async {
    if (isWindowsDesktop) {
      return null;
    }

    try {
      return await _firebaseMessaging.getToken(
        vapidKey: kIsWeb ? _webVapidKey : null,
      );
    } catch (e) {
      debugPrint('Failed to get FCM token: $e');
      return null;
    }
  }
}
