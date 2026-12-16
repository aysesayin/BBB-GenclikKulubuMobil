import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // UIScene yaşam döngüsü: eklentiler motor hazır olunca kaydedilir.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let registry = engineBridge.pluginRegistry
    GeneratedPluginRegistrant.register(with: registry)
    if let registrar = registry.registrar(forPlugin: "KeepAwakePlugin") {
      KeepAwakePlugin.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "SecureScreenPlugin") {
      SecureScreenPlugin.register(with: registrar)
    }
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
/// Örtü yalnız görüntüyü gizler: dokunuşlar alttaki Flutter görünümüne geçer (geri düğmesi / kaydırarak geri çalışır)
/// ve kayıt sürerken ortasında nedeni yazar (`reason`, Dart uygulamanın dilinde gönderir).
final class SecureScreenPlugin: NSObject, FlutterPlugin {
  private var enabled = false
  private var cover: UIView?
  private var reasonLabel: UILabel?
  private var reason: String?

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
    if call.method == "reason", let text = call.arguments as? String {
      reason = text
      reasonLabel?.text = text
      result(nil)
      return
    }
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
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    if cover == nil, let window = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first {
      let view = UIView(frame: window.bounds)
      view.backgroundColor = .systemBackground
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      // Dokunuşları yutmasın: kayıt sürerken de kişi ekrandan çıkabilsin.
      view.isUserInteractionEnabled = false
      let label = UILabel()
      label.text = reason
      label.numberOfLines = 0
      label.textAlignment = .center
      label.textColor = .secondaryLabel
      label.font = .preferredFont(forTextStyle: .body)
      label.adjustsFontForContentSizeCategory = true
      label.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(label)
      NSLayoutConstraint.activate([
        label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        label.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 16),
        label.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -16),
      ])
      window.addSubview(view)
      cover = view
      reasonLabel = label
    }
    // Açıklama yalnız kayıt / paylaşım sürerken; son uygulamalar önizlemesinde düz örtü.
    reasonLabel?.isHidden = !UIScreen.main.isCaptured
  }

  private func hideCover() {
    cover?.removeFromSuperview()
    cover = nil
    reasonLabel = nil
  }
}
