import Cocoa
import FlutterMacOS
import Network

public class AppHostPlugin: NSObject, FlutterPlugin, FlutterAppLifecycleDelegate {
  private static let keepKey = "keepScreenOn"
  private let monitor = NWPathMonitor()
  private var online = true
  private var link: String?

  // The system's own; replaced in tests.
  var infoPlist: (String) -> Any? = Bundle.main.object(forInfoDictionaryKey:)
  var folder: () throws -> URL = {
    try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
  }
  var opens: (URL) -> Bool = NSWorkspace.shared.open(_:)
  private(set) var awake: NSObjectProtocol?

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
      result(opens(url))
    case "openSettings":
      let page = call.arguments as? String == "date" ? "com.apple.Date-Time-Settings.extension" : ""
      result(opens(URL(string: "x-apple.systempreferences:" + page)!))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Application Support: kept, backed up, never shown to the user.
  private func filesDir() -> String? {
    do {
      return try folder().path
    } catch {
      NSLog("app_host: no folder for files: \(error)")
      return nil
    }
  }

  /// What was chosen, else `AppHostKeepScreenOn` in Info.plist, else off.
  private var keepScreenOn: Bool {
    UserDefaults.standard.object(forKey: Self.keepKey) as? Bool
      ?? infoPlist("AppHostKeepScreenOn") as? Bool ?? false
  }

  private func info() -> [String: Any] {
    [
      "version": infoPlist("CFBundleShortVersionString") as? String ?? "",
      "id": infoPlist("CFBundleIdentifier") as? String ?? "",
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

  /// False: other plugins may want the link too.
  public func handleOpen(_ urls: [URL]) -> Bool {
    link = urls.first?.absoluteString ?? link
    return false
  }
}
