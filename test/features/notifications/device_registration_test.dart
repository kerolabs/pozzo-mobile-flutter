import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/core/network/api_exception.dart';
import 'package:pozzo/features/notifications/infrastructure/local/notice_preferences.dart';
import 'package:pozzo/features/notifications/infrastructure/notification_repository_impl.dart';
import 'package:pozzo/features/notifications/infrastructure/push/push_messages.dart';
import 'package:pozzo/features/notifications/infrastructure/remote/notifications_api.dart';

class FakePush extends Fake implements PushMessages {
  String? pushToken = 'token-1';

  @override
  Future<String?> token() async => pushToken;
}

class FakeApi extends Fake implements NotificationsApi {
  final registered = <String>[];
  final unregistered = <String>[];
  int inFlight = 0;
  int mostInFlight = 0;
  bool failUnregister = false;

  @override
  Future<String> registerDevice(String pushToken) async {
    inFlight++;
    mostInFlight = inFlight > mostInFlight ? inFlight : mostInFlight;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    inFlight--;
    registered.add(pushToken);
    return 'device-${registered.length}';
  }

  @override
  Future<void> unregisterDevice(String deviceId) async {
    if (failUnregister) throw const AppException('Sin conexión.');
    unregistered.add(deviceId);
  }
}

class FakePreferences extends Fake implements NoticePreferences {
  String? savedDeviceId;

  @override
  Future<String?> deviceId() async => savedDeviceId;

  @override
  Future<void> saveDeviceId(String deviceId) async => savedDeviceId = deviceId;

  @override
  Future<void> clearDeviceId() async => savedDeviceId = null;
}

void main() {
  late FakePush push;
  late FakeApi api;
  late FakePreferences preferences;
  late NotificationRepositoryImpl repository;

  setUp(() {
    push = FakePush();
    api = FakeApi();
    preferences = FakePreferences();
    repository = NotificationRepositoryImpl(api: api, preferences: preferences, push: push);
  });

  test('the phone is registered with its push token and the device id is kept', () async {
    await repository.registerDevice();

    expect(api.registered, ['token-1']);
    expect(preferences.savedDeviceId, 'device-1');
  });

  test('without Firebase there is no token and nothing is registered', () async {
    push.pushToken = null;

    await repository.registerDevice();

    expect(api.registered, isEmpty);
    expect(preferences.savedDeviceId, isNull);
  });

  test('two registrations at the same moment run one after the other', () async {
    await Future.wait([repository.registerDevice(), repository.registerDevice()]);

    expect(api.registered, hasLength(2));
    expect(api.mostInFlight, 1);
  });

  test('closing the session unregisters the device and forgets it', () async {
    preferences.savedDeviceId = 'device-7';

    await repository.unregisterDevice();

    expect(api.unregistered, ['device-7']);
    expect(preferences.savedDeviceId, isNull);
  });

  test('the device is forgotten even when the backend cannot be reached', () async {
    preferences.savedDeviceId = 'device-7';
    api.failUnregister = true;

    await expectLater(repository.unregisterDevice(), throwsA(isA<AppException>()));
    expect(preferences.savedDeviceId, isNull);
  });

  test('a phone that was never registered has nothing to unregister', () async {
    await repository.unregisterDevice();

    expect(api.unregistered, isEmpty);
  });
}
