import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import 'game_card_info.dart';
import 'game_card_parts.dart';
import 'game_cover_art.dart';

/// Izgara kartının içi: üstte kapak çizimi; altında kategori (ve "Yeni"), ad, kısa tanıtım, çipler ve puan satırı.
class GameGridCardBody extends StatelessWidget {
  const GameGridCardBody({super.key, required this.kind, required this.info, required this.coverHeight});

  final GameKind kind;
  final GameCardInfo info;
  final double coverHeight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final chips = GameMetaChips(info: info);
    final reward = GameRewardLine(info: info);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Kapak yalnız çizim: rozetler çizimin üstüne binmesin diye metin alanında.
        SizedBox(
          height: coverHeight,
          child: GameCoverArt(kind: kind),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (info.category != null || info.isNew) ...[_Overline(info: info), const SizedBox(height: 4)],
              UnbrokenText(
                info.title,
                maxLines: 2,
                style: AppTypography.body(15.5, weight: FontWeight.w900, color: p.ink, height: 1.2),
              ),
              const SizedBox(height: 3),
              Text(
                info.tagline,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(12.5, height: 1.3, color: p.mut),
              ),
              if (!chips.isEmpty) ...[const SizedBox(height: 10), chips],
              if (!reward.isEmpty) ...[const SizedBox(height: 8), reward],
            ],
          ),
        ),
      ],
    );
  }
}

/// Yatay kartın içi (Kolay Mod / büyük yazı): solda küçük kapak, sağda ad, tanıtım, çipler (Yeni dahil), puan satırı.
class GameWideCardBody extends StatelessWidget {
  const GameWideCardBody({super.key, required this.kind, required this.info, required this.description});

  final GameKind kind;
  final GameCardInfo info;

  /// Uzun açıklama (yatay kartta yer var).
  final String description;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final big = MediaQuery.textScalerOf(context).scale(10) >= 16;
    final thumb = big ? 48.0 : 64.0;
    final chips = GameMetaChips(info: info, withNew: true);
    final reward = GameRewardLine(info: info);
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox.square(
            dimension: thumb,
            child: GameCoverArt(kind: kind, compact: true),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Dar ekranda / büyük yazıda sözcükler harf ortasından bölünmez; gerekirse yazı biraz küçülür.
              UnbrokenText(
                info.title,
                style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(13, height: 1.3, color: p.mut),
              ),
              if (!chips.isEmpty) ...[const SizedBox(height: 8), chips],
              if (!reward.isEmpty) ...[const SizedBox(height: 8), reward],
            ],
          ),
        ),
        const SizedBox(width: 8),
        AppIcon(AppIcons.chevronRight, size: 20, color: p.mut),
      ],
    );
  }
}

/// Kartın üst satırı: büyük harfle kategori ("KELİME") ve yeni oyunda "YENİ" rozeti.
class _Overline extends StatelessWidget {
  const _Overline({required this.info});

  final GameCardInfo info;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (info.category case final c?)
          Text(
            context.upper(c),
            style: AppTypography.body(10.5, weight: FontWeight.w900, color: p.mut).copyWith(letterSpacing: .8),
          ),
        if (info.isNew) const GameNewBadge(),
      ],
    );
  }
}
