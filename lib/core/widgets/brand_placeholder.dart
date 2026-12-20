import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_icon.dart';

/// Görsel yokken ya da yüklenirken yer tutucu: nötr zeminde yalnız kurum logosu (ortak karar 0048 "habersiz içerik
/// yok": panelden girilmeyen stok görsel gösterilmez). Logo, uygulama içi işaretin ([mark]) aynısıdır; dekoratiftir,
/// ekran okuyucuya okunmaz.
class BrandPlaceholder extends StatelessWidget {
  const BrandPlaceholder({super.key, this.logoSize = 56});

  final double logoSize;

  /// Gençlik Kulübü işareti (koşan figür; açılış ekranı ve uygulama simgesi bununla çizilir). [a] baş, [b] gövde rengi.
  static String mark(String a, String b) =>
      '<svg viewBox="0 0 64 64"><circle cx="38" cy="12" r="7" fill="$a"/><path d="M22 30 L34 22 L44 30 L52 26 M34 22 L30 40 L40 50 M30 40 L18 48" '
      'stroke="$b" stroke-width="6" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.sf2,
      child: Center(child: SvgArt(mark(p.logoA.hex, p.logoB.hex), width: logoSize, height: logoSize)),
    );
  }
}
