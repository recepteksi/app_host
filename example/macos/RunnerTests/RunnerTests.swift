import Cocoa
import FlutterMacOS
import Testing

@testable import app_host

@MainActor @Suite(.serialized)
final class RunnerTests {
  let plugin = AppHostPlugin()

  deinit { UserDefaults.standard.removeObject(forKey: "keepScreenOn") }

  func ask(_ method: String, _ arguments: Any? = nil) -> Any? {
    var answer: Any?
    plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) { answer = $0 }
    return answer
  }

  @Test func tellsAboutTheAppAndTheDevice() {
    let info = ask("info") as? [String: Any]
    #expect(info?["id"] as? String == Bundle.main.bundleIdentifier)
    #expect((info?["version"] as? String)?.isEmpty == false)
    #expect(info?["tv"] as? Bool == false)
    #expect(info?["lowRam"] as? Bool == false)
    #expect(ask("online") as? Bool == true)
    #expect(ask("sing") as? NSObject == FlutterMethodNotImplemented)
  }

  @Test func whatNobodyChoseComesFromInfoPlist() {
    #expect(ask("setKeepScreenOn") == nil)  // No answer is a no.
    #expect((ask("info") as? [String: Any])?["keepScreenOn"] as? Bool == false)
    UserDefaults.standard.removeObject(forKey: "keepScreenOn")
    plugin.infoPlist = { $0 == "AppHostKeepScreenOn" ? true : nil }
    #expect((ask("info") as? [String: Any])?["keepScreenOn"] as? Bool == true)
    plugin.infoPlist = { _ in nil }
    let info = ask("info") as? [String: Any]
    #expect(info?["keepScreenOn"] as? Bool == false)
    #expect(info?["version"] as? String == "")
    #expect(info?["id"] as? String == "")
  }

  @Test func theFolderForFilesIsThere() throws {
    let dir = try #require(ask("filesDir") as? String)
    #expect(FileManager.default.fileExists(atPath: dir))
    plugin.folder = { throw CocoaError(.fileWriteOutOfSpace) }
    #expect(ask("filesDir") == nil)
  }

  @Test func holdsTheScreenOnlyWhileChosen() {
    #expect(ask("setKeepScreenOn", true) == nil)
    #expect(plugin.awake != nil)
    #expect((ask("info") as? [String: Any])?["keepScreenOn"] as? Bool == true)
    #expect(ask("setKeepScreenOn", true) == nil)
    #expect(ask("setKeepScreenOn", false) == nil)
    #expect(plugin.awake == nil)
    #expect((ask("info") as? [String: Any])?["keepScreenOn"] as? Bool == false)
  }

  @Test func opensLinksAndTheSettings() {
    var opened: [String] = []
    plugin.opens = {
      opened.append($0.absoluteString)
      return true
    }
    #expect(ask("openUrl", "https://example.com") as? Bool == true)
    #expect(ask("openUrl", "") as? Bool == false)
    #expect(ask("openSettings", "date") as? Bool == true)
    #expect(ask("openSettings") as? Bool == true)
    #expect(
      opened == [
        "https://example.com",
        "x-apple.systempreferences:com.apple.Date-Time-Settings.extension",
        "x-apple.systempreferences:",
      ])
  }

  @Test func aLinkIsTakenOnce() {
    #expect(plugin.handleOpen([URL(string: "board://pair/1")!]) == false)
    #expect(plugin.handleOpen([]) == false)
    #expect(ask("takeLink") as? String == "board://pair/1")
    #expect(ask("takeLink") == nil)
  }

  /// The computer that runs this has a network; the first answer of the system says so.
  @Test func theSystemIsAskedWhetherThereIsANetwork() async throws {
    plugin.watchNetwork()
    try await Task.sleep(nanoseconds: 1_000_000_000)
    #expect(ask("online") as? Bool == true)
  }
}
