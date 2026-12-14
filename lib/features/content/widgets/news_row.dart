import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';

/// Haber / duyuru satırı: kapak (yoksa ikon karosu), başlık, tarih ve özet; dokununca içerik sayfası.
class NewsRow extends StatelessWidget {
  const NewsRow({super.key, required this.item, this.kind = NewsKind.news});

  final NewsItem item;
  final NewsKind kind;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = Localizations.localeOf(context).languageCode;
    final tile = IconTile(
      icon: kind == NewsKind.news ? AppIcons.book : AppIcons.megaphone,
      color: kind == NewsKind.news ? p.tile6 : p.tile4,
      size: 64,
      radius: 14,
      iconSize: 26,
    );
    final date = item.publishedAt == null ? null : Fmt.fullDate(item.publishedAt!, locale);
    return Semantics(
      button: true,
      label: [item.title, ?date].join(', '),
      excludeSemantics: true,
      child: Material(
        color: p.sf,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            Haptics.selection();
            context.push(Routes.content(item.slug));
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.imageUrl case final url?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    // 64 px'lik küçük resim kaynağın tam çözünürlüğünde çözülmesin; yalnız genişlik verilir, oran korunur (cover: yatay kaynaklar için 2 kat pay).
                    child: CachedNetworkImage(
                      imageUrl: url,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      memCacheWidth: (2 * 64 * MediaQuery.devicePixelRatioOf(context)).round(),
                      errorWidget: (_, _, _) => tile,
                    ),
                  )
                else
                  tile,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink)),
                      if (date != null) ...[
                        const SizedBox(height: 2),
                        Text(date, style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut)),
                      ],
                      if (item.summary case final s?) ...[
                        const SizedBox(height: 4),
                        Text(s, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.body(13, color: p.mut)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
