import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/favorite.dart';
import '../../../../data/repositories/favorite_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../home/home_links.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/favorites_view_model.dart';

/// Profil › Favorilerim (`/profil/favorilerim`; web `hesabim/favoriler`). Ad, uygulamada sayfası varsa (tesis, program,
/// havuz programı) dokununca oraya açılır; yayında olmayan hedefte ve sayfası olmayan türde (eğitmen, branş) düz metin.
/// "Kaldır" sunucuda hemen favoriden çıkarır, alttaki "Geri al" yeniden ekler.
class FavoritesView extends StatelessWidget {
  const FavoritesView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => FavoritesViewModel(sl<FavoriteRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FavoritesViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.profileMenuFavorites),
          Expanded(
            child: ViewStateBuilder<List<FavoriteItem>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [72, 72, 72]),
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
              builder: (context, items, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
                    for (final f in items) _FavoriteTile(key: ValueKey(f.id), item: f),
                  ],
                ),
              ),
            ),
          ),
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
    final open = route == null || isHiddenRoute(route) ? null : () => openRoute(context, route);
    final name = item.name;
    final type = favoriteTypeLabel(l, item.type);
    final date = item.createdAt;
    final subtitle = [
      type,
      if (date != null) ProfileFmt.dayMonthYear(date, Localizations.localeOf(context).languageCode),
    ].join(' · ');
    final radius = BorderRadius.circular(AppRadii.tile);
    final body = Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: easy ? 48 : 42,
            height: easy ? 48 : 42,
            decoration: BoxDecoration(color: _tile(p), borderRadius: BorderRadius.circular(14)),
            alignment: Alignment.center,
            child: AppIcon(_icon, size: easy ? 24 : 20, color: p.onTile, strokeWidth: 2.2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name ?? l.profileFavoritesUnavailable,
                  style: AppTypography.body(easy ? 17 : 15, weight: FontWeight.w900, color: name == null ? p.mut : p.ink),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTypography.body(easy ? 14 : 12, color: p.mut)),
              ],
            ),
          ),
          if (open != null) AppIcon(AppIcons.chevronRight, size: 18, color: p.mut),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: p.sf, borderRadius: radius),
      child: Row(
        children: [
          Expanded(
            child: open == null
                ? Semantics(container: true, child: body)
                : Pressable(
                    onTap: open,
                    borderRadius: radius,
                    semanticLabel: [name ?? l.profileFavoritesUnavailable, subtitle].join(', '),
                    child: ExcludeSemantics(child: body),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: AppButton.text(
              label: l.profileFavoritesRemove,
              expand: false,
              busy: vm.busy == item.id,
              semanticLabel: name == null ? l.profileFavoritesRemoveUnnamed : l.profileFavoritesRemoveNamed(name),
              onPressed: vm.busy != null ? null : () => _remove(context),
            ),
          ),
        ],
      ),
    );
  }

  String get _icon => switch (item.type) {
    FavoriteType.facility => AppIcons.building,
    FavoriteType.program when item.link?.type == 'sessions' => AppIcons.pool,
    FavoriteType.program => AppIcons.calendar,
    FavoriteType.instructor => AppIcons.user,
    FavoriteType.sportBranch => AppIcons.ball,
    _ => AppIcons.heart,
  };

  Color _tile(AppPalette p) => switch (item.type) {
    FavoriteType.facility => p.tile2,
    FavoriteType.program => p.tile3,
    FavoriteType.instructor => p.tile4,
    FavoriteType.sportBranch => p.tile5,
    _ => p.tile6,
  };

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
          // Eylemli snackbar varsayılan olarak hiç kapanmaz: süre dolunca kapanır, çarpıyla da kapatılır.
          persist: false,
          showCloseIcon: true,
          duration: const Duration(seconds: 6),
        ),
      );
  }

  static void _snack(ScaffoldMessengerState messenger, String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Favori hedef türünün adı; bilinmeyen tür sunucudaki koduyla.
String favoriteTypeLabel(AppLocalizations l, String type) => switch (type) {
  FavoriteType.facility => l.profileFavoriteTypeFacility,
  FavoriteType.program => l.profileFavoriteTypeProgram,
  FavoriteType.instructor => l.profileFavoriteTypeInstructor,
  FavoriteType.sportBranch => l.profileFavoriteTypeSportBranch,
  _ => type,
};
