// Dar kırpılmış yazı tiplerinde (yalnız sabit metinlerde kullanılır) ekrandaki her harf var mı? Metin değişip harf eksik
// kalırsa o harf başka yazı tipiyle çizilir; yeniden kırpma komutu README › Sürüm › Fontlar.
import 'dart:io';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Yazı tipinin `cmap` tablosundaki karakterler (biçim 4).
Set<int> _chars(String path) {
  final d = ByteData.sublistView(File(path).readAsBytesSync());
  final tables = d.getUint16(4);
  final cmap = [
    for (var i = 0; i < tables; i++)
      if (d.getUint32(12 + 16 * i) == 0x636d6170) d.getUint32(12 + 16 * i + 8),
  ].single;
  final out = <int>{};
  for (var i = 0; i < d.getUint16(cmap + 2); i++) {
    final t = cmap + d.getUint32(cmap + 4 + 8 * i + 4);
    if (d.getUint16(t) != 4) continue;
    final segX2 = d.getUint16(t + 6);
    for (var s = 0; s < segX2; s += 2) {
      final end = d.getUint16(t + 14 + s), start = d.getUint16(t + 16 + segX2 + s);
      out.addAll([for (var c = start; c <= end && c != 0xFFFF; c++) c]);
    }
  }
  return out;
}

void main() {
  // Arapça, Rusça ve Çince harfler bu yazı tiplerinde hiç yoktu; telefonun kendi yazı tipiyle çizilir.
  final latin = [for (final c in ['tr', 'en', 'de']) lookupAppLocalizations(Locale(c))];

  void covers(String path, Iterable<String> texts) {
    final has = _chars(path);
    expect(has, isNotEmpty);
    expect({for (final t in texts) for (final r in t.runes) if (!has.contains(r)) String.fromCharCode(r)}, isEmpty, reason: path);
  }

  test('Caveat: marka şehri yazısı', () => covers('assets/fonts/Caveat-700.ttf', [for (final l in latin) l.brandCity]));

  test('Anton: giriş akışının başlıkları (PosterTitle)', () {
    covers('assets/fonts/Anton-400.ttf', [
      for (final l in latin) ...[
        l.authLoginLine1, l.authLoginLine2, l.onbInterestsLine1, l.onbInterestsLine2, l.onbLookLine1, l.onbLookLine2, l.onbPermDone,
        l.onbPermTitle, l.onbStory1Line1, l.onbStory1Line2, l.onbStory2Line1, l.onbStory2Line2, l.onbSummitTitle, l.onbWelcomeLine1,
        l.onbWelcomeLine2,
      ],
    ]);
  });
}
