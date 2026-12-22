import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../l10n/l10n.dart';
import '../../home/home_links.dart';
import '../optional_content.dart';
import '../view_model/home_site_content_view_model.dart';

/// Panelden yönetilen ana sayfa bannerları (site `AppBanner` ile aynı uç): `UST_SERIT` ince duyuru şeridi, `GORSEL`
/// geniş görsel kart. Boşken ya da uç düşünce hiçbir şey çizilmez; stok görsel yok (ortak karar 0048).
class HomeSiteBanners extends StatefulWidget {
  const HomeSiteBanners({super.key});

  @override
  State<HomeSiteBanners> createState() => _HomeSiteBannersState();
}

/// Ana sayfa listesi tembel: ekrandan çıkan bölüm atılır, geri kaydırınca yeniden kurulurdu (uç yeniden istenir,
/// bölüm yanıt gelene dek boş kalıp içerik zıplar). Bölüm ve ViewModel'i liste yaşadıkça canlı tutulur.
class _HomeSiteBannersState extends State<HomeSiteBanners> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final repo = optionalContentRepository();
    if (repo == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(create: (_) => HomeBannersViewModel(repo)..load(), child: const _Body());
  }
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<HomeBannersViewModel>();
    final strips = vm.strips, images = vm.images;
    if (strips.isEmpty && images.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final b in strips) ...[_Strip(banner: b, onDismiss: () => vm.dismiss(b)), const SizedBox(height: AppSpacing.xs)],
          for (final b in images) ...[_ImageCard(banner: b, onDismiss: () => vm.dismiss(b)), const SizedBox(height: AppSpacing.sm)],
        ],
      ),
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({required this.banner, required this.onDismiss});

  final SiteBanner banner;
  final VoidCallback onDismiss;

  /// Görünüme göre zemin, metin, simge rengi, simge ve ad (site `bannerGorunumu.ts`; renk tek başına anlam taşımaz).
  /// Dolgu üstündeki metin [AppPalette.onTile]: marka rengi değişse de dolgu bu metne göre AA açılır.
  static ({Color bg, Color fg, Color icon, String path, Color? border}) styleOf(AppPalette p, SiteBannerLook look) =>
      switch (look) {
        SiteBannerLook.info => (bg: p.primary, fg: p.onTile, icon: p.onTile, path: AppIcons.bell, border: null),
        SiteBannerLook.warning => (bg: p.warningSoft, fg: p.ink, icon: p.warningText, path: StripIcons.alert, border: p.warning),
        SiteBannerLook.test => (bg: p.secondary, fg: p.onTile, icon: p.onTile, path: StripIcons.flask, border: null),
      };

  static String labelOf(AppLocalizations l, SiteBannerLook look) => switch (look) {
    SiteBannerLook.info => l.icrBannerKindInfo,
    SiteBannerLook.warning => l.icrBannerKindWarning,
    SiteBannerLook.test => l.icrBannerKindTest,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final look = styleOf(p, banner.look);
    final kind = labelOf(l, banner.look);
    final warning = banner.look == SiteBannerLook.warning;
    final style = AppTypography.body(14, weight: FontWeight.w800, color: look.fg);
    final radius = BorderRadius.circular(AppRadii.md);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Material(
        key: ValueKey('banner-strip-${banner.look.code}'),
        color: look.bg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: look.border == null ? BorderSide.none : BorderSide(color: look.border!, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 6),
          child: Row(
            children: [
              // Simgenin erişilebilir adı görünümün adıdır; metinden önce okunur.
              Semantics(
                label: kind,
                child: ExcludeSemantics(child: AppIcon(look.path, size: 18, color: look.icon, strokeWidth: 2.4)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  // UYARI canlı bölge: Android accessibilityLiveRegion=polite, iOS duyuru (site role="status").
                  child: Semantics(liveRegion: warning, child: Text(banner.text ?? '', style: style)),
                ),
              ),
              if (banner.link != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: look.fg, minimumSize: const Size(AppSpacing.minTouch, AppSpacing.minTouch)),
                  onPressed: () {
                    Haptics.selection();
                    openLink(context, banner.link);
                  },
                  child: Text(
                    banner.linkLabel ?? l.icrBannerMore,
                    style: style.copyWith(decoration: TextDecoration.underline, decorationColor: look.fg),
                  ),
                ),
              if (banner.dismissible)
                IconButton(
                  tooltip: l.icrBannerDismiss,
                  onPressed: onDismiss,
                  icon: AppIcon(AppIcons.close, size: 16, color: look.fg, strokeWidth: 2.6),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Şerit görünümü simgeleri (24×24, çizgi): ünlem üçgeni (UYARI) ve deney şişesi (TEST).
abstract final class StripIcons {
  static const alert = 'M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0zM12 9v4M12 17h.01';
  static const flask = 'M10 2v7.5L4.7 19.6A1.6 1.6 0 0 0 6.1 22h11.8a1.6 1.6 0 0 0 1.4-2.4L14 9.5V2M8.5 2h7M7 16h10';
}

class _ImageCard extends StatelessWidget {
  const _ImageCard({required this.banner, required this.onDismiss});

  final SiteBanner banner;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final link = banner.link;
    // Alt metin yoksa görsel adsız kalmaz: bağlantıda bağlantı adı, değilse "Duyuru" (WCAG 1.1.1, 2.4.4).
    final label = banner.imageAlt ?? banner.text ?? banner.linkLabel ?? (link != null ? l.icrBannerMore : l.icrBannerRegion);
    final image = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: AspectRatio(
        aspectRatio: 16 / 7,
        child: CachedNetworkImage(
          imageUrl: banner.imageUrl!,
          fit: BoxFit.cover,
          memCacheWidth: imageCacheWidth(context),
          errorWidget: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
    return Stack(
      children: [
        if (link == null)
          Semantics(image: true, label: label, excludeSemantics: true, child: image)
        else
          Pressable(
            onTap: () => openLink(context, link),
            haptic: PressHaptic.selection,
            borderRadius: BorderRadius.circular(AppRadii.card),
            // Fotoğraf üstünde örtü açık renkte ki basış görünsün.
            overlayColor: p.paper,
            semanticLabel: label,
            child: Semantics(image: true, excludeSemantics: true, child: image),
          ),
        if (banner.dismissible)
          PositionedDirectional(
            top: 4,
            end: 4,
            child: IconButton(
              tooltip: l.icrBannerDismiss,
              style: IconButton.styleFrom(backgroundColor: p.paper.withValues(alpha: .88)),
              onPressed: onDismiss,
              // Beyaz zeminde koyu temada da koyu ikon (WCAG 1.4.11).
              icon: AppIcon(AppIcons.close, size: 16, color: p.onTile, strokeWidth: 2.6),
            ),
          ),
      ],
    );
  }
}
