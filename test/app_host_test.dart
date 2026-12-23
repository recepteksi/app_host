import 'package:app_host/app_host.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final List<MethodCall> calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('app_host'), (
      MethodCall c,
    ) async {
      calls.add(c);
      return switch (c.method) {
        'info' => <String, Object>{
            'version': '1.2.3',
            'id': 'com.example',
            'tv': true,
            'sleepMs': 60000,
          },
        'filesDir' => '/files',
        'takeLink' => 'app://x',
        'online' => false,
        'setKeepScreenOn' => null,
        _ => true,
      };
    });
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  for (final TargetPlatform p in <TargetPlatform>[
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.macOS,
  ]) {
    test('asks ${p.name}', () async {
      debugDefaultTargetPlatformOverride = p;
      final HostInfo i = await AppHost.info();
      expect(
        (i.version, i.id, i.isTv, i.lowRam, i.sleepsAfter, i.keepsScreenOn),
        (
          '1.2.3',
          'com.example',
          true,
          false,
          const Duration(minutes: 1),
          false
        ),
      );
      expect(await AppHost.filesDir(), '/files');
      expect(await AppHost.takeLink(), 'app://x');
      expect(await AppHost.isOnline(), isFalse);
      await AppHost.keepScreenOn(on: true);
      expect(calls.last.arguments, isTrue);
      expect(await AppHost.openUrl(Uri.parse('https://example.com')), isTrue);
      expect(await AppHost.openSettings(date: true), isTrue);
      expect(calls.last.arguments, 'date');
    });
  }

  test('without a registered platform nobody is asked', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect((await AppHost.info()).version, isEmpty);
    expect(await AppHost.filesDir(), isNull);
    expect(await AppHost.takeLink(), isNull);
    expect(await AppHost.isOnline(), isTrue);
    await AppHost.keepScreenOn(on: true);
    expect(await AppHost.openSettings(), isFalse);
    expect(calls, isEmpty);
  });

  void answer(Future<Object?> Function(MethodCall) f) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('app_host'), f);

  test('every fact is its own, and none is made up', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    for (final String yes in <String>['tv', 'lowRam', 'keepScreenOn']) {
      answer((_) async => <String, Object>{yes: true});
      final HostInfo i = await AppHost.info();
      expect(
        (i.isTv, i.lowRam, i.keepsScreenOn),
        (yes == 'tv', yes == 'lowRam', yes == 'keepScreenOn'),
      );
    }
    const HostInfo i = HostInfo();
    expect((i.isTv, i.lowRam, i.keepsScreenOn), (false, false, false));
  });

  test('all settings, unless the page for the time is asked for', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await AppHost.openSettings();
    expect(calls.single.arguments, 'all');
  });

  test('without an answer nothing opened, and there may be a network',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    answer((_) async => null);
    expect(await AppHost.openSettings(), isFalse);
    expect(await AppHost.openUrl(Uri.parse('https://example.com')), isFalse);
    expect(await AppHost.isOnline(), isTrue);
  });

  test('a system that fails says so to the app', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    answer((_) async => throw PlatformException(code: 'no'));
    await expectLater(
        AppHost.keepScreenOn(on: true), throwsA(isA<PlatformException>()));
  });
}
