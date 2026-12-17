import CoreMotion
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
    if let registrar = registry.registrar(forPlugin: "AppIconPlugin") {
      AppIconPlugin.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "MotionStepsPlugin") {
      MotionStepsPlugin.register(with: registrar)
    }
  }
}

/// iPhone'un kendi adım kaydı (Dart: PhoneStepHistory.iosChannel). Apple Sağlık okuma izni reddedilince iOS bunu söylemez,
/// toplam hep 0 gelir; CoreMotion son 7 günün adımını telefonda tutar ve izin durumunu söyler. `status`: -1 adım sayar
/// yok, 0 sorulmadı, 1 kısıtlı, 2 reddedildi, 3 verildi. `steps`: aralığın toplamı (ms), izin yoksa nil; izin
/// sorulmadıysa ilk sorgu sistem penceresini açar.
final class MotionStepsPlugin: NSObject, FlutterPlugin {
  private let pedometer = CMPedometer()

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "genclik/motion_steps", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(MotionStepsPlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "status":
      guard CMPedometer.isStepCountingAvailable() else {
        result(-1)
        return
      }
      switch CMPedometer.authorizationStatus() {
      case .notDetermined: result(0)
      case .restricted: result(1)
      case .denied: result(2)
      case .authorized: result(3)
      @unknown default: result(-1)
      }
    case "steps":
      guard CMPedometer.isStepCountingAvailable(),
        let args = call.arguments as? [String: Any],
        let from = (args["from"] as? NSNumber)?.doubleValue,
        let to = (args["to"] as? NSNumber)?.doubleValue,
        to > from
      else {
        result(nil)
        return
      }
      pedometer.queryPedometerData(
        from: Date(timeIntervalSince1970: from / 1000), to: Date(timeIntervalSince1970: to / 1000)
      ) { data, error in
        let steps = error == nil ? data?.numberOfSteps.intValue : nil
        DispatchQueue.main.async { result(steps) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// Uygulama ikonu (Dart: AppIconPlatform.channel). Kodlar paneldeki seçimle aynı (`VARSAYILAN|KIS|MILLI|DINI|KUTLAMA`);
/// dönem ikonları Assets.xcassets'teki AppIcon-* takımlarıdır (ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES).
/// iOS değişikliği uygulama öndeyken yapar ve kişiye kısa bir uyarı gösterir; arka plandaysa öne gelince uygulanır.
final class AppIconPlugin: NSObject, FlutterPlugin {
  private static let names: [String: String] = [
    "KIS": "AppIcon-Kis", "MILLI": "AppIcon-Milli", "DINI": "AppIcon-Dini", "KUTLAMA": "AppIcon-Kutlama",
  ]
  private static let defaultCode = "VARSAYILAN"

  /// Öne gelince uygulanacak ikon kodu.
  private var pending: String?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "genclik/app_icon", binaryMessenger: registrar.messenger())
    let instance = AppIconPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    NotificationCenter.default.addObserver(
      instance, selector: #selector(didBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "current":
      let name = UIApplication.shared.alternateIconName
      result(Self.names.first(where: { $0.value == name })?.key ?? Self.defaultCode)
    case "set":
      guard let code = call.arguments as? String, code == Self.defaultCode || Self.names[code] != nil else {
        result(FlutterError(code: "bilinmeyen-ikon", message: "Uygulama ikonu tanınmıyor", details: nil))
        return
      }
      pending = code
      apply()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @objc private func didBecomeActive() {
    apply()
  }

  private func apply() {
    let app = UIApplication.shared
    guard let code = pending, app.supportsAlternateIcons, app.applicationState == .active else { return }
    let name = Self.names[code]
    pending = nil
    guard app.alternateIconName != name else { return }
    app.setAlternateIconName(name) { error in
      // Olmazsa (ör. o an bir sistem penceresi açık) bir sonraki öne gelişte yeniden denenir.
      if error != nil { self.pending = code }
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
