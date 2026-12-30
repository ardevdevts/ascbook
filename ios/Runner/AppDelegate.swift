import AVFoundation
import Flutter
import MediaPlayer
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var savedScreenBrightness: CGFloat?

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
      channel.setMethodCallHandler { [weak self] call, methodResult in
        switch call.method {
        case "setKeepAwake":
          guard let enabled = call.arguments as? Bool else {
            methodResult(FlutterError(code: "bad_args", message: "Expected a boolean.", details: nil))
            return
          }
          UIApplication.shared.isIdleTimerDisabled = enabled
          methodResult(nil)
        case "getScreenBrightness":
          methodResult(Double(UIScreen.main.brightness))
        case "setScreenBrightness":
          guard let self else {
            methodResult(nil)
            return
          }
          let value = call.arguments as? Double
          if let value {
            if self.savedScreenBrightness == nil {
              self.savedScreenBrightness = UIScreen.main.brightness
            }
            UIScreen.main.brightness = CGFloat(min(max(value, 0.01), 1.0))
          } else if let saved = self.savedScreenBrightness {
            UIScreen.main.brightness = saved
            self.savedScreenBrightness = nil
          }
          methodResult(nil)
        case "getMediaVolume":
          methodResult(Double(AVAudioSession.sharedInstance().outputVolume))
        case "setMediaVolume":
          guard let value = call.arguments as? Double else {
            methodResult(FlutterError(code: "bad_args", message: "Expected a number.", details: nil))
            return
          }
          let applied = Self.setSystemVolume(Float(min(max(value, 0.0), 1.0)))
          if applied {
            methodResult(nil)
          } else {
            methodResult(FlutterError(code: "audio_failed", message: "Volume control unavailable.", details: nil))
          }
        default:
          methodResult(FlutterMethodNotImplemented)
        }
      }
    }
    return result
  }

  private static func setSystemVolume(_ value: Float) -> Bool {
    let volumeView = MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 1, height: 1))
    guard let window = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .flatMap({ $0.windows })
      .first(where: { $0.isKeyWindow }) else {
      return false
    }
    window.addSubview(volumeView)
    volumeView.layoutIfNeeded()
    defer { volumeView.removeFromSuperview() }
    guard let slider = findVolumeSlider(in: volumeView) else { return false }
    slider.value = value
    slider.sendActions(for: .touchUpInside)
    return true
  }

  private static func findVolumeSlider(in view: UIView) -> UISlider? {
    if let slider = view as? UISlider { return slider }
    for subview in view.subviews {
      if let found = findVolumeSlider(in: subview) { return found }
    }
    return nil
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
