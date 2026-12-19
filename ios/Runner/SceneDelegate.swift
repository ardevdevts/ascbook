import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var importChannel: FlutterMethodChannel?
  private var pendingImports: [String] = []

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    setUpImportChannel()
    for context in connectionOptions.urlContexts {
      receiveImport(context.url)
    }
  }

  override func scene(
    _ scene: UIScene,
    openURLContexts URLContexts: Set<UIOpenURLContext>
  ) {
    super.scene(scene, openURLContexts: URLContexts)
    for context in URLContexts {
      receiveImport(context.url)
    }
  }

  private func setUpImportChannel() {
    guard importChannel == nil,
      let controller = window?.rootViewController as? FlutterViewController
    else { return }
    let channel = FlutterMethodChannel(
      name: "ascbook/import",
      binaryMessenger: controller.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "takePendingFiles" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let files = self?.pendingImports ?? []
      self?.pendingImports = []
      result(files)
    }
    importChannel = channel
  }

  private func receiveImport(_ url: URL) {
    guard url.isFileURL else { return }
    let scoped = url.startAccessingSecurityScopedResource()
    defer {
      if scoped { url.stopAccessingSecurityScopedResource() }
    }
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("imports", isDirectory: true)
    try? FileManager.default.createDirectory(
      at: dir,
      withIntermediateDirectories: true
    )
    let target = dir.appendingPathComponent(
      "\(UUID().uuidString)-\(url.lastPathComponent)"
    )
    do {
      try FileManager.default.copyItem(at: url, to: target)
    } catch {
      return
    }
    if let channel = importChannel {
      channel.invokeMethod("openFiles", arguments: [target.path])
    } else {
      pendingImports.append(target.path)
    }
  }
}
