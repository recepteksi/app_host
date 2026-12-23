import 'package:material_ui/material_ui.dart';
import 'package:app_host/app_host.dart';

void main() => runApp(const MaterialApp(home: DevicePage()));

/// What the app knows about its device, and the switch for the screen.
class DevicePage extends StatefulWidget {
  /// The only screen.
  const DevicePage({super.key});

  @override
  State<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends State<DevicePage> {
  HostInfo _info = const HostInfo();
  bool _online = true;
  String? _folder;
  String? _link;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    final HostInfo info = await AppHost.info();
    final bool online = await AppHost.isOnline();
    final String? folder = await AppHost.filesDir(); // null on the web
    final String? link = await AppHost.takeLink(); // given once
    if (!mounted) return;
    setState(() {
      _info = info;
      _online = online;
      _folder = folder;
      _link = link ?? _link;
    });
  }

  Future<void> _keepOn(bool on) async {
    await AppHost.keepScreenOn(on: on);
    await _look();
  }

  Future<void> _settings() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (await AppHost.openSettings()) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('There are no settings to open here')),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('app_host')),
    body: ListView(
      children: <Widget>[
        ListTile(
          title: Text('${_info.id} ${_info.version}'),
          subtitle: Text(_info.isTv ? 'On a television' : 'Not a television'),
        ),
        ListTile(
          title: Text(_online ? 'Online' : 'Offline'),
          subtitle: const Text('Tap to look again'),
          onTap: _look,
        ),
        SwitchListTile(
          title: const Text('Keep the screen on'),
          subtitle: const Text('Remembered for the next start'),
          value: _info.keepsScreenOn,
          onChanged: _keepOn,
        ),
        ListTile(
          title: const Text('Folder for files'),
          subtitle: Text(_folder ?? 'None here'),
        ),
        ListTile(
          title: const Text('Opened by the link'),
          subtitle: Text(_link ?? 'None'),
        ),
        ListTile(title: const Text('System settings'), onTap: _settings),
        ListTile(
          title: const Text('Open a web page'),
          onTap: () => AppHost.openUrl(Uri.parse('https://flutter.dev')),
        ),
      ],
    ),
  );
}
