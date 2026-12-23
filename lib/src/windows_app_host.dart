import 'dart:async';
import 'dart:ffi';

import 'backend.dart';
import 'desktop_app_host.dart';

typedef _StateC = Uint32 Function(Uint32);
typedef _StateDart = int Function(int);
typedef _LineC = Pointer<Uint16> Function();

/// The Win32 calls; replaced in tests.
class WindowsCalls {
  late final DynamicLibrary _kernel = DynamicLibrary.open('kernel32.dll');

  static const int _continuous = 0x80000000; // ES_CONTINUOUS
  static const int _system = 0x00000001; // ES_SYSTEM_REQUIRED
  static const int _display = 0x00000002; // ES_DISPLAY_REQUIRED

  /// Keeps the display on until told otherwise, or until the app ends.
  void hold(bool on) =>
      _kernel.lookupFunction<_StateC, _StateDart>('SetThreadExecutionState')(
        on ? _continuous | _system | _display : _continuous,
      );

  /// How the app was started.
  String commandLine() {
    final Pointer<Uint16> p = _kernel.lookupFunction<_LineC, _LineC>(
      'GetCommandLineW',
    )();
    final List<int> units = <int>[];
    for (int i = 0; (p + i).value != 0; i++) {
      units.add((p + i).value);
    }
    return String.fromCharCodes(units);
  }
}

/// Windows.
final class WindowsAppHost extends DesktopAppHost {
  /// The arguments are for tests.
  WindowsAppHost({
    super.run,
    super.environment,
    super.app,
    super.networks,
    WindowsCalls? calls,
  }) : _calls = calls ?? WindowsCalls();

  /// Called by Flutter.
  static void registerWith() {
    final WindowsAppHost host = WindowsAppHost();
    AppHostBackend.instance = host;
    unawaited(host.applyChoice());
  }

  final WindowsCalls _calls;

  @override
  String get dataHome => env['APPDATA'] ?? '';

  @override
  String commandLine() => _calls.commandLine();

  @override
  Future<void> holdScreen(bool on) async => _calls.hold(on);

  @override
  List<List<String>> settings({required bool date}) => <List<String>>[
        _open(date ? 'ms-settings:dateandtime' : 'ms-settings:'),
      ];

  @override
  List<String> opener(Uri url) => _open('$url');

  // Not `start`: its shell would read a "&" in the address as a command.
  static List<String> _open(String what) => <String>[
        'rundll32',
        'url.dll,FileProtocolHandler',
        what,
      ];
}
