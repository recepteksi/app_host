import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'backend.dart';
import 'host_info.dart';

/// Starts a program; replaced in tests.
typedef Run = Future<ProcessResult> Function(String program, List<String> args);

/// Windows and Linux, in Dart: Flutter puts a `version.json` beside every
/// desktop app, and the choice about the screen is a small file in its folder.
abstract class DesktopAppHost extends AppHostBackend {
  /// The arguments are for tests.
  DesktopAppHost({Run? run, Map<String, String>? environment, String? app})
      : _run = run ?? Process.run,
        env = environment ?? Platform.environment,
        _app = app ?? File(Platform.resolvedExecutable).parent.path;

  static final RegExp _link = RegExp(r'[A-Za-z][A-Za-z0-9+.\-]+://[^\s"\x00]+');

  final Run _run;

  /// The environment variables.
  @protected
  final Map<String, String> env;
  final String _app;
  bool _taken = false;

  /// Where apps keep their data.
  @protected
  String get dataHome;

  /// The command line the app was started with.
  @protected
  String commandLine();

  /// Holds the display on, or lets go.
  @protected
  Future<void> holdScreen(bool on);

  /// The commands for the settings; the first that works is used.
  @protected
  List<List<String>> settings({required bool date});

  /// The command that opens a link.
  @protected
  List<String> opener(Uri url);

  /// Called at start: the remembered choice.
  Future<void> applyChoice() async {
    try {
      if (await _keeps()) await holdScreen(true);
    } on Object catch (e) {
      debugPrint('app_host: $e');
    }
  }

  Future<Map<String, Object?>> _version() async {
    final File f = File('$_app/data/flutter_assets/version.json');
    if (!f.existsSync()) return const <String, Object?>{};
    return (jsonDecode(await f.readAsString()) as Map<Object?, Object?>)
        .cast<String, Object?>();
  }

  @override
  Future<HostInfo> info() async {
    final Map<String, Object?> v = await _version();
    return HostInfo(
      version: v['version'] as String? ?? '',
      id: v['package_name'] as String? ?? '',
      keepsScreenOn: await _keeps(),
    );
  }

  @override
  Future<String?> filesDir() async {
    final Object? name = (await _version())['package_name'];
    if (name is! String || name.isEmpty || dataHome.isEmpty) return null;
    return (await Directory('$dataHome/$name').create(recursive: true)).path;
  }

  Future<File?> _choice() async {
    final String? dir = await filesDir();
    return dir == null ? null : File('$dir/app_host_keep_screen_on');
  }

  Future<bool> _keeps() async => (await _choice())?.existsSync() ?? false;

  @override
  Future<void> keepScreenOn({required bool on}) async {
    final File? f = await _choice();
    if (on) {
      await f?.create();
    } else if (f != null && f.existsSync()) {
      await f.delete();
    }
    await holdScreen(on);
  }

  @override
  Future<bool> isOnline() async {
    try {
      return (await NetworkInterface.list()).isNotEmpty;
    } on SocketException {
      return true;
    }
  }

  @override
  Future<String?> takeLink() async {
    if (_taken) return null;
    _taken = true;
    return _link.firstMatch(commandLine())?.group(0);
  }

  @override
  Future<bool> openSettings({required bool date}) async {
    for (final List<String> c in settings(date: date)) {
      if (await _start(c)) return true;
    }
    return false;
  }

  @override
  Future<bool> openUrl(Uri url) => _start(opener(url));

  Future<bool> _start(List<String> c) async {
    try {
      return (await _run(c.first, c.sublist(1))).exitCode == 0;
    } on ProcessException {
      return false;
    }
  }
}
