import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    observeSceneActivation()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // MOBILE-REL-01: best-effort jailbreak signal for the staff app warning (MASVS-RESILIENCE).
    // window?.rootViewController is nil under the UIScene lifecycle; FlutterPluginRegistry has no
    // messenger of its own, so take it from a registrar for this channel.
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "EdmnDeviceIntegrity") else { return }
    let channel = FlutterMethodChannel(name: "edmn/device_integrity", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "isCompromised": result(JailbreakCheck.isJailbroken())
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  // PKG-SCREEN-PROTECT-01: iOS parity with the Android staff app (SEC-127 FLAG_SECURE): cover the
  // app snapshot in the app switcher so ID photos, TOTP secrets and financial queues stay private.
  private var switcherCover: UIView?

  // The app runs on the UIScene lifecycle (SceneDelegate), where UIKit does not call the app
  // delegate's applicationWillResignActive/DidBecomeActive, so the cover follows the scene events.
  private func observeSceneActivation() {
    let center = NotificationCenter.default
    center.addObserver(forName: UIScene.willDeactivateNotification, object: nil, queue: .main) { [weak self] note in
      guard let self, self.switcherCover == nil, let scene = note.object as? UIWindowScene,
            let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first else { return }
      let cover = UIView(frame: window.bounds)
      cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      cover.backgroundColor = .white
      window.addSubview(cover)
      self.switcherCover = cover
    }
    center.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main) { [weak self] _ in
      self?.switcherCover?.removeFromSuperview()
      self?.switcherCover = nil
    }
  }
}

/// Best-effort jailbreak heuristics — a WARNING signal, not a gate. The server remains the enforcer.
enum JailbreakCheck {
  static func isJailbroken() -> Bool {
    let paths = [
      "/Applications/Cydia.app", "/Applications/Sileo.app", "/private/var/lib/apt/",
      "/usr/sbin/sshd", "/bin/bash", "/etc/apt", "/Library/MobileSubstrate/MobileSubstrate.dylib",
    ]
    for path in paths where FileManager.default.fileExists(atPath: path) { return true }
    // A sandboxed app cannot write outside its container; success means the sandbox is broken.
    let probe = "/private/jb_probe_\(UUID().uuidString)"
    if (try? "jb".write(toFile: probe, atomically: true, encoding: .utf8)) != nil {
      try? FileManager.default.removeItem(atPath: probe)
      return true
    }
    if let url = URL(string: "cydia://package/com.example"), UIApplication.shared.canOpenURL(url) { return true }
    return false
  }
}
