import 'package:pozzo/features/notifications/domain/notifications.dart';
import 'package:pozzo/features/notifications/infrastructure/local/notice_preferences.dart';
import 'package:pozzo/features/notifications/infrastructure/push/push_messages.dart';
import 'package:pozzo/features/notifications/infrastructure/remote/notifications_api.dart';

class NotificationRepositoryImpl implements NotificationRepository {
  NotificationRepositoryImpl({required this.api, required this.preferences, required this.push});

  final NotificationsApi api;
  final NoticePreferences preferences;
  final PushMessages push;

  /// The session and Firebase may both register the phone at the same moment: one at a time, so the
  /// second finds the device the first one saved instead of racing it.
  Future<void> _registration = Future.value();

  @override
  Future<List<Notice>> getMyNotices() async {
    final notices = await api.getMyNotices();
    return notices..sort((a, b) => b.sentAt.compareTo(a.sentAt));
  }

  @override
  Future<ReminderPlan> getReminderPlan(String groupId) => api.getReminderPlan(groupId);

  @override
  Future<ReminderPlan> saveReminderPlan(ReminderPlan plan) => api.saveReminderPlan(plan);

  @override
  Future<DateTime?> lastSeenAt() => preferences.lastSeenAt();

  @override
  Future<void> markSeen(DateTime until) => preferences.saveLastSeenAt(until);

  @override
  Future<void> registerDevice() {
    final next = _registration.catchError((Object _) {}).then((_) async {
      final token = await push.token();
      if (token == null) return;
      await preferences.saveDeviceId(await api.registerDevice(token));
    });
    _registration = next;
    return next;
  }

  @override
  Future<void> unregisterDevice() async {
    final deviceId = await preferences.deviceId();
    if (deviceId == null) return;
    try {
      await api.unregisterDevice(deviceId);
    } finally {
      // Without a session the device no longer belongs to anyone; it is forgotten either way.
      await preferences.clearDeviceId();
    }
  }
}
