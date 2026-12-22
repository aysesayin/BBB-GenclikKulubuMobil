import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';

/// [GameScaffold]'un üst şeridi: solda geri, ortada tek satır başlık + küçük alt başlık, sağda eylemler ve "?". Başlığın
/// yazı ölçeği en çok [maxTextScale]; uzun başlık kesilmez, sığacak kadar küçülür. Düğmeler 44 px
/// yüzey dolgulu daire. [raised] (gövde kaydırıldı) iken yüzey rengini, ince alt çizgiyi ve hafif gölgeyi alır.
///
/// Oyunlar bunu doğrudan kullanmaz (`GameScaffold` çizer); başka bir tam ekran oyun sayfası aynı şeridi isterse diye
/// açıktır.
class GameTopBar extends StatelessWidget {
  const GameTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.onHelp,
    this.actions = const [],
    this.onBack,
    this.raised = false,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onHelp;
  final List<Widget> actions;
  final VoidCallback? onBack;

  /// Gövde kaydırıldı: şerit yüzeyden ayrışsın.
  final bool raised;

  /// Şeritteki başlık ve alt başlığın en büyük yazı ölçeği (büyük yazıda başlık oyun alanından yer yemesin).
  static const maxTextScale = 1.5;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final sub = subtitle;
    final duration = context.reduceMotion ? Duration.zero : AppDurations.fast;
    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOut,
      // Düğmeler 48 dp (AppSpacing.minTouch); dikey boşluk 6: şerit 44 px düğmeli eski yüksekliğinde kalır, oyun alanı
      // küçülmez.
      padding: EdgeInsets.fromLTRB(10, MediaQuery.paddingOf(context).top + 6, 10, 6),
      decoration: BoxDecoration(
        color: raised ? p.sf : p.sf.withValues(alpha: 0),
        border: Border(bottom: BorderSide(color: raised ? p.line : p.line.withValues(alpha: 0))),
        boxShadow: [
          BoxShadow(
            color: raised ? p.shadowColor : p.shadowColor.withValues(alpha: 0),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          GameBarButton(
            icon: AppIcons.back,
            semanticLabel: l.commonBack,
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 10),
          Expanded(
            // Başlık tek satır: yazı ölçeği şeritte en çok 1,5; yine sığmazsa satır küçülür (oyun alanından yer yemez).
            // Ekran okuyucu tam metni okur.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: maxTextScale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        title,
                        maxLines: 1,
                        softWrap: false,
                        style: AppTypography.display(22, color: p.ink, height: 1.15),
                      ),
                    ),
                  ),
                  if (sub != null && sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut, height: 1.25),
                    ),
                ],
              ),
            ),
          ),
          for (final a in actions) ...[const SizedBox(width: 6), a],
          if (onHelp != null) ...[
            const SizedBox(width: 6),
            GameBarButton(icon: AppIcons.question, semanticLabel: l.gameWordHelpTitle, onPressed: onHelp),
          ],
        ],
      ),
    );
  }
}

/// Üst şeridin yuvarlak düğmesi: 44 px, yüzey dolgusu + ince çizgi; ikon `ink`. Basınca küçülür, odak halkası çizer.
/// Oyunlar `GameScaffold.actions` içinde aynı görünüm için kullanır:
/// `GameBarButton(icon: AppIcons.refresh, semanticLabel: l.xxxShuffle, onPressed: vm.shuffle)`.
class GameBarButton extends StatelessWidget {
  const GameBarButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.toggled,
  });

  /// `AppIcons` / `GameIcons` yolu.
  final String icon;

  /// Ekran okuyucu adı (zorunlu: ikon düğmesi).
  final String semanticLabel;

  /// null → pasif (soluk ikon).
  final VoidCallback? onPressed;

  /// Aç / kapa düğmesi (ör. ses): ekran okuyucu "açık / kapalı" der; açıkken turkuaz yumuşak dolgu.
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = toggled ?? false;
    return Pressable(
      onTap: onPressed,
      scale: PressScale.small,
      circle: true,
      semanticLabel: semanticLabel,
      toggled: toggled,
      child: AnimatedContainer(
        duration: context.reduceMotion ? Duration.zero : AppDurations.fast,
        width: AppSpacing.minTouch,
        height: AppSpacing.minTouch,
        decoration: BoxDecoration(
          color: on ? p.tealS : p.sf,
          shape: BoxShape.circle,
          border: Border.all(color: on ? p.teal : p.line, width: on ? 1.5 : 1),
        ),
        alignment: Alignment.center,
        child: AppIcon(icon, size: 22, color: onPressed == null ? p.mut : (on ? p.teal : p.ink), strokeWidth: 2.3),
      ),
    );
  }
}
