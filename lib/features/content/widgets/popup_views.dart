import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/home/app_link.dart';
import '../../../l10n/l10n.dart';
import 'safe_html_text.dart';

/// `MODAL` ve `GORSEL` popup'ı kök navigatörde pencere olarak açar (odak içeride, geri tuşu kapatır). Dönen değer
/// dokunulan düğmenin bağlantısı; kapatınca null.
Future<AppLink?> showSitePopupDialog(BuildContext context, SitePopup popup) {
  final reduce = context.reduceMotion;
  return showGeneralDialog<AppLink>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: context.palette.night.withValues(alpha: .6),
    transitionDuration: reduce ? Duration.zero : AppDurations.fast,
    transitionBuilder: (_, a, _, child) => reduce ? child : FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: child)),
    pageBuilder: (ctx, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: popup.title ?? ctx.l10n.icrPopupDialogLabel,
            child: popup.format == PopupFormat.image
                ? _ImagePopup(popup: popup, onLink: (l) => Navigator.of(ctx).pop(l), onClose: () => Navigator.of(ctx).pop())
                : SitePopupCard(popup: popup, onLink: (l) => Navigator.of(ctx).pop(l), onClose: () => Navigator.of(ctx).pop()),
          ),
        ),
      ),
    ),
  );
}

/// Popup içeriği (pencere ve alt kart): kapat, görsel, başlık, temizlenmiş metin, en çok iki düğme.
class SitePopupCard extends StatelessWidget {
  const SitePopupCard({super.key, required this.popup, required this.onLink, required this.onClose, this.compact = false});

  final SitePopup popup;
  final ValueChanged<AppLink> onLink;
  final VoidCallback onClose;

  /// Alt kart: görsel küçük, metin kısaltılmaz ama yükseklik sınırlı.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final primary = popup.primaryLink, secondary = popup.secondaryLink;
    return Material(
      color: p.sf,
      borderRadius: BorderRadius.circular(compact ? AppRadii.lg : AppRadii.xl),
      clipBehavior: Clip.antiAlias,
      elevation: compact ? 8 : 0,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.sizeOf(context).height * (compact ? .5 : .8)),
        child: Stack(
          children: [
            SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (popup.imageUrl case final url? when !compact) _PopupImage(url: url, alt: popup.imageAlt),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, compact ? 16 : 20, 52, 0),
                    child: popup.title == null
                        ? const SizedBox.shrink()
                        : Semantics(header: true, child: Text(popup.title!, style: AppTypography.display(compact ? 18 : 22, color: p.ink))),
                  ),
                  if (popup.html case final html?)
                    Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: SafeHtmlText(html, color: p.mut)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (primary != null)
                          AppButton(
                            label: popup.primaryLabel ?? l.icrBannerMore,
                            size: AppButtonSize.medium,
                            expand: compact,
                            onPressed: () => onLink(primary),
                          ),
                        if (secondary != null && popup.secondaryLabel != null)
                          AppButton.outline(label: popup.secondaryLabel!, expand: compact, onPressed: () => onLink(secondary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            PositionedDirectional(top: 6, end: 6, child: _CloseButton(onClose: onClose, onImage: popup.imageUrl != null && !compact)),
          ],
        ),
      ),
    );
  }
}

class _ImagePopup extends StatelessWidget {
  const _ImagePopup({required this.popup, required this.onLink, required this.onClose});

  final SitePopup popup;
  final ValueChanged<AppLink> onLink;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final link = popup.primaryLink;
    // Alt metin ve başlık yoksa görsel adsız kalmaz: bağlantıda düğme adı, değilse pencere adı (WCAG 1.1.1, 2.4.4).
    final l = context.l10n;
    final label = popup.imageAlt ?? popup.title ?? (link != null ? popup.primaryLabel ?? l.icrBannerMore : l.icrPopupDialogLabel);
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.xl),
      child: CachedNetworkImage(
        imageUrl: popup.imageUrl!,
        fit: BoxFit.contain,
        memCacheWidth: imageCacheWidth(context),
        errorWidget: (_, _, _) => const SizedBox.shrink(),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.sizeOf(context).height * .8),
      child: Stack(
        children: [
          if (link == null)
            Semantics(image: true, label: label, excludeSemantics: true, child: image)
          else
            Pressable(
              onTap: () => onLink(link),
              borderRadius: BorderRadius.circular(AppRadii.xl),
              // Fotoğraf üstünde örtü açık renkte ki basış görünsün.
              overlayColor: context.palette.paper,
              semanticLabel: label,
              child: Semantics(image: true, excludeSemantics: true, child: image),
            ),
          PositionedDirectional(top: 6, end: 6, child: _CloseButton(onClose: onClose, onImage: true)),
        ],
      ),
    );
  }
}

class _PopupImage extends StatelessWidget {
  const _PopupImage({required this.url, this.alt});

  final String url;
  final String? alt;

  @override
  Widget build(BuildContext context) {
    final image = ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 220),
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        width: double.infinity,
        memCacheWidth: imageCacheWidth(context, height: 220),
        errorWidget: (_, _, _) => const SizedBox.shrink(),
      ),
    );
    // Alt metni olmayan görsel süs sayılır: adsız "görsel" düğümü kalmaz (WCAG 1.1.1).
    final a = alt;
    if (a == null || a.isEmpty) return ExcludeSemantics(child: image);
    return Semantics(image: true, label: a, excludeSemantics: true, child: image);
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onClose, required this.onImage});

  final VoidCallback onClose;
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IconButton(
      tooltip: context.l10n.commonClose,
      style: IconButton.styleFrom(
        backgroundColor: onImage ? p.paper.withValues(alpha: .9) : p.sf2,
        minimumSize: const Size(AppSpacing.minTouch, AppSpacing.minTouch),
      ),
      onPressed: onClose,
      // Görsel üstündeki beyaz zeminde koyu temada da koyu ikon (WCAG 1.4.11).
      icon: AppIcon(AppIcons.close, size: 16, color: onImage ? p.onTile : p.ink, strokeWidth: 2.6),
    );
  }
}
