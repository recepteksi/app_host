import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

import 'backend.dart';
import 'host_info.dart';

/// A page: the wake lock keeps the screen on, `version.json` tells the version.
final class WebAppHost extends AppHostBackend {
  /// Called by Flutter.
  static void registerWith(Registrar registrar) {
    final WebAppHost host = WebAppHost();
    AppHostBackend.instance = host;
    // The browser lets go of the screen whenever the page is hidden.
    web.document.addEventListener(
      'visibilitychange',
      ((web.Event _) => host._apply()).toJS,
    );
    host._apply();
  }

  static const String _key = 'app_host.keepScreenOn';
  web.WakeLockSentinel? _lock;
  bool _taken = false;

  bool get _keeps {
    try {
      return web.window.localStorage.getItem(_key) == 'true';
    } on Object {
      return false; // A browser that blocks storage.
    }
  }

  void _apply() => unawaited(_hold(_keeps));

  Future<void> _hold(bool on) async {
    try {
      final web.WakeLockSentinel? old = _lock;
      _lock = null;
      if (old != null && !old.released) await old.release().toDart;
      if (!on || web.document.visibilityState != 'visible') return;
      if (!web.window.navigator.has('wakeLock')) return;
      _lock = await web.window.navigator.wakeLock.request('screen').toDart;
    } on Object {
      // Refused: battery saver, or no https. The next return tries again.
    }
  }

  @override
  Future<HostInfo> info() async {
    Map<Object?, Object?> v = const <Object?, Object?>{};
    try {
      final web.Response r = await web.window
          .fetch(
            'version.json'.toJS,
            web.RequestInit(cache: 'no-cache'),
          )
          .toDart;
      if (r.ok) {
        v = jsonDecode((await r.text().toDart).toDart) as Map<Object?, Object?>;
      }
    } on Object {
      // Offline or not there: the version stays empty.
    }
    return HostInfo(
      version: v['version'] as String? ?? '',
      id: v['package_name'] as String? ?? '',
      keepsScreenOn: _keeps,
    );
  }

  @override
  Future<String?> filesDir() async => null;

  @override
  Future<bool> isOnline() async => web.window.navigator.onLine;

  @override
  Future<void> keepScreenOn({required bool on}) async {
    try {
      web.window.localStorage.setItem(_key, '$on');
    } on Object {
      // Not remembered, but done.
    }
    await _hold(on);
  }

  @override
  Future<String?> takeLink() async {
    if (_taken) return null;
    _taken = true;
    return web.window.location.href;
  }

  @override
  Future<bool> openSettings({required bool date}) async => false;

  @override
  Future<bool> openUrl(Uri url) async {
    web.window.open('$url', '_blank', 'noopener');
    return true; // "noopener" hides from the page whether it opened.
  }
}
