import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appbridgenewplus/appbridgenewplus.dart';
import 'package:appbridgenewplus/appbridgenewplus_platform_interface.dart';
import 'package:appbridgenewplus/appbridgenewplus_method_channel.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockAppbridgenewPlatform extends Mock
    with MockPlatformInterfaceMixin
    implements AppbridgenewPlatform {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel notificationsChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    notificationsChannel,
    (MethodCall methodCall) async {
      return true;
    },
  );

  final AppbridgenewPlatform initialPlatform = AppbridgenewPlatform.instance;

  test('$MethodChannelAppbridgenew is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelAppbridgenew>());
  });

  test('getPlatformVersion', () async {
    Appbridgenew AppbridgenewplusPlugin = Appbridgenew();
    MockAppbridgenewPlatform fakePlatform = MockAppbridgenewPlatform();
    AppbridgenewPlatform.instance = fakePlatform;

    when(() => fakePlatform.getPlatformVersion()).thenAnswer((_) async => '42');

    expect(await AppbridgenewplusPlugin.getPlatformVersion(), '42');
  });
}
