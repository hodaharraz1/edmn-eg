import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // PKG-SCREEN-PROTECT-01: iOS cannot block screenshots, so while a sensitive screen is up we
  // (1) cover the app snapshot in the app switcher and (2) report screenshots to Flutter,
  // which shows the owner's warning. Only sensitive screens set `protected`; product, store
  // and cart pages stay shareable and visible in the switcher.
  private var protected = false
  private weak var protectChannel: FlutterMethodChannel?
  private var switcherCover: UIView?
  private var screenshotObserver: NSObjectProtocol?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // The app runs on the UIScene lifecycle (SceneDelegate), where UIKit does not call the app
    // delegate's applicationWillResignActive/DidBecomeActive. Listen for the scene events instead.
    let center = NotificationCenter.default
    center.addObserver(forName: UIScene.willDeactivateNotification, object: nil, queue: .main) { [weak self] _ in
      guard let self, self.protected else { return }
      self.addSwitcherCover()
    }
    center.addObserver(forName: UIScene.didActivateNotification, object: nil, queue: .main) { [weak self] _ in
      self?.removeSwitcherCover()
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // FlutterPluginRegistry has no messenger of its own; take it from a registrar for this channel.
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "EdmnScreenProtect") else { return }
    let channel = FlutterMethodChannel(name: "edmn/screen_protect", binaryMessenger: registrar.messenger())
    protectChannel = channel
    channel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      guard let self else { result(nil); return }
      switch call.method {
      case "secure":
        self.setProtected(true)
        result(nil)
      case "unsecure":
        self.setProtected(false)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setProtected(_ value: Bool) {
    protected = value
    if value && screenshotObserver == nil {
      screenshotObserver = NotificationCenter.default.addObserver(
        forName: UIApplication.userDidTakeScreenshotNotification, object: nil, queue: .main
      ) { [weak self] _ in
        guard let self, self.protected else { return }
        self.protectChannel?.invokeMethod("onScreenshot", arguments: nil)
      }
    } else if !value, let observer = screenshotObserver {
      NotificationCenter.default.removeObserver(observer)
      screenshotObserver = nil
      removeSwitcherCover()
    }
  }

  private func addSwitcherCover() {
    guard switcherCover == nil, let window = (connectedSceneWindow()) else { return }
    let cover = UIView(frame: window.bounds)
    cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    cover.backgroundColor = UIColor(named: "LaunchScreenBackground") ?? .white
    cover.tag = 987_654
    window.addSubview(cover)
    switcherCover = cover
  }

  private func removeSwitcherCover() {
    switcherCover?.removeFromSuperview()
    switcherCover = nil
  }

  private func connectedSceneWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    for scene in scenes where scene.activationState == .foregroundActive {
      return scene.windows.first { $0.isKeyWindow } ?? scene.windows.first
    }
    return scenes.first?.windows.first
  }
}
