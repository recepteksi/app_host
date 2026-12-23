@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:app_host/app_host.dart';
import 'package:app_host/src/web_app_host.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

@JS('eval')
external JSAny? _js(String code);

/// A browser whose answers the tests choose. `held` counts the locks that are
/// on, `asked` all requests.
const String _browser = '''
  window.t = {held: 0, asked: 0, refuse: false, slow: 0, visible: 'visible',
              fetch: window.fetch, opened: []};
  Object.defineProperty(navigator, 'wakeLock', {configurable: true, value: {
    request: async () => {
      t.asked++;
      if (t.slow) await new Promise((r) => setTimeout(r, t.slow));
      if (t.refuse) throw new DOMException('battery', 'NotAllowedError');
      t.held++;
      const lock = {released: false, release: async () => {
        if (!lock.released) t.held--;
        lock.released = true;
      }};
      t.last = lock;
      return lock;
    }}});
  Object.defineProperty(document, 'visibilityState',
      {configurable: true, get: () => t.visible});
  window.open = (...a) => { t.opened.push(a.join(' ')); return null; };
''';
const String _normal = '''
  delete navigator.wakeLock;
  delete document.visibilityState;
  delete window.localStorage;
  window.fetch = t.fetch;
''';

int _held() => (_js('t.held')! as JSNumber).toDartInt;
int _asked() => (_js('t.asked')! as JSNumber).toDartInt;
Future<void> _wait([int ms = 30]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void _versionJson(String answer) => _js('window.fetch = async () => $answer');

/// `flutter test --coverage` cannot measure browser code: each way through
/// `web_app_host.dart` has its own test here.
void main() {
  Object? storage;

  setUp(() {
    storage = _js("Object.getOwnPropertyDescriptor(window, 'localStorage')");
    _js(_browser);
    web.window.localStorage.clear();
  });
  tearDown(() {
    _js(_normal);
    (_js('(d) => Object.defineProperty(window, "localStorage", d)')!
            as JSFunction)
        .callAsFunction(null, storage as JSAny?);
  });

  // One test: a registered host listens to the page for good.
  test('registered: the last choice holds, also after the page was hidden',
      () async {
    web.window.localStorage.setItem('app_host.keepScreenOn', 'true');
    WebAppHost.registerWith(webPluginRegistrar);
    await _wait();
    expect(_held(), 1, reason: 'the choice of the last visit');
    _js("t.last.release(); t.visible = 'hidden';"
        "document.dispatchEvent(new Event('visibilitychange'))");
    await _wait();
    expect(_held(), 0);
    _js("t.visible = 'visible';"
        "document.dispatchEvent(new Event('visibilitychange'))");
    await _wait();
    expect(_held(), 1);

    expect((await AppHost.info()).keepsScreenOn, isTrue);
    await AppHost.keepScreenOn(on: false);
    expect((await AppHost.info()).keepsScreenOn, isFalse);
    expect(_held(), 0);
  });

  test('what a page has not is a no', () async {
    final WebAppHost host = WebAppHost();
    expect(await host.isOnline(), isTrue);
    expect(await host.filesDir(), isNull);
    expect(await host.openSettings(date: true), isFalse);
    expect(await host.takeLink(), startsWith('http'));
    expect(await host.takeLink(), isNull);
  });

  // The browser takes a moment to give the lock. Switched off (or asked again)
  // in that moment, the late lock stayed on for good.
  test('switched off while the browser is still thinking: off', () async {
    final WebAppHost host = WebAppHost();
    _js('t.slow = 20');
    await Future.wait(<Future<void>>[
      host.keepScreenOn(on: true),
      host.keepScreenOn(on: true),
      host.keepScreenOn(on: false),
    ]);
    await _wait(80);
    expect(_held(), 0);
  });

  test('a refused lock is no error, and the next try can work', () async {
    final WebAppHost host = WebAppHost();
    _js('t.refuse = true');
    await host.keepScreenOn(on: true);
    expect((_held(), _asked()), (0, 1));
    _js('t.refuse = false');
    await host.keepScreenOn(on: true);
    expect(_held(), 1);
    await host.keepScreenOn(on: false);
  });

  test('a browser without wake lock', () async {
    _js("delete navigator.wakeLock;"
        "Object.defineProperty(Navigator.prototype, 'wakeLock_', {value: 1});"
        "t.d = Object.getOwnPropertyDescriptor(Navigator.prototype, 'wakeLock');"
        "delete Navigator.prototype.wakeLock");
    addTearDown(() => _js("if (t.d) Object.defineProperty("
        "Navigator.prototype, 'wakeLock', t.d)"));
    await WebAppHost().keepScreenOn(on: true);
    expect(_asked(), 0);
  });

  test('blocked storage: the screen is held, only not remembered', () async {
    _js("Object.defineProperty(window, 'localStorage', {configurable: true,"
        "get: () => { throw new DOMException('no', 'SecurityError'); }})");
    final WebAppHost host = WebAppHost();
    await host.keepScreenOn(on: true);
    expect(_held(), 1);
    expect((await host.info()).keepsScreenOn, isFalse);
    await host.keepScreenOn(on: false);
  });

  test('version.json: there, missing, broken, offline', () async {
    final WebAppHost host = WebAppHost();
    _versionJson(
        "new Response('{\"version\":\"2.1\",\"package_name\":\"b\"}')");
    final HostInfo i = await host.info();
    expect((i.version, i.id), ('2.1', 'b'));
    for (final String answer in <String>[
      "new Response('', {status: 404})",
      "new Response('<html>')",
      "new Response('{}')",
      "{ throw new TypeError('offline') }",
    ]) {
      _versionJson(answer);
      expect((await host.info()).version, isEmpty, reason: answer);
    }
  });

  test('a link opens in a new tab that cannot reach back', () async {
    expect(
        await WebAppHost().openUrl(Uri.parse('https://example.com/a')), isTrue);
    expect(
      (_js('t.opened[0]')! as JSString).toDart,
      'https://example.com/a _blank noopener',
    );
  });
}
