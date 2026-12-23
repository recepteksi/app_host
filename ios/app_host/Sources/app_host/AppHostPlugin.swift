import Flutter
import Network
import UIKit

public class AppHostPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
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
  var opens: (URL, @escaping (Bool) -> Void) -> Void = { url, done in
    UIApplication.shared.open(url, completionHandler: done)
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "app_host", binaryMessenger: registrar.messenger())
    let plugin = AppHostPlugin()
    registrar.addMethodCallDelegate(plugin, channel: channel)
    // Links come to the scene, or to the application in apps without scenes.
    registrar.addSceneDelegate(plugin)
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
      opens(url) { result($0) }
    case "openSettings":
      opens(URL(string: UIApplication.openSettingsURLString)!) { result($0) }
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

  private func applyKeepScreenOn() {
    let on = keepScreenOn
    DispatchQueue.main.async { UIApplication.shared.isIdleTimerDisabled = on }
  }

  // False everywhere below: other plugins may want the link too.

  public func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    link = connectionOptions?.urlContexts.first?.url.absoluteString ?? link
    return false
  }

  public func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    link = URLContexts.first?.url.absoluteString ?? link
    return false
  }

  public func application(
    _ application: UIApplication, open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    link = url.absoluteString
    return false
  }
}
