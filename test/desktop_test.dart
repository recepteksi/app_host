@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:app_host/src/desktop_app_host.dart';
import 'package:app_host/src/host_info.dart';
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
}
