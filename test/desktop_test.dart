@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_host/app_host.dart';
import 'package:app_host/src/desktop_app_host.dart';
import 'package:app_host/src/linux_app_host.dart';
import 'package:app_host/src/windows_app_host.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Calls extends WindowsCalls {
  final List<bool> held = <bool>[];
  String line = '';

  @override
  void hold(bool on) => held.add(on);

  @override
  String commandLine() => line;
}

/// The desktop's service that keeps the screen on.
class _ScreenSaver extends DBusObject {
  _ScreenSaver() : super(DBusObjectPath('/org/freedesktop/ScreenSaver'));

  String? by;

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall c) async {
    expect(c.name, 'Inhibit');
    by = c.sender;
    return DBusMethodSuccessResponse(<DBusValue>[const DBusUint32(1)]);
  }
}

void main() {
  late Directory dir;
  late _Calls calls;
  late List<String> ran;
  late Set<String> missing;

  Future<ProcessResult> run(String program, List<String> args) async {
    if (missing.contains(program)) throw ProcessException(program, args);
    ran.add(<String>[program, ...args].join(' '));
    return ProcessResult(1, 0, '', '');
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('app_host');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/app/data/flutter_assets/version.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode(<String, String>{
          'version': '1.2.3',
          'package_name': 'my_app',
        }),
      );
    calls = _Calls();
    ran = <String>[];
    missing = <String>{};
  });

  WindowsAppHost windows() => WindowsAppHost(
        run: run,
        environment: <String, String>{'APPDATA': '${dir.path}/data'},
        app: '${dir.path}/app',
        calls: calls,
      );
  LinuxAppHost linux(Map<String, String> env) =>
      LinuxAppHost(run: run, environment: env, app: '${dir.path}/app');

  test('the version and a folder of its own', () async {
    final DesktopAppHost host = windows();
    final HostInfo i = await host.info();
    expect((i.version, i.id, i.isTv), ('1.2.3', 'my_app', false));
    final String? files = await host.filesDir();
    expect(files, '${dir.path}/data/my_app');
    expect(Directory(files!).existsSync(), isTrue);
  });

  test('the screen choice is kept over a restart', () async {
    await windows().keepScreenOn(on: true);
    expect(calls.held, <bool>[true]);
    calls.held.clear();
    final WindowsAppHost next = windows();
    await next.applyChoice();
    expect(calls.held, <bool>[true]);
    expect((await next.info()).keepsScreenOn, isTrue);
    await next.keepScreenOn(on: false);
    calls.held.clear();
    await windows().applyChoice();
    expect(calls.held, isEmpty);
  });

  test('the link of the command line, once', () async {
    calls.line = r'"C:\Apps\my app.exe" "myapp://pair/a.b?x=1&y=2"';
    final WindowsAppHost host = windows();
    expect(await host.takeLink(), 'myapp://pair/a.b?x=1&y=2');
    expect(await host.takeLink(), isNull);
    calls.line = r'"C:\Apps\my app.exe"';
    expect(await windows().takeLink(), isNull);
  });

  test('links and settings; an address is never read by a shell', () async {
    await windows().openUrl(Uri.parse('https://example.com/?a=1&b=2'));
    expect(
      ran.single,
      'rundll32 url.dll,FileProtocolHandler https://example.com/?a=1&b=2',
    );
    ran.clear();
    missing = <String>{'gnome-control-center', 'kcmshell6'};
    final LinuxAppHost l = linux(<String, String>{});
    expect(await l.openSettings(date: true), isTrue);
    expect(ran.single, 'systemsettings');
    missing = <String>{'xdg-open'};
    expect(await l.openUrl(Uri.parse('https://example.com')), isFalse);
  });

  // GNOME's settings program runs for as long as its window is open, and the
  // answer waited for it (2026-12-23).
  test('settings that stay open are an answer, not a wait', () async {
    final LinuxAppHost l = LinuxAppHost(
      environment: <String, String>{},
      run: (String p, List<String> a) => Completer<ProcessResult>().future,
    );
    expect(
      await l.openSettings(date: false).timeout(const Duration(seconds: 10)),
      isTrue,
    );
  });

  test('Linux keeps its data where the desktop says', () async {
    expect(
      await linux(<String, String>{'HOME': dir.path}).filesDir(),
      '${dir.path}/.local/share/my_app',
    );
    expect(
      await linux(<String, String>{
        'HOME': '/x',
        'XDG_DATA_HOME': '${dir.path}/xdg',
      }).filesDir(),
      '${dir.path}/xdg/my_app',
    );
    expect(await linux(<String, String>{}).filesDir(), isNull);
  });

  test('a desktop that cannot hold its screen on is no error', () async {
    final LinuxAppHost l = LinuxAppHost(
      environment: <String, String>{'HOME': dir.path},
      app: '${dir.path}/app',
      bus: () => DBusClient(DBusAddress.unix(path: '${dir.path}/none')),
    );
    await l.keepScreenOn(on: true);
    expect((await l.info()).keepsScreenOn, isTrue);
    await l.keepScreenOn(on: false);
  });

  test('online means a connection; when it cannot be told, yes', () async {
    LinuxAppHost with_(Networks n) => LinuxAppHost(
          environment: <String, String>{},
          networks: n,
        );
    expect(await with_(() async => <NetworkInterface>[]).isOnline(), isFalse);
    expect(await with_(NetworkInterface.list).isOnline(), isA<bool>());
    expect(
      await with_(() async => throw const SocketException('no')).isOnline(),
      isTrue,
    );
  });

  test('a program that ends with an error opened nothing', () async {
    final LinuxAppHost l = LinuxAppHost(
      environment: <String, String>{},
      run: (String p, List<String> a) async => ProcessResult(1, 3, '', ''),
    );
    expect(await l.openUrl(Uri.parse('https://example.com')), isFalse);
    expect(await l.openSettings(date: false), isFalse);
  });

  test('Windows settings, all of them or the page for the time', () async {
    await windows().openSettings(date: false);
    await windows().openSettings(date: true);
    expect(ran.map((String s) => s.split(' ').last), <String>[
      'ms-settings:',
      'ms-settings:dateandtime',
    ]);
  });

  test('without version.json there is no folder and no crash', () async {
    final WindowsAppHost w = WindowsAppHost(
      environment: <String, String>{'APPDATA': dir.path},
      app: '${dir.path}/nowhere',
      calls: calls,
    );
    expect((await w.info()).version, isEmpty);
    expect(await w.filesDir(), isNull);
    await w.keepScreenOn(on: true);
    expect(calls.held, <bool>[true], reason: 'held, only not remembered');
  });

  test('a broken version.json does not stop the start of the app', () async {
    File('${dir.path}/app/data/flutter_assets/version.json')
        .writeAsStringSync('{');
    await windows().applyChoice();
    expect(calls.held, isEmpty);
  });

  // There are no D-Bus servers on Windows: the test would only wait.
  test('Linux holds the screen over D-Bus, and lets go of it',
      testOn: '!windows', () async {
    final DBusServer server = DBusServer();
    addTearDown(server.close);
    final DBusAddress address = await server.listenAddress(
      DBusAddress.unix(dir: Directory.systemTemp),
    );
    DBusClient connect() =>
        DBusClient(address, authClient: DBusAuthClient(uid: '0'));
    final DBusClient desktop = connect();
    addTearDown(desktop.close);
    final _ScreenSaver saver = _ScreenSaver();
    await desktop.registerObject(saver);
    await desktop.requestName('org.freedesktop.ScreenSaver');
    final LinuxAppHost l = LinuxAppHost(
      environment: <String, String>{'HOME': dir.path},
      app: '${dir.path}/app',
      bus: connect,
    );
    await l.keepScreenOn(on: true);
    expect(await desktop.nameHasOwner(saver.by!), isTrue);
    await l.keepScreenOn(on: false);
    // The desktop ends the hold when the connection is gone.
    while (await desktop.nameHasOwner(saver.by!)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });

  test('Flutter registers it', () {
    final AppHostBackend before = AppHostBackend.instance;
    addTearDown(() => AppHostBackend.instance = before);
    LinuxAppHost.registerWith();
    expect(AppHostBackend.instance, isA<LinuxAppHost>());
    WindowsAppHost.registerWith();
    expect(AppHostBackend.instance, isA<WindowsAppHost>());
  });

  test('the real command line', testOn: 'linux || windows', () async {
    final DesktopAppHost host =
        Platform.isWindows ? WindowsAppHost() : LinuxAppHost();
    // ignore: invalid_use_of_protected_member
    expect(host.commandLine(), isNotEmpty);
    expect(await host.takeLink(), isNull);
  });

  test('the real calls hold the screen and let go', testOn: 'windows', () {
    WindowsCalls()
      ..hold(true)
      ..hold(false);
  });

  test('without a folder nobody chose to hold the screen', () async {
    final LinuxAppHost l = LinuxAppHost(
        environment: <String, String>{}, app: '${dir.path}/none/x');
    expect((await l.info()).keepsScreenOn, isFalse);
  });
}
