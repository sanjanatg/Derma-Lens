import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    excludeSavedScanImagesFromBackup()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func excludeSavedScanImagesFromBackup() {
    guard let documents = FileManager.default.urls(
      for: .documentDirectory,
      in: .userDomainMask
    ).first else { return }

    let scanDirectory = documents.appendingPathComponent("saved_scans", isDirectory: true)
    do {
      try FileManager.default.createDirectory(
        at: scanDirectory,
        withIntermediateDirectories: true
      )
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      var mutableDirectory = scanDirectory
      try mutableDirectory.setResourceValues(values)
    } catch {
      NSLog("Could not exclude saved scans from backup: %@", error.localizedDescription)
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
