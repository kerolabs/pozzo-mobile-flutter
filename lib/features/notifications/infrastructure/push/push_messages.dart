import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Firebase Cloud Messaging on the phone. Android shows by itself the notices that arrive while the app is
/// closed or in the background; the ones that arrive while it is open are shown here, in the same channel.
/// Tapping any of them gives its deep link, as "pozzo://groups/{id}/reviews", through [taps].
class PushMessages {
  PushMessages({FlutterLocalNotificationsPlugin? local}) : _local = local ?? FlutterLocalNotificationsPlugin();

  /// The channel the backend notices use, the same as in the Android manifest.
  static const channelId = 'pozzo_notices';
  static const _channelName = 'Recordatorios y avisos';
  static const _channelDescription = 'Recordatorios antes del corte y avisos de tus juntas';
  static const _icon = 'ic_notification';

  /// Key of the screen to open, as the backend sends it in the data of each push.
  static const _deepLinkKey = 'deepLink';

  final FlutterLocalNotificationsPlugin _local;
  final _taps = StreamController<String>.broadcast();
  String? _launchDeepLink;
  bool _available = false;

  /// The deep links of the notices the member taps while the app runs.
  Stream<String> get taps => _taps.stream;

  /// Starts Firebase and the channel of the notices. A phone without Google Play services keeps the app
  /// without notifications; the notices are still in the "Avisos" tab.
  Future<void> start() async {
    try {
      await Firebase.initializeApp();
      await _local.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings(_icon)),
        onDidReceiveNotificationResponse: (response) => _tap(response.payload),
      );
      await _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              channelId,
              _channelName,
              description: _channelDescription,
              importance: Importance.high,
            ),
          );
      FirebaseMessaging.onMessage.listen(_showWhileOpen);
      FirebaseMessaging.onMessageOpenedApp.listen((message) => _tap(_deepLinkOf(message)));

      // A notice tapped while the app was closed: Firebase keeps its message, the plugin the ones it showed.
      _launchDeepLink = _deepLinkOf(await FirebaseMessaging.instance.getInitialMessage());
      final launch = await _local.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        _launchDeepLink ??= launch.notificationResponse?.payload;
      }
      _available = true;
    } catch (error) {
      debugPrint('Push notifications are not available: $error');
    }
  }

  /// The deep link of the notice that opened the app, given once.
  String? takeLaunchDeepLink() {
    final deepLink = _launchDeepLink;
    _launchDeepLink = null;
    return deepLink;
  }

  /// Android 13 and later ask the member before showing notifications; earlier versions allow them.
  Future<void> requestPermission() async {
    if (_available) await FirebaseMessaging.instance.requestPermission();
  }

  // The backend sends each push to an FCM registration token, as for the Android app. The newer register()
  // gives a Firebase Installation ID for direct send instead, which the backend does not use.

  /// The token the backend sends the pushes of this phone to, or null without Firebase.
  // ignore: deprecated_member_use
  Future<String?> token() async => _available ? FirebaseMessaging.instance.getToken() : null;

  /// A new token when Firebase rotates it.
  // ignore: deprecated_member_use
  Stream<String> get tokenRefresh => _available ? FirebaseMessaging.instance.onTokenRefresh : const Stream.empty();

  Future<void> _showWhileOpen(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    final id = message.data['notificationId'] as String? ?? message.messageId ?? notification.hashCode.toString();
    await _local.show(
      id: id.hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          _channelName,
          channelDescription: _channelDescription,
          icon: _icon,
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(notification.body ?? ''),
        ),
      ),
      payload: _deepLinkOf(message),
    );
  }

  static String? _deepLinkOf(RemoteMessage? message) => message?.data[_deepLinkKey] as String?;

  void _tap(String? deepLink) {
    if (deepLink != null && deepLink.isNotEmpty) _taps.add(deepLink);
  }
}
