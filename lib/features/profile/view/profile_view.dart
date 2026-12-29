import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../data/repositories/favorite_repository.dart';
import '../../../data/repositories/firm_repository.dart';
import '../../../data/repositories/interests_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../data/repositories/survey_repository.dart';
import '../../../data/repositories/training_repository.dart';
import '../../../l10n/l10n.dart';
import '../../child_profile/child_access_policy.dart';
import '../../child_profile/child_sign_out_flow.dart';
import '../../child_profile/widgets/child_parent_note.dart' show childAgeGroupLabel;
import '../../faq/widgets/faq_section.dart';
import '../../firm/view_model/firm_entry_view_model.dart';
import '../../training/dues/view_model/dues_entry_view_model.dart';
import '../favorites/view_model/favorites_entry_view_model.dart';
import '../interests/view_model/interests_entry_view_model.dart';
import '../picture/profile_picture_flow.dart';
import '../picture/view_model/profile_picture_view_model.dart';
import '../todo/view_model/profile_todo_view_model.dart';
import '../todo/widgets/profile_todo_card.dart';
import '../view_model/profile_view_model.dart';
import '../widgets/app_info_footer.dart';
import '../widgets/confirm_sheet.dart';
import '../widgets/easy_profile_menu.dart';
import '../widgets/guest_profile.dart';
import '../widgets/profile_header.dart';
import '../widgets/profile_icons.dart';
import '../widgets/profile_layout.dart';
import '../widgets/profile_menu.dart';
import '../widgets/profile_stats_row.dart';

/// I1 · Profil sekmesi. Misafirde kayıt çağrılı varyant gösterilir.
/// Kolay Mod: avatar + ad, ardından en fazla 5 büyük satır; sayaçlar ve rozet vitrini gizli,
/// kalan menü "Daha fazla" altında.
class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final guest = context.select<SessionController, bool>((s) => s.isGuest);
    if (guest) return const GuestProfileBody();
    // Çocuk oturumunda veliye ait satırların uçları (`firma/yetkililigim`, `aidatlarim`, `anket/bekleyenler`, belge ve
    // indirim listeleri, ilgi alanları) hiç istenmez: sunucu 403 döner, satırlar zaten çizilmez ([ChildAccessPolicy]).
    // `create` dinleyemez: erişim bir kez okunur.
    bool open(BuildContext c, String route) => !ChildAccessPolicy.blocks(ChildAccessScope.read(c), route);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ProfileViewModel(sl<ProfileRepository>())..load()),
        // Profil görseli: velinin kodla ya da PIN'le bağladığı çocuk cihazında hiç istenmez (düğme yok).
        ChangeNotifierProvider(create: (c) => createProfilePictureViewModel(enabled: profilePictureAllowed(ChildAccessScope.read(c)))),
        ChangeNotifierProvider(create: (c) => _loadIf(FirmEntryViewModel(sl<FirmRepository>()), open(c, Routes.firmPanel), (vm) => vm.load())),
        ChangeNotifierProvider(
          create: (c) => _loadIf(InterestsEntryViewModel(sl<InterestsRepository>()), open(c, Routes.myInterests), (vm) => vm.load()),
        ),
        ChangeNotifierProvider(create: (_) => FavoritesEntryViewModel(sl<FavoriteRepository>())..load()),
        ChangeNotifierProvider(create: (c) => _loadIf(DuesEntryViewModel(sl<TrainingRepository>()), open(c, Routes.dues), (vm) => vm.load())),
        ChangeNotifierProvider(
          create: (c) => _loadIf(
            ProfileTodoViewModel(sl<ProfileRepository>(), sl<SurveyRepository>()),
            open(c, Routes.surveys),
            (vm) => vm.load(),
          ),
        ),
      ],
      child: const _MemberBody(),
    );
  }
}

T _loadIf<T>(T vm, bool load, Future<void> Function(T vm) run) {
  if (load) unawaited(run(vm));
  return vm;
}

class _MemberBody extends StatelessWidget {
  const _MemberBody();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ProfileViewModel>();
    final picture = context.watch<ProfilePictureViewModel>();
    context.watch<FirmEntryViewModel>(); // "Firma paneli" satırı yetkililik okununca belirir
    context.watch<InterestsEntryViewModel>(); // "İlgi alanlarım" satırı hesaptaki seçim okununca belirir
    context.watch<FavoritesEntryViewModel>(); // "Favorilerim" satırı liste okununca belirir
    context.watch<DuesEntryViewModel>(); // "Aidatlarım" satırı sporcu kaydı ya da onay bekleyen kaydı olana belirir
    final easy = context.easyMode;
    // Çocuk oturumu: veliye ait satırlar ve izni kapalı bölümler çizilmez ([ChildAccessPolicy]); profil değişikliği yok.
    final access = ChildAccessScope.of(context);
    List<ProfileMenuItem> visible(List<ProfileMenuItem> items) => [
      for (final i in items)
        if (!ChildAccessPolicy.blocks(access, i.route)) i,
    ];
    final buanOn = access.allows(ChildPermission.buan);
    return Scaffold(
      body: ProfileBackdrop(
        child: ViewStateBuilder<ProfileOverview>(
          state: vm.state,
          onRetry: vm.load,
          skeleton: (_) => const ProfileSkeleton(),
          builder: (context, data, {required offline}) => RefreshIndicator(
            onRefresh: () => Future.wait([vm.refresh(), if (!access.isChild) context.read<ProfileTodoViewModel>().load()]),
            child: ListView(
              padding: profileTabPadding(context),
              children: [
                ProfileTopBar(onSettings: () => context.push(Routes.settings)),
                if (offline) const OfflineBanner(margin: EdgeInsets.fromLTRB(16, 8, 16, 8)),
                ProfileHeader(
                  user: data.user,
                  // Çocuğun kendi ekranında "Genç üye" / "Minik üye" (sözleşme §4.1); sürekli şerit yok.
                  ageGroupLabel: childAgeGroupLabel(context.l10n, access),
                  editAvatarLabel: profilePictureButtonText(context.l10n, forChild: false, childSession: access.isChild),
                  onEditAvatar: picture.showButton ? () => _editPicture(context, data) : null,
                ),
                // Yanıt bekleyen anket, süresi dolan belge, sonucu beklenen indirim; iş yoksa görünmez. Hepsi veliye ait.
                if (!access.isChild) ProfileTodoCard(large: easy),
                if (easy)
                  EasyProfileMenu(
                    label: context.l10n.profileMenuLabel,
                    primary: visible(_easyItems(context, data)),
                    secondary: visible(_moreItems(context, data)),
                  )
                else ...[
                  // Canlı: sayaçlar `puanlarim`, `profil` ve `firsatlarim`dan; ilçe sırası `buan/lig`, rozetler
                  // `buan/rozetler`'den. Uçları okunamazsa o parça çizilmez.
                  // Sayaçlar ve rozetler BU'AN'dır: çocuk oturumunda BUAN kapalıysa çizilmez.
                  if (buanOn)
                    ProfileStatsRow(
                      stats: data.stats,
                      onBuan: _open(context, access, Routes.points),
                      onEvents: _open(context, access, Routes.applications),
                      onOpportunities: _open(context, access, Routes.myOpportunities, query: 'durum=kullanildi'),
                      onRank: () => context.push(Routes.league),
                    ),
                  if (buanOn && (!ApiConfig.isLive || data.stats.badgesLive))
                    BadgeShowcase(stats: data.stats, onOpen: () => context.push(Routes.badges)),
                  ProfileMenu(label: context.l10n.profileMenuLabel, items: visible(_items(context, data))),
                ],
                const FaqSection(category: FaqCategory.membership),
                const AppInfoFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Tam menü (normal mod). "Fırsatlarım" burada değil; Fırsatlar sekmesinde yaşar.
  List<ProfileMenuItem> _items(BuildContext context, ProfileOverview data) {
    final p = context.palette;
    final l = context.l10n;
    return [
      _applications(context, data),
      ?_dues(context),
      ProfileMenuItem(label: l.profileMenuCoupons, icon: ProfileIcons.coupon, tile: p.tile6, route: Routes.coupons, onTap: _go(context, Routes.coupons)),
      ProfileMenuItem(label: l.profileMenuDiscounts, icon: ProfileIcons.percent, tile: p.tile5, route: Routes.discounts, onTap: _go(context, Routes.discounts)),
      ProfileMenuItem(label: l.profileMenuChildren, icon: ProfileIcons.child, tile: p.tile1, route: Routes.children, onTap: _go(context, Routes.children)),
      // Canlı: başvuru kriterlerinin istediği belgeler (ör. veli izin belgesi) kişiye bağlı yüklenir.
      if (ApiConfig.isLive)
        ProfileMenuItem(label: l.profileMenuDocuments, icon: ProfileIcons.document, tile: p.tile4, route: Routes.documents, onTap: _go(context, Routes.documents)),
      _points(context),
      ..._accountExtras(context),
      ?_firm(context),
      ?_favorites(context),
      _ratings(context),
      _surveys(context, data),
      ?_interests(context),
      ?_support(context),
      _settings(context),
      _legal(context),
      _logout(context),
    ];
  }

  /// Kolay Mod ana satırları: Başvurularım, Kuponlarım, Ayarlar, Destek, Çıkış.
  List<ProfileMenuItem> _easyItems(BuildContext context, ProfileOverview data) {
    final p = context.palette;
    final l = context.l10n;
    return [
      _applications(context, data),
      ProfileMenuItem(label: l.profileMenuCoupons, icon: ProfileIcons.coupon, tile: p.tile6, route: Routes.coupons, onTap: _go(context, Routes.coupons)),
      _settings(context),
      // Çocukta destek talebi yok: aynı yerde yasal metinler (SSS ile).
      _support(context) ?? _legal(context),
      _logout(context),
    ];
  }

  /// Kolay Mod "Daha fazla" satırları.
  List<ProfileMenuItem> _moreItems(BuildContext context, ProfileOverview data) {
    final p = context.palette;
    final l = context.l10n;
    return [
      ?_dues(context),
      ProfileMenuItem(label: l.profileMenuDiscounts, icon: ProfileIcons.percent, tile: p.tile5, route: Routes.discounts, onTap: _go(context, Routes.discounts)),
      ProfileMenuItem(label: l.profileMenuChildren, icon: ProfileIcons.child, tile: p.tile1, route: Routes.children, onTap: _go(context, Routes.children)),
      // Canlı: başvuru kriterlerinin istediği belgeler (ör. veli izin belgesi) kişiye bağlı yüklenir.
      if (ApiConfig.isLive)
        ProfileMenuItem(label: l.profileMenuDocuments, icon: ProfileIcons.document, tile: p.tile4, route: Routes.documents, onTap: _go(context, Routes.documents)),
      _points(context),
      ..._accountExtras(context),
      ?_firm(context),
      ?_favorites(context),
      _ratings(context),
      _surveys(context, data),
      ?_interests(context),
      if (!_isChild(context)) _legal(context),
    ];
  }

  VoidCallback _go(BuildContext context, String route) =>
      () => context.push(route);

  /// Sayaç karosunun hedefi; çocuk oturumunda kapalı ekransa null (karo dokunulmaz).
  VoidCallback? _open(BuildContext context, ChildAccess access, String route, {String? query}) =>
      ChildAccessPolicy.blocks(access, route) ? null : _go(context, query == null ? route : '$route?$query');

  /// Canlıda program memnuniyet anketleri ("N açık" = yanıt bekleyenler); mock tasarımda "Cevapla Kazan" quiz'i.
  ProfileMenuItem _surveys(BuildContext context, ProfileOverview data) {
    final l = context.l10n;
    final open = data.stats.openSurveys;
    return ProfileMenuItem(
      label: l.profileMenuSurveys,
      icon: AppIcons.poll,
      tile: context.palette.tile2,
      badge: open > 0 ? l.profileOpenSurveys(open) : null,
      route: ApiConfig.isLive ? Routes.surveys : Routes.quiz, onTap: _go(context, ApiConfig.isLive ? Routes.surveys : Routes.quiz),
    );
  }

  /// Kayıtta seçilen ilgi alanları (görüntüle / değiştir); fırsatların "Önerilen" sırası bunlara göre. Seçim okunamazsa
  /// (canlıda uç kurulmadan) satır yok.
  ProfileMenuItem? _interests(BuildContext context) => context.read<InterestsEntryViewModel>().visible
      ? ProfileMenuItem(
          label: context.l10n.profileMenuInterests,
          icon: AppIcons.heart,
          tile: context.palette.tile6,
          route: Routes.myInterests, onTap: _go(context, Routes.myInterests),
        )
      : null;

  /// Favori tesis, program, eğitmen ve branşlar (web `hesabim/favoriler`). Liste okunamazsa satır yok.
  ProfileMenuItem? _favorites(BuildContext context) => context.read<FavoritesEntryViewModel>().visible
      ? ProfileMenuItem(
          label: context.l10n.profileMenuFavorites,
          icon: AppIcons.heart,
          tile: context.palette.tile1,
          route: Routes.favorites, onTap: _go(context, Routes.favorites),
        )
      : null;

  /// Sporcu aidatları (web `hesabim/aidatlar`): yalnız eğitmenin kaydettiği sporcusu ya da onay bekleyen kaydı olana.
  /// Etiket: onay bekleyen kayıt önce (yanıtlanmazsa kapanır), yoksa borç.
  ProfileMenuItem? _dues(BuildContext context) {
    final vm = context.read<DuesEntryViewModel>();
    if (!vm.visible) return null;
    return ProfileMenuItem(
      label: context.l10n.aidatTitle,
      icon: AppIcons.wallet,
      tile: context.palette.tile4,
      badge: vm.pendingApprovals > 0
          ? context.l10n.aidatMenuApproval(vm.pendingApprovals)
          : vm.hasDebt
              ? context.l10n.aidatMenuDebt
              : null,
      route: Routes.dues, onTap: _go(context, Routes.dues),
    );
  }

  /// BU'AN görevleri ve program tamamlamadan kazanılan puanlar (bakiye Bursa Hesabı'nda).
  ProfileMenuItem _ratings(BuildContext context) => ProfileMenuItem(
    label: context.l10n.profileMenuRatings,
    icon: AppIcons.sparkle,
    tile: context.palette.tile3,
    route: Routes.ratings, onTap: _go(context, Routes.ratings),
  );

  /// Canlı: öncelik puanı karnesi, sınav sonuçları ve Bursa Hesabı nitelikleri (mock tasarımda karşılığı yok).
  List<ProfileMenuItem> _accountExtras(BuildContext context) {
    if (!ApiConfig.isLive) return const [];
    final p = context.palette;
    final l = context.l10n;
    return [
      ProfileMenuItem(label: l.hsqMenuReportCard, icon: AppIcons.book, tile: p.tile2, route: Routes.reportCard, onTap: _go(context, Routes.reportCard)),
      // Çocuk oturumunda da açık (kendi sonuçları); velide çocuklarının sonuçları da listelenir.
      ProfileMenuItem(label: l.exrTitle, icon: ProfileIcons.document, tile: p.tile5, route: Routes.examResults, onTap: _go(context, Routes.examResults)),
      ProfileMenuItem(label: l.hsqMenuQualifications, icon: AppIcons.cap, tile: p.tile3, route: Routes.qualifications, onTap: _go(context, Routes.qualifications)),
    ];
  }

  ProfileMenuItem _points(BuildContext context) => ProfileMenuItem(
    label: context.l10n.profileMenuPoints,
    icon: AppIcons.trophy,
    tile: context.palette.tile5,
    route: Routes.points, onTap: _go(context, Routes.points),
  );

  /// İş ortağı yetkilisi: kasada QR ve günün kullanımları. Yetkili değilse satır yok.
  ProfileMenuItem? _firm(BuildContext context) => context.read<FirmEntryViewModel>().visible
      ? ProfileMenuItem(
          label: context.l10n.frmPanelTitle,
          icon: AppIcons.building,
          tile: context.palette.tile2,
          route: Routes.firmPanel, onTap: _go(context, Routes.firmPanel),
        )
      : null;

  ProfileMenuItem _applications(BuildContext context, ProfileOverview data) {
    final l = context.l10n;
    final pending = data.stats.pendingPayments;
    return ProfileMenuItem(
      label: l.profileMenuApplications,
      icon: ProfileIcons.applications,
      tile: context.palette.tile3,
      badge: pending > 0 ? l.profilePendingPayments(pending) : null,
      route: Routes.applications, onTap: _go(context, Routes.applications),
    );
  }

  static bool _isChild(BuildContext context) => ChildAccessScope.of(context).isChild;

  /// Destek talepleri veliye ait: çocukta satır yok (SSS ve yasal metinler "Yasal metinler" satırında).
  ProfileMenuItem? _support(BuildContext context) => _isChild(context) ? null : ProfileMenuItem(
    label: context.l10n.profileMenuSupport,
    icon: ProfileIcons.chat,
    tile: context.palette.tile4,
    route: Routes.support, onTap: _go(context, Routes.support),
  );

  ProfileMenuItem _settings(BuildContext context) => ProfileMenuItem(
    label: context.l10n.profileMenuSettings,
    icon: ProfileIcons.sliders,
    tile: context.palette.tile3,
    route: Routes.settings, onTap: _go(context, Routes.settings),
  );

  ProfileMenuItem _legal(BuildContext context) {
    final p = context.palette;
    return ProfileMenuItem(
      // Çocukta hesap silme yok (veliye ait): yalnız yasal metinler.
      label: _isChild(context) ? context.l10n.childMenuLegal : context.l10n.profileMenuLegal,
      icon: ProfileIcons.document,
      tile: p.sf2,
      iconColor: p.ink,
      route: Routes.supportLegal, onTap: _go(context, Routes.supportLegal),
    );
  }

  ProfileMenuItem _logout(BuildContext context) {
    final p = context.palette;
    return ProfileMenuItem(
      // Çocukta "Profilden çık" (site `cocuk.uye.cik`); yetişkinde "Çıkış yap".
      label: _isChild(context) ? context.l10n.childSignOutTitle : context.l10n.profileMenuLogout,
      icon: ProfileIcons.logout,
      tile: p.pinkS,
      iconColor: p.pinkT,
      foreground: p.pinkT,
      onTap: () => _signOut(context),
    );
  }

  /// "Fotoğrafını değiştir": başarıda profil başlığı ve oturum kullanıcısı aynı anda yeni görseli gösterir.
  Future<void> _editPicture(BuildContext context, ProfileOverview data) async {
    final profile = context.read<ProfileViewModel>();
    final session = context.read<SessionController>();
    final picture = context.read<ProfilePictureViewModel>()
      ..onChanged = (p) {
        profile.applyPicture(p.url);
        unawaited(session.updateAvatar(p.url));
      };
    final title = profilePictureButtonText(context.l10n, forChild: false, childSession: ChildAccessScope.read(context).isChild);
    await openProfilePicture(context, picture, title: title, initials: data.user.initials);
  }

  Future<void> _signOut(BuildContext context) async {
    final l = context.l10n;
    // Veli bağlamış çocuk: çıkış ekranı (PIN / "Velimden iste") onay sorusunun yerini tutar; düz çıkış çağrılmaz.
    if (ChildSignOutFlow.needsApproval(ChildAccessScope.read(context))) {
      unawaited(context.push<void>(Routes.childSignOut));
      return;
    }
    final ok = await showConfirmSheet(
      context,
      title: l.profileLogoutTitle,
      message: l.profileLogoutMessage,
      confirmLabel: l.profileMenuLogout,
    );
    if (!ok || !context.mounted) return;
    final vm = context.read<ProfileViewModel>();
    final session = context.read<SessionController>();
    final router = GoRouter.of(context);
    switch (await vm.signOut(session)) {
      case SignOutOutcome.signedOut:
        router.go(Routes.welcome);
      case SignOutOutcome.approvalRequired:
        // Sunucu onaylı çıkış istedi (erişim eskiydi): oturum açık, çıkış ekranı açılır.
        unawaited(router.push<void>(Routes.childSignOut));
    }
  }
}
