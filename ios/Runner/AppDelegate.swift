import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// From ios/Flutter/Secrets.xcconfig, through Info.plist. Empty when not set.
  private var mapsKey: String {
    (Bundle.main.object(forInfoDictionaryKey: "GoogleMapsApiKey") as? String ?? "").trimmingCharacters(in: .whitespaces)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if !mapsKey.isEmpty { GMSServices.provideAPIKey(mapsKey) }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The Maps key and the bundle id, for Places calls over HTTP: a key
    // restricted to the app is refused without them.
    FlutterMethodChannel(name: "advo360/maps", binaryMessenger: engineBridge.applicationRegistrar.messenger())
      .setMethodCallHandler { [weak self] call, result in
        guard call.method == "config" else { return result(FlutterMethodNotImplemented) }
        result(["key": self?.mapsKey ?? "", "app": Bundle.main.bundleIdentifier ?? ""])
      }
  }
}
