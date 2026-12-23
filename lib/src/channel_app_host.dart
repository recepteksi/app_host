import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'host_info.dart';

/// Android (Kotlin), iOS and macOS (Swift).
final class ChannelAppHost extends AppHostBackend {
  static const MethodChannel _channel = MethodChannel('app_host');

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  Future<HostInfo> info() async {
    final Map<String, Object?>? m = _supported
        ? await _channel.invokeMapMethod<String, Object?>('info')
        : null;
    if (m == null) return const HostInfo();
    return HostInfo(
      version: m['version'] as String? ?? '',
      id: m['id'] as String? ?? '',
      isTv: m['tv'] == true,
      lowRam: m['lowRam'] == true,
      sleepsAfter: Duration(milliseconds: (m['sleepMs'] as num?)?.toInt() ?? 0),
      keepsScreenOn: m['keepScreenOn'] == true,
    );
  }

  @override
  Future<String?> filesDir() async =>
      _supported ? _channel.invokeMethod<String>('filesDir') : null;

  @override
  Future<bool> isOnline() async =>
      !_supported || (await _channel.invokeMethod<bool>('online') ?? true);

  @override
  Future<void> keepScreenOn({required bool on}) async {
    if (_supported) await _channel.invokeMethod<void>('setKeepScreenOn', on);
  }

  @override
  Future<String?> takeLink() async =>
      _supported ? _channel.invokeMethod<String>('takeLink') : null;

  @override
  Future<bool> openSettings({required bool date}) async =>
      _supported &&
      (await _channel.invokeMethod<bool>(
            'openSettings',
            date ? 'date' : 'all',
          ) ??
          false);

  @override
  Future<bool> openUrl(Uri url) async =>
      _supported &&
      (await _channel.invokeMethod<bool>('openUrl', '$url') ?? false);
}
