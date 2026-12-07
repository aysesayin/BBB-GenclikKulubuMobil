import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = self.registrar(forPlugin: "KeepAwakePlugin") {
      KeepAwakePlugin.register(with: registrar)
    }
    if let registrar = self.registrar(forPlugin: "SecureScreenPlugin") {
      SecureScreenPlugin.register(with: registrar)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

/// Kod / QR gösterilirken ekranın kararıp kilitlenmesini engeller (Dart: KeepAwake.channel).
/// Ekrandan çıkınca Dart tarafı kapatır.
final class KeepAwakePlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "genclik/keep_awake", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(KeepAwakePlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "set", let on = call.arguments as? Bool else {
      result(FlutterMethodNotImplemented)
      return
    }
    UIApplication.shared.isIdleTimerDisabled = on
    result(nil)
  }
}

/// Kart bilgisi girilirken (Dart: SecureScreen.channel) uygulama arka plana geçerken (son uygulamalar önizlemesi) ve
/// ekran kaydedilirken içerik düz bir örtüyle gizlenir. iOS ekran görüntüsünü engellemeye izin vermez.
final class SecureScreenPlugin: NSObject, FlutterPlugin {
  private var enabled = false
  private var cover: UIView?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "genclik/secure_screen", binaryMessenger: registrar.messenger())
    let instance = SecureScreenPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    let center = NotificationCenter.default
    center.addObserver(
      instance, selector: #selector(willResignActive), name: UIApplication.willResignActiveNotification, object: nil)
    center.addObserver(
      instance, selector: #selector(didBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    center.addObserver(
      instance, selector: #selector(captureChanged), name: UIScreen.capturedDidChangeNotification, object: nil)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "set", let on = call.arguments as? Bool else {
      result(FlutterMethodNotImplemented)
      return
    }
    enabled = on
    if on {
      captureChanged()
    } else {
      hideCover()
    }
    result(nil)
  }

  @objc private func willResignActive() {
    if enabled { showCover() }
  }

  @objc private func didBecomeActive() {
    if !(enabled && UIScreen.main.isCaptured) { hideCover() }
  }

  @objc private func captureChanged() {
    guard enabled else { return }
    if UIScreen.main.isCaptured {
      showCover()
    } else if UIApplication.shared.applicationState == .active {
      hideCover()
    }
  }

  private func showCover() {
    guard cover == nil, let window = UIApplication.shared.delegate?.window ?? nil else { return }
    let view = UIView(frame: window.bounds)
    view.backgroundColor = .systemBackground
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(view)
    cover = view
  }

  private func hideCover() {
    cover?.removeFromSuperview()
    cover = nil
  }
}
