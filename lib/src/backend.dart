import 'channel_app_host.dart';
import 'host_info.dart';

/// What a platform implements; `AppHost` documents the methods. Android, iOS
/// and macOS answer over a channel, the others in Dart.
abstract class AppHostBackend {
  /// The one in use; Flutter registers the right one at start.
  static AppHostBackend instance = ChannelAppHost();

  /// See `AppHost.info`.
  Future<HostInfo> info();

  /// See `AppHost.filesDir`.
  Future<String?> filesDir();

  /// See `AppHost.isOnline`.
  Future<bool> isOnline();

  /// See `AppHost.keepScreenOn`.
  Future<void> keepScreenOn({required bool on});

  /// See `AppHost.takeLink`.
  Future<String?> takeLink();

  /// See `AppHost.openSettings`.
  Future<bool> openSettings({required bool date});

  /// See `AppHost.openUrl`.
  Future<bool> openUrl(Uri url);
}
