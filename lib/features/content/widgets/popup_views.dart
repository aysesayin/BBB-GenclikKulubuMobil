import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/home/app_link.dart';
import '../../../l10n/l10n.dart';
import '../image_link_name.dart';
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
            label: popup.title ?? popup.imageAlt ?? ctx.l10n.icrPopupDialogLabel,
            child: popup.format == PopupFormat.image && popup.imageUrl != null
                ? _ImagePopup(popup: popup, onLink: (l) => Navigator.of(ctx).pop(l), onClose: () => Navigator.of(ctx).pop())
                : SitePopupCard(popup: popup, onLink: (l) => Navigator.of(ctx).pop(l), onClose: () => Navigator.of(ctx).pop()),
          ),
        ),
      ),
    ),
  );
}

/// Popup içeriği (pencere ve alt kart): kapat, görsel, başlık, temizlenmiş metin, en çok iki düğme. Boş alana yer
/// ayrılmaz; yalnız görselli popup'ta görsel kırpılmaz ve alt kartta da çizilir (yoksa kart boş kalırdı).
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
    // Metni olmayan düğme sitedeki gibi çizilmez; bağlantı bu biçimlerde görsele de verilmez.
    final primary = popup.primaryLabel == null ? null : popup.primaryLink;
    final secondary = popup.secondaryLabel == null ? null : popup.secondaryLink;
    final title = popup.title, html = popup.html, url = popup.imageUrl;
    final hasText = title != null || html != null;
    final showImage = url != null && (!compact || !hasText);
    return Material(
      color: p.sf,
      borderRadius: BorderRadius.circular(compact ? AppRadii.lg : AppRadii.xl),
      clipBehavior: Clip.antiAlias,
      elevation: compact ? 8 : 0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          // Görsel yüklenirken ya da yüklenemezse kart kapat düğmesinden küçülmesin.
          minHeight: AppSpacing.minTouch + 12,
          maxHeight: MediaQuery.sizeOf(context).height * (compact ? .5 : .8),
        ),
        child: Stack(
          children: [
            SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showImage) _PopupImage(url: url, alt: title == null ? popup.imageAlt : null, whole: !hasText),
                  if (title != null)
                    Padding(
                      padding: EdgeInsetsDirectional.fromSTEB(20, compact ? 16 : 20, 52, 0),
                      child: Semantics(header: true, child: Text(title, style: AppTypography.display(compact ? 18 : 22, color: p.ink))),
                    ),
                  if (html != null)
                    Padding(
                      // Başlık ve görsel yoksa ilk satır kapat düğmesinin altına girmesin.
                      padding: EdgeInsetsDirectional.fromSTEB(20, title == null ? 16 : 8, title == null && !showImage ? 56 : 20, 0),
                      child: SafeHtmlText(html, color: p.mut),
                    ),
                  if (primary == null && secondary == null)
                    SizedBox(height: hasText ? 20 : 0)
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          if (primary != null)
                            AppButton(
                              label: popup.primaryLabel!,
                              size: AppButtonSize.medium,
                              expand: compact,
                              onPressed: () => onLink(primary),
                            ),
                          if (secondary != null)
                            AppButton.outline(label: popup.secondaryLabel!, expand: compact, onPressed: () => onLink(secondary)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            PositionedDirectional(top: 6, end: 6, child: _CloseButton(onClose: onClose, onImage: showImage)),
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
    // Alt metin ve başlık yoksa görsel adsız kalmaz: bağlantıda gittiği yer, değilse pencere adı (WCAG 1.1.1, 2.4.4).
    final l = context.l10n;
    final label =
        popup.imageAlt ??
        popup.title ??
        switch (popup.primaryAddress) {
          final address? when link != null => imageLinkName(l, address),
          _ => l.icrPopupDialogLabel,
        };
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
  const _PopupImage({required this.url, this.alt, this.whole = false});

  final String url;
  final String? alt;

  /// Popup'ta yalnız görsel var: kendi oranında, kırpılmadan.
  final bool whole;

  @override
  Widget build(BuildContext context) {
    final image = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: whole ? double.infinity : 220),
      child: CachedNetworkImage(
        imageUrl: url,
        fit: whole ? BoxFit.fitWidth : BoxFit.cover,
        width: double.infinity,
        memCacheWidth: whole ? imageCacheWidth(context) : imageCacheWidth(context, height: 220),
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
