import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/buan_icons.dart';
import '../../widgets/buan_ui.dart';
import 'gift_drawings.dart';

/// Hediye sayfasının üst sahnesindeki karo rengi, çizime göre (A tasarımı): bilet ve deneyim açık turkuaz, yeme-içme sarı, teknoloji açık mor,
/// ev ve yaşam açık yeşil, seyahat açık pembe. Canlı katalogda kategori boş geldiği için renk çizimden çıkar; tanınmayan
/// çizimde ödülün kendi karo sırası. Karolar temadan bağımsız açık tonlardır (çizim hep koyu, [AppPalette.onTile]).
Color giftTone(AppPalette p, BuanReward r) => switch (r.icon) {
  'paw' || 'cable' || 'boat' || 'star' || 'museum' || 'music' || 'trophy' || 'waves' || 'campfire' || 'mountain' => p.tile4,
  'cup' || 'lunch' => p.tile6,
  'speaker' || 'headphones' || 'battery' || 'watch' || 'drive' || 'keyboard' || 'tablet' || 'drone' || 'game' || 'camera' => _techTone,
  'thermos' || 'coffee' || 'dryer' => p.tile5,
  'suitcase' || 'plane' => _travelTone,
  _ => buanTile(p, r.tile),
};

const _techTone = Color(0xFFEBDDEC);
const _travelTone = Color(0xFFFBE9F1);

/// Hediye görseli (P2 tasarımı): canlı fotoğraf varsa o (yüklenene dek ve hata olursa çizim), yoksa açık karoda gölgeli
/// ürün çizimi (karonun %80'i); çizimi olmayan hediyede çizgi ikon ([iconSize]).
class GiftArt extends StatelessWidget {
  const GiftArt({super.key, required this.reward, this.iconSize = 46, this.photo = true});

  final BuanReward reward;
  final double iconSize;

  /// false → fotoğraf olsa da çizim (küçük satırlar).
  final bool photo;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final svg = giftDrawingSvg(reward.icon);
    final drawing = ColoredBox(
      color: giftTile,
      child: svg == null
          ? Center(child: AppIcon(BuanIcons.byKey(reward.icon), size: iconSize, color: p.onTile, strokeWidth: 1.8))
          : LayoutBuilder(
              builder: (context, c) {
                final side = min(c.maxWidth, c.maxHeight);
                final size = side.isFinite ? side * .8 : iconSize;
                return Center(child: SvgArt(svg, width: size, height: size));
              },
            ),
    );
    final url = reward.imageUrl;
    if (!photo || url == null) return drawing;
    return LayoutBuilder(
      builder: (context, c) => CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        memCacheWidth: c.maxWidth.isFinite ? (c.maxWidth * MediaQuery.devicePixelRatioOf(context)).round() : null,
        placeholder: (_, _) => drawing,
        errorWidget: (_, _, _) => drawing,
      ),
    );
  }
}

/// Basamak başlığındaki kısa tutar: 20.000 → "20 bin", 1.200.000 → "1,2 milyon" (EN "20k", "1.2M"); binin altı olduğu gibi.
String giftCompact(AppLocalizations l, int n) {
  String trim(double v) => NumberFormat('#,##0.#', l.localeName).format(v);
  if (n >= 1000000) return l.buanMarketMillions(trim(n / 1000000));
  if (n >= 1000) return l.buanMarketThousands(trim(n / 1000));
  return Fmt.number(n);
}

/// Teslim türünün adı.
String giftDeliveryLabel(AppLocalizations l, GiftDelivery d) => switch (d) {
  GiftDelivery.inPerson => l.buanDeliveryInPerson,
  GiftDelivery.cargo => l.buanDeliveryCargo,
  GiftDelivery.code => l.buanDeliveryCode,
};

/// İnce ilerleme çubuğu (kart ve hedef kartı).
class GiftProgressBar extends StatelessWidget {
  const GiftProgressBar({super.key, required this.value, required this.track, required this.fill, this.height = 6});

  /// 0–1.
  final double value;
  final Color track, fill;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: track),
          FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: value.clamp(0, 1).toDouble(),
            child: DecoratedBox(
              decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(height)),
            ),
          ),
        ],
      ),
    ),
  );
}
