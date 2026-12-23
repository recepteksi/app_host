import UIKit
import Flutter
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

  @Test func holdsTheScreenOnlyWhileChosen() async {
    for on in [true, false] {
      #expect(ask("setKeepScreenOn", on) == nil)
      await withCheckedContinuation { c in DispatchQueue.main.async { c.resume() } }
      #expect(UIApplication.shared.isIdleTimerDisabled == on)
      #expect((ask("info") as? [String: Any])?["keepScreenOn"] as? Bool == on)
    }
  }

  @Test func opensLinksAndTheSettings() {
    var opened: [String] = []
    plugin.opens = { url, done in
      opened.append(url.absoluteString)
      done(true)
    }
    #expect(ask("openUrl", "https://example.com") as? Bool == true)
    #expect(ask("openUrl", "") as? Bool == false)
    #expect(ask("openSettings") as? Bool == true)
    #expect(opened == ["https://example.com", UIApplication.openSettingsURLString])
  }

  @Test func theSystemRefusesALinkNoAppKnows() async {
    let opened = await withCheckedContinuation { c in
      plugin.handle(
        FlutterMethodCall(methodName: "openUrl", arguments: "no-such-app-anywhere://x")
      ) { c.resume(returning: $0 as? Bool) }
    }
    #expect(opened == false)
  }

  @Test func aLinkIsTakenOnce() throws {
    let link = URL(string: "board://pair/1")!
    #expect(plugin.application(UIApplication.shared, open: link) == false)
    // Coming without a link must not lose the one that waits.
    let scene = try #require(UIApplication.shared.connectedScenes.first)
    #expect(plugin.scene(scene, openURLContexts: []) == false)
    #expect(plugin.scene(scene, willConnectTo: scene.session, options: nil) == false)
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
