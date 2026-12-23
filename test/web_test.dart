@TestOn('browser')
library;

import 'package:app_host/app_host.dart';
import 'package:app_host/src/web_app_host.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

void main() {
  test('in a browser: the choice is kept, nothing throws', () async {
    WebAppHost.registerWith(webPluginRegistrar);
    await AppHost.keepScreenOn(on: true);
    expect((await AppHost.info()).keepsScreenOn, isTrue);
    await AppHost.keepScreenOn(on: false);
    expect((await AppHost.info()).keepsScreenOn, isFalse);
    expect(await AppHost.isOnline(), isTrue);
    expect(await AppHost.filesDir(), isNull);
    expect(await AppHost.openSettings(), isFalse);
    expect(await AppHost.takeLink(), startsWith('http'));
    expect(await AppHost.takeLink(), isNull);
  });
}
