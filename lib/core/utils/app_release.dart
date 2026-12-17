import 'package:package_info_plus/package_info_plus.dart';

/// Kullanıcıya gösterilen sürüm bilgisi (Profil sekmesinin altı) ve erişilebilirlik değerlendirmesinin tarihi.
abstract final class AppRelease {
  /// Yayın tarihi `YYYY-AA-GG`. CI paketleri `--dart-define=BUILD_DATE=…` ile derleme gününü yazar; verilmezse
  /// buradaki tarih kullanılır: paketi elle derlerken ya bu tanımı verin ya da tarihi güncelleyin.
  static const _buildDate = String.fromEnvironment('BUILD_DATE', defaultValue: '2026-12-17');

  static DateTime get date => DateTime.tryParse(_buildDate) ?? DateTime(2026, 12, 17);

  /// Uygulamanın WCAG 2.2 AA'ya göre son denetlendiği gün; ekranlar yeniden denetlenince güncelleyin.
  static final a11yReviewDate = DateTime(2026, 12, 16);

  static Future<String>? _version;

  /// "1.0.0 (2)": sürüm ve derleme numarası (pubspec `version`, CI'da `--build-number`). Okunamazsa boş.
  static Future<String> version() => _version ??= PackageInfo.fromPlatform().then(
    (i) => i.buildNumber.isEmpty ? i.version : '${i.version} (${i.buildNumber})',
    onError: (Object _) => '',
  );
}
