import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let result = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "ascbook/power",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { call, methodResult in
        guard call.method == "setKeepAwake" else {
          methodResult(FlutterMethodNotImplemented)
          return
        }
        guard let enabled = call.arguments as? Bool else {
          methodResult(FlutterError(code: "bad_args", message: "Expected a boolean.", details: nil))
          return
        }
        UIApplication.shared.isIdleTimerDisabled = enabled
        methodResult(nil)
      }
    }
    return result
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
