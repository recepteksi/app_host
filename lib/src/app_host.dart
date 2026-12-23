import 'backend.dart';
import 'host_info.dart';

/// Asks the system the app runs on. What a platform does not have is answered
/// quietly: null, false or an empty [HostInfo].
abstract final class AppHost {
  static AppHostBackend get _b => AppHostBackend.instance;

  /// Facts about the app and the device.
  static Future<HostInfo> info() => _b.info();

  /// The app's private folder, created when missing. Null on the web.
  static Future<String?> filesDir() => _b.filesDir();

  /// Whether there is a network; true when it cannot be told.
  static Future<bool> isOnline() => _b.isOnline();

  /// Keeps the screen from dimming and sleeping while the app is used. The
  /// choice is remembered and applied again at the next start.
  static Future<void> keepScreenOn({required bool on}) =>
      _b.keepScreenOn(on: on);

  /// The link that opened the app, or came while it ran; given once.
  static Future<String?> takeLink() => _b.takeLink();

  /// Opens the system settings (on iOS the app's page in them), or their page
  /// for date and time; true when it opened. Never on the web.
  static Future<bool> openSettings({bool date = false}) =>
      _b.openSettings(date: date);

  /// Opens [url] outside the app; true when something took it.
  static Future<bool> openUrl(Uri url) => _b.openUrl(url);
}
