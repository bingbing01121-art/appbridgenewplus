// This is a basic Flutter integration test.
// Since integration tests run in a full Flutter application, they can interact
// with the host side of a plugin implementation, unlike Dart unit tests.
// For more information about Flutter integration tests, please see
// https://docs.flutter.dev/cookbook/testing/integration/introduction

import 'package:appbridgenewplus/appbridgenewplus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Download / APK / Cache Integration Tests', () {
    final Appbridgenew plugin = Appbridgenew();

    testWidgets('download.start returns a task ID',
        (WidgetTester tester) async {
      // It's hard to test actual download completion in integration tests without a mock server
      // or a very reliable network. We'll check if the method call returns a valid structure.
      final result = await plugin.callModuleMethod('download.start', {
        'url':
            'https://www.example.com/testfile.txt', // Use a small, accessible file
        'fileName': 'testfile.txt',
      });

      expect(result.code, 0);
      expect(result.data, isA<Map>());
      expect((result.data as Map).containsKey('id'), true);
      expect((result.data as Map)['id'], isA<String>());
    });

    testWidgets('apk.isInstalled returns boolean', (WidgetTester tester) async {
      // Test with a known package name (e.g., Google Maps)
      final result = await plugin.callModuleMethod('apk.isInstalled', {
        'packageName': 'com.google.android.apps.maps',
      });

      expect(result.code, 0);
      expect(result.data, isA<bool>());
    });

    testWidgets('cache.getSize returns size in bytes',
        (WidgetTester tester) async {
      final result = await plugin.callModuleMethod('cache.getSize', {});

      expect(result.code, 0);
      expect(result.data, isA<Map>());
      expect((result.data as Map).containsKey('size'), true);
      expect((result.data as Map)['size'], isA<int>());
      expect((result.data as Map).containsKey('unit'), true);
      expect((result.data as Map)['unit'], 'bytes');
    });

    // Add more tests for other methods as needed, following a similar pattern.
    // For methods like apk.install, apk.open, download.m3u8, which involve user interaction
    // or complex native logic, focus on verifying method call success and error handling.
  });
}
