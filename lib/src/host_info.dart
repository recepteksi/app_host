/// Facts about the app and its device, from [AppHost.info].
final class HostInfo {
  /// Normally made by [AppHost.info].
  const HostInfo({
    this.version = '',
    this.id = '',
    this.isTv = false,
    this.lowRam = false,
    this.sleepsAfter = Duration.zero,
    this.keepsScreenOn = false,
  });

  /// The version people see, "1.4.0".
  final String version;

  /// The package name or bundle id.
  final String id;

  /// A television, not a phone, tablet or computer.
  final bool isTv;

  /// An Android device with little memory (under 2 GB): keep caches small.
  final bool lowRam;

  /// The Android TV setting that switches a TV off when its remote is not
  /// used, **even while an app keeps the screen on**; zero without one.
  final Duration sleepsAfter;

  /// See [AppHost.keepScreenOn].
  final bool keepsScreenOn;
}
