import Flutter
import GoogleMaps
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Field Pulse maps. The key comes from Info.plist (GMSApiKey), which reads
    // the gitignored MapsKey.xcconfig; without one the Dart side shows a
    // placeholder instead of a map.
    let mapsKey = (Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String) ?? ""
    if !mapsKey.isEmpty {
      GMSServices.provideAPIKey(mapsKey)
    }
    // Lets the "Still checked in" local notification show while the app is
    // open.
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    }
    GeneratedPluginRegistrant.register(with: self)
    // Tells Dart whether a Maps key was built in; without one the map
    // widgets must not be created (the SDK would abort).
    if let controller = window?.rootViewController as? FlutterViewController {
      FlutterMethodChannel(name: "clozr/maps", binaryMessenger: controller.binaryMessenger)
        .setMethodCallHandler { call, result in
          if call.method == "hasKey" {
            result(!mapsKey.isEmpty)
          } else {
            result(FlutterMethodNotImplemented)
          }
        }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
