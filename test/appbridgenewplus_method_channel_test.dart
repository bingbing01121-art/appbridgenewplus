import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appbridgenewplus/appbridgenewplus_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel =
      MethodChannel('com.example.appbridgenewplus/app');
  const MethodChannel notificationsChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      channel,
      (MethodCall methodCall) async {
        return '42';
      },
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      notificationsChannel,
      (MethodCall methodCall) async {
        if (methodCall.method == 'initialize') {
          return true;
        }
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, null);
  });

  test('getPlatformVersion', () async {
    MethodChannelAppbridgenew platform = MethodChannelAppbridgenew();
    expect(await platform.getPlatformVersion(), '42');
  });
}
