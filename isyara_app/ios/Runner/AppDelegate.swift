import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var screenTimer: Timer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let screenChannel = FlutterMethodChannel(
      name: "isyara/screen",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    screenChannel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      DispatchQueue.main.async {
        switch call.method {
        case "keepScreenOn":
          let args = call.arguments as? [String: Any]
          let timeoutMs = (args?["timeoutMs"] as? NSNumber)?.doubleValue ?? (30.0 * 60.0 * 1000.0)
          self?.screenTimer?.invalidate()
          UIApplication.shared.isIdleTimerDisabled = true
          if timeoutMs > 0 {
            self?.screenTimer = Timer.scheduledTimer(
              withTimeInterval: timeoutMs / 1000.0,
              repeats: false
            ) { _ in
              UIApplication.shared.isIdleTimerDisabled = false
            }
          }
          result(true)
        case "releaseScreenOn":
          self?.screenTimer?.invalidate()
          self?.screenTimer = nil
          UIApplication.shared.isIdleTimerDisabled = false
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
