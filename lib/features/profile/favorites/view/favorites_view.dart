import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/session/child_access_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/image_sizing.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/favorite.dart';
import '../../../../data/repositories/favorite_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../home/home_links.dart';
import '../../../services/widgets/registration_notice.dart';
import '../../widgets/list_skeleton.dart';
import '../view_model/favorites_view_model.dart';

/// Profil › Favorilerim (`/profil/favorilerim`; web `hesabim/favoriler`). Üstte tür sekmeleri (Tümü, Tesisler,
/// Programlar, Eğitmenler, Spor dalları, Fırsatlar; sayılı, yalnız en az iki türde), "Tümü"nde türler başlıklı bölümlerdir.
/// Kart: görsel (yoksa türün ikonu), ad, tür · alt bilgi, programda kayıt rozeti; uygulamada sayfası varsa dokununca
/// açılır. Yayında olmayan hedef soluk ve "Artık yayında değil". Kalp hemen favoriden çıkarır, "Geri al" yeniden ekler.
class FavoritesView extends StatelessWidget {
  const FavoritesView({super.key, this.tab});

  /// Açılışta seçili sekme, sitedeki değerle (`?tur=firsat`; bildirim bağlantısı). Tanınmayan / boş sekme Tümü.
  final String? tab;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => FavoritesViewModel(sl<FavoriteRepository>(), initialTab: FavoriteType.byTab[tab])..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FavoritesViewModel>();
    final l = context.l10n;
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.profileMenuFavorites),
          Expanded(
            child: ViewStateBuilder<List<FavoriteItem>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [88, 88, 88]),
              empty: (context) {
                // Uygulamada favoriye ekleme tesis sayfasında: düğme haritadaki tesislere götürür (canlıda kapalıysa yok).
                final browse = isHiddenRoute(Routes.map) ? null : () => openRoute(context, Routes.map);
                return EmptyState(
                  title: l.profileFavoritesEmptyTitle,
                  message: l.profileFavoritesEmptyMessage,
                  ctaLabel: browse == null ? null : l.profileFavoritesEmptyCta,
                  onCta: browse,
                );
              },
              builder: (context, items, {required offline}) {
                final all = vm.tab == null;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (offline) const OfflineBanner(margin: EdgeInsets.fromLTRB(20, 12, 20, 0)),
                    if (vm.showTabs) _Tabs(vm: vm, total: items.length),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: vm.refresh,
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                          children: [
                            for (final g in vm.visibleGroups) ...[
                              // Bölüm başlığı yalnız "Tümü"nde (türde sekme zaten adı söyler).
                              if (all)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8, bottom: 10),
                                  child: Semantics(
                                    header: true,
                                    child: Text(favoriteGroupLabel(l, g.type), style: AppTypography.display(18, color: p.ink)),
                                  ),
                                ),
                              for (final f in g.items) _FavoriteTile(key: ValueKey(f.id), item: f),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Tür sekmeleri: "Tümü · 7", "Tesisler · 3" …; yatay kayar.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.vm, required this.total});

  final FavoritesViewModel vm;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          FilterPill(
            label: l.profileFavoritesTabCount(l.profileFavoritesAll, total),
            selected: vm.tab == null,
            onTap: () => vm.setTab(null),
          ),
          for (final g in vm.groups) ...[
            const SizedBox(width: 8),
            FilterPill(
              label: l.profileFavoritesTabCount(favoriteGroupLabel(l, g.type), g.items.length),
              selected: vm.tab == g.type,
              onTap: () => vm.setTab(g.type),
            ),
          ],
        ],
      ),
    );
  }
}

class _FavoriteTile extends StatelessWidget {
  const _FavoriteTile({super.key, required this.item});

  final FavoriteItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final vm = context.watch<FavoritesViewModel>();
    final link = item.link;
    final route = link == null ? null : routeForLink(link);
    final open = route == null || isHiddenRoute(route, ChildAccessScope.of(context)) ? null : () => openRoute(context, route);
    final name = item.published ? item.name : null;
    final title = name ?? l.profileFavoritesUnavailable;
    final subtitle = [favoriteTypeLabel(l, item.type), ?item.subtitle].join(' · ');
    // Yayında olmayanda ad zaten "Artık yayında değil" yazar; rozet yalnız adı görünen soluk kartta ve programda.
    final badge = !item.published
        ? (item.name == null ? null : l.profileFavoritesUnavailable)
        : registrationBadge(context, item.registration);
    final radius = BorderRadius.circular(AppRadii.tile);
    final thumb = easy ? 72.0 : 64.0;
    final body = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 4, 12),
      child: Row(
        children: [
          // Yayında olmayanın görseli soluk; yazılar tam opak kalır (WCAG 1.4.3).
          Opacity(opacity: item.published ? 1 : 0.6, child: _Thumb(item: item, size: thumb)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.published ? title : (item.name ?? title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, color: name == null ? p.mut : p.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(easy ? 14 : 12, weight: FontWeight.w700, color: p.mut),
                ),
                if (badge != null) ...[
                  const SizedBox(height: 6),
                  TagBadge(label: badge, fontSize: easy ? 13 : 11),
                ],
              ],
            ),
          ),
          if (open != null) AppIcon(AppIcons.chevronRight, size: 18, color: p.mut),
        ],
      ),
    );
    final semantic = [item.published ? title : (item.name ?? title), subtitle, ?badge].join(', ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: p.sf, borderRadius: radius),
      child: Row(
        children: [
          Expanded(
            // Yayında olmayan hedef sitedeki gibi sönük: soluk görsel, gri ad ve "Artık yayında değil" rozeti; metin
            // saydamlaştırılmaz (WCAG 1.4.3).
            child: open == null
                ? Semantics(container: true, label: semantic, child: ExcludeSemantics(child: body))
                : Pressable(onTap: open, borderRadius: radius, semanticLabel: semantic, child: ExcludeSemantics(child: body)),
          ),
          _Heart(
            busy: vm.busy == item.id,
            semanticLabel: item.name == null ? l.profileFavoritesRemoveUnnamed : l.profileFavoritesRemoveNamed(item.name!),
            onPressed: vm.busy != null ? null : () => _remove(context),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final vm = context.read<FavoritesViewModel>();
    final l = context.l10n;
    final actionColor = context.palette.onChip; // temada eylem rengi yok: varsayılan koyu temada okunmuyor
    final messenger = ScaffoldMessenger.of(context);
    final (removed, error) = await vm.remove(item);
    if (error != null) {
      _snack(messenger, errorMessageFor(l, error));
      return;
    }
    if (removed == null) return;
    final name = removed.item.name;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(name == null ? l.profileFavoritesRemovedUnnamed : l.profileFavoritesRemoved(name)),
          action: SnackBarAction(
            label: l.profileFavoritesUndo,
            textColor: actionColor,
            onPressed: () async {
              final AppException? e = await vm.undo(removed);
              if (e != null) _snack(messenger, errorMessageFor(l, e));
            },
          ),
          // Eylemli snackbar süre dolunca kapanır, çarpıyla da kapatılır; ekran okuyucu, Kolay Mod ya da "Mesajlar
          // kendiliğinden kapanmasın" ayarında açık kalır (WCAG 2.2.1).
          persist: context.keepMessagesOpen,
          showCloseIcon: true,
          duration: const Duration(seconds: 6),
        ),
      );
  }

  static void _snack(ScaffoldMessengerState messenger, String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Favori kartının görseli: sunucunun küçük görseli, yoksa (ya da yüklenemezse) türün ikonlu renk kutusu.
class _Thumb extends StatelessWidget {
  const _Thumb({required this.item, required this.size});

  final FavoriteItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(14);
    final tile = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: _tile(p), borderRadius: radius),
      alignment: Alignment.center,
      child: AppIcon(_icon, size: size * 0.4, color: p.onTile, strokeWidth: 2.2),
    );
    final url = item.imageUrl;
    if (url == null) return tile;
    return ClipRRect(
      borderRadius: radius,
      child: CachedNetworkImage(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: imageCacheWidth(context, width: size),
        placeholder: (_, _) => ColoredBox(color: p.chip, child: SizedBox(width: size, height: size)),
        errorWidget: (_, _, _) => tile,
      ),
    );
  }

  String get _icon => switch (item.type) {
    FavoriteType.facility => AppIcons.building,
    FavoriteType.program when item.link?.type == 'sessions' => AppIcons.pool,
    FavoriteType.program => AppIcons.calendar,
    FavoriteType.instructor => AppIcons.user,
    FavoriteType.sportBranch => AppIcons.ball,
    FavoriteType.opportunity => AppIcons.tag,
    _ => AppIcons.heart,
  };

  Color _tile(AppPalette p) => switch (item.type) {
    FavoriteType.facility => p.tile2,
    FavoriteType.program => p.tile3,
    FavoriteType.instructor => p.tile4,
    FavoriteType.sportBranch => p.tile5,
    FavoriteType.opportunity => p.tile1,
    _ => p.tile6,
  };
}

/// Dolu kalp: dokununca favoriden çıkarır (site `FavoriDugmesi`). İşlem sürerken döner gösterge.
class _Heart extends StatelessWidget {
  const _Heart({required this.busy, required this.semanticLabel, required this.onPressed});

  final bool busy;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      // Ad Pressable'ın kendi düğümünde: dış Semantics(excludeSemantics) dokunma eylemini düşürüyordu (WCAG 4.1.2).
      child: Pressable(
        onTap: onPressed,
        circle: true,
        haptic: PressHaptic.light,
        semanticLabel: semanticLabel,
        child: ExcludeSemantics(
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: busy
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.pinkT))
                  : AppIcon(AppIcons.heart, size: 24, color: p.pinkT, fill: p.pinkT),
            ),
          ),
        ),
      ),
    );
  }
}

/// Favori türünün bölüm / sekme adı (çoğul); bilinmeyen tür sunucudaki koduyla.
String favoriteGroupLabel(AppLocalizations l, String type) => switch (type) {
  FavoriteType.facility => l.profileFavoritesGroupFacilities,
  FavoriteType.program => l.profileFavoritesGroupPrograms,
  FavoriteType.instructor => l.profileFavoritesGroupInstructors,
  FavoriteType.sportBranch => l.profileFavoritesGroupSportBranches,
  FavoriteType.opportunity => l.profileFavoritesGroupOpportunities,
  _ => type,
};

/// Favori hedef türünün adı; bilinmeyen tür sunucudaki koduyla.
String favoriteTypeLabel(AppLocalizations l, String type) => switch (type) {
  FavoriteType.facility => l.profileFavoriteTypeFacility,
  FavoriteType.program => l.profileFavoriteTypeProgram,
  FavoriteType.instructor => l.profileFavoriteTypeInstructor,
  FavoriteType.sportBranch => l.profileFavoriteTypeSportBranch,
  FavoriteType.opportunity => l.profileFavoriteTypeOpportunity,
  _ => type,
};
