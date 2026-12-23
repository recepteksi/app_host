import Cocoa
import FlutterMacOS
import Network

public class AppHostPlugin: NSObject, FlutterPlugin, FlutterAppLifecycleDelegate {
  private static let keepKey = "keepScreenOn"
  private let monitor = NWPathMonitor()
  private var online = true
  private var link: String?
  private var awake: NSObjectProtocol?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "app_host", binaryMessenger: registrar.messenger)
    let plugin = AppHostPlugin()
    registrar.addMethodCallDelegate(plugin, channel: channel)
    registrar.addApplicationDelegate(plugin)
    plugin.watchNetwork()
    plugin.applyKeepScreenOn()
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "filesDir":
      result(filesDir())
    case "info":
      result(info())
    case "online":
      result(online)
    case "setKeepScreenOn":
      UserDefaults.standard.set(call.arguments as? Bool ?? false, forKey: Self.keepKey)
      applyKeepScreenOn()
      result(nil)
    case "takeLink":
      result(link)
      link = nil
    case "openUrl":
      guard let url = (call.arguments as? String).flatMap(URL.init(string:)) else {
        result(false)
        return
      }
      open(url, result)
    case "openSettings":
      let page = call.arguments as? String == "date" ? "com.apple.Date-Time-Settings.extension" : ""
      guard let url = URL(string: "x-apple.systempreferences:" + page) else {
        result(false)
        return
      }
      open(url, result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Application Support: kept, backed up, never shown to the user.
  private func filesDir() -> String? {
    let all = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
    guard let dir = all.first else { return nil }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.path
  }

  /// What was chosen, else `AppHostKeepScreenOn` in Info.plist, else off.
  private var keepScreenOn: Bool {
    UserDefaults.standard.object(forKey: Self.keepKey) as? Bool
      ?? Bundle.main.object(forInfoDictionaryKey: "AppHostKeepScreenOn") as? Bool ?? false
  }

  private func info() -> [String: Any] {
    [
      "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        ?? "",
      "id": Bundle.main.bundleIdentifier ?? "",
      "tv": false,
      "lowRam": false,
      "sleepMs": 0,
      "keepScreenOn": keepScreenOn,
    ]
  }

  private func watchNetwork() {
    monitor.pathUpdateHandler = { [weak self] path in
      let now = path.status == .satisfied
      DispatchQueue.main.async { self?.online = now }
    }
    monitor.start(queue: DispatchQueue(label: "app_host.network"))
  }

  /// Holds off display sleep for as long as the app runs.
  private func applyKeepScreenOn() {
    if keepScreenOn {
      if awake == nil {
        awake = ProcessInfo.processInfo.beginActivity(
          options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Keeps its screen on")
      }
    } else if let a = awake {
      ProcessInfo.processInfo.endActivity(a)
      awake = nil
    }
  }

  private func open(_ url: URL, _ result: @escaping FlutterResult) {
    result(NSWorkspace.shared.open(url))
  }

  /// False: other plugins may want the link too.
  public func handleOpen(_ urls: [URL]) -> Bool {
    link = urls.first?.absoluteString ?? link
    return false
  }
}
