import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Ağ görselinin bellekte çözüleceği genişlik (piksel), `CachedNetworkImage.memCacheWidth` için.
///
/// Görsel kaynağın tam çözünürlüğünde (ör. 4000 px fotoğraf: onlarca MB, yüzlerce ms çözme) değil, gösterildiği kutu
/// kadar çözülür: görsel daha çabuk belirir, bellek dolup önbellekten atılmaz (geri kaydırınca yeniden çözülmez).
/// Disk önbelleğindeki dosya değişmez. Yalnız genişlik verilir, oran korunur.
///
/// [width]: kutu genişliği (dp; verilmezse ekran genişliği). [height]: `BoxFit.cover` kutusunun yüksekliği; verilirse
/// kutudan daha yatay (16:9'a kadar) kaynak da kutuyu büyütülmeden (bulanıklaşmadan) doldurur.
int imageCacheWidth(BuildContext context, {double? width, double? height}) {
  final w = width ?? MediaQuery.sizeOf(context).width;
  final cover = height == null ? w : math.max(w, height * 16 / 9);
  return (cover * MediaQuery.devicePixelRatioOf(context)).round();
}
