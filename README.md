# app_host

What a Flutter app asks the device it runs on, in one small plugin: version, television or not, a
folder for files, online or not, keep the screen on, links and system settings.

## Install
```sh
flutter pub add app_host
```
```dart
import 'package:app_host/app_host.dart';
```

## Quick start
```dart
final info = await AppHost.info();   // version, id, isTv, lowRam, sleepsAfter, keepsScreenOn
await AppHost.keepScreenOn(on: true); // remembered over restarts
final dir = await AppHost.filesDir();
final link = await AppHost.takeLink(); // the link that opened the app, once
if (!await AppHost.isOnline()) showNotice();
```

Nothing has to be set up for this. No call fails because a platform lacks something: the answer is
then `null`, `false` or empty, so you need no platform checks.

## Platforms
| | Android | iOS | macOS | Windows | Linux | Web |
|---|---|---|---|---|---|---|
| `info`: version, id | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `info`: `isTv`, `lowRam`, `sleepsAfter` | ✓ | false, zero | ← | ← | ← | ← |
| `isOnline`, `openUrl` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `keepScreenOn` | ✓ | ✓ | ✓ | ✓ | GNOME, KDE, Cinnamon, Xfce | ✓ (https) |
| `filesDir` | ✓ | ✓ | ✓ | ✓ | ✓ | null |
| `takeLink` | ✓ | ✓ | ✓ | at start | at start | the page's address |
| `openSettings` | ✓ | the app's page | ✓ | ✓ | GNOME, KDE, Xfce | – |

On Windows and Linux a link that comes while the app runs starts it a second time; that is for the
app's own runner to prevent.

Each of these also has a well-known package of its own (`path_provider`, `connectivity_plus`,
`package_info_plus`, `wakelock_plus`, `app_links`, `url_launcher`). Take those when you need one of
them in depth.

## Screen on from the first start
- Android, in `<application>`: `true`, or `tv` for televisions only
  ```xml
  <meta-data android:name="dev.recepteksi.app_host.KEEP_SCREEN_ON" android:value="tv" />
  <!-- Moving an app over: the "file/key" of its old boolean setting. -->
  <meta-data android:name="dev.recepteksi.app_host.KEEP_SCREEN_ON.IMPORT" android:value="my_prefs/keepScreenOn" />
  ```
- iOS and macOS, in `Info.plist`: `AppHostKeepScreenOn` = `YES`.

## Links
Declare the scheme yourself: an `intent-filter` on Android, `CFBundleURLTypes` on Apple. Android 11
and later also need a `<queries>` entry for what `openUrl` should open.

## Tested
Android 14 and 16 on TV emulators, and unit tests on Android 7, 11, 14 and 15; macOS and web by running. iOS
builds. Windows and Linux only with stand-ins for the system, not yet on real machines.

## Example
[`example/`](example) is a small app to run and copy from.

## Licence
MIT
