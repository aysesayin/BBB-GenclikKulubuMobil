/// Uygulama sürümü karşılaştırması (`major.minor.patch`, yalnız sayısal).
///
/// - Eksik parça 0: `"1.2"` == `"1.2.0"`.
/// - Sayısal olmayan parça 0: `"1.x.3"` → 1.0.3, `""` → 0.0.0.
/// - Derleme numarası / ön sürüm eki yok sayılır: `"1.0.3+7"`, `"1.0.3-beta"` → 1.0.3.
/// - Parçalar sayı olarak karşılaştırılır: `"1.0.10"` > `"1.0.9"`.
abstract final class AppVersion {
  /// `a < b` → negatif, eşit → 0, `a > b` → pozitif.
  static int compare(String a, String b) {
    final x = parse(a), y = parse(b);
    for (var i = 0; i < x.length; i++) {
      final c = x[i].compareTo(y[i]);
      if (c != 0) return c;
    }
    return 0;
  }

  /// Kurulu sürüm [minimum]'un altında mı (zorunlu güncelleme)?
  static bool isBelow(String installed, String minimum) => compare(installed, minimum) < 0;

  /// `[major, minor, patch]`.
  static List<int> parse(String version) {
    final core = version.trim().split(RegExp('[+-]')).first;
    final parts = core.split('.');
    return [for (var i = 0; i < 3; i++) i < parts.length ? int.tryParse(parts[i].trim(), radix: 10) ?? 0 : 0];
  }
}
