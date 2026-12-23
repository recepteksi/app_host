import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

import 'backend.dart';
import 'desktop_app_host.dart';

/// Linux. The screen is held through `org.freedesktop.ScreenSaver`, which
/// GNOME, KDE, Cinnamon and Xfce answer; it ends with the app.
final class LinuxAppHost extends DesktopAppHost {
  /// The arguments are for tests.
  LinuxAppHost({
    super.run,
    super.environment,
    super.app,
    super.networks,
    DBusClient Function()? bus,
  }) : _bus = bus ?? DBusClient.session;

  /// Called by Flutter.
  static void registerWith() {
    final LinuxAppHost host = LinuxAppHost();
    AppHostBackend.instance = host;
    unawaited(host.applyChoice());
  }

  final DBusClient Function() _bus;
  DBusClient? _held;

  @override
  String get dataHome {
    final String set = env['XDG_DATA_HOME'] ?? '';
    if (set.isNotEmpty) return set;
    final String home = env['HOME'] ?? '';
    return home.isEmpty ? '' : '$home/.local/share';
  }

  @override
  String commandLine() =>
      File('/proc/self/cmdline').readAsStringSync().replaceAll('\x00', ' ');

  @override
  Future<void> holdScreen(bool on) async {
    await _held?.close(); // Lets go: the desktop watches the connection.
    _held = null;
    if (!on) return;
    final DBusClient bus = _held = _bus();
    try {
      await bus.callMethod(
        destination: 'org.freedesktop.ScreenSaver',
        path: DBusObjectPath('/org/freedesktop/ScreenSaver'),
        interface: 'org.freedesktop.ScreenSaver',
        name: 'Inhibit',
        values: const <DBusValue>[
          DBusString('app_host'),
          DBusString('Keeps its screen on'),
        ],
        replySignature: DBusSignature('u'),
      );
    } on Exception catch (e) {
      debugPrint('app_host: this desktop cannot hold its screen on: $e');
    }
  }

  @override
  List<List<String>> settings({required bool date}) => <List<String>>[
        <String>['gnome-control-center', if (date) 'datetime'],
        if (date) <String>['kcmshell6', 'kcm_clock'],
        <String>['systemsettings'],
        <String>['xfce4-settings-manager'],
      ];

  @override
  List<String> opener(Uri url) => <String>['xdg-open', '$url'];
}
