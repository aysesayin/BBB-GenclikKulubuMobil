import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/routes.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_feed.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../l10n/l10n.dart';
import '../../buan/points/buan_points_builder.dart';
import '../../notifications/widgets/notification_bell.dart';
import '../view_model/home_view_model.dart';

/// Keşfet başlığı: avatar · selam + ad · BUAN çipi · seri çipi · zil.
/// Seri çipi dar ekranda da çizilir (10 Ara 2026, tasarımdaki gibi); yalnız ad onunla sığmıyorsa başlıktan çekilir
/// (11 Ara 2026: ad alt satıra inmesin diye). Kolay Modda seri çipi yok.
/// BUAN çipi her sayfanın gösterdiği ortak puanı gösterir ([BuanPointsBuilder]; hediye bakiyesi ya da `puanlarim`
/// toplamı), ortak puan henüz yoksa akıştaki puanı; ikisi de yoksa çip çizilmez. Hesaba henüz yüklenmemiş puan için
/// ayrı şerit yok (28 Ara 2026). Seri çipi `buan/seri`'den ([HomeFeed.streak]); seri 0 iken de "0" ile çizilir, okunamazsa
/// çizilmez.
/// Selam ve ad avatarın yanında, tek satırda kalır (11 Ara 2026): yer darsa önce küçülür ([helloMinScale],
/// [nameMinScale]), seri çipi çekilir, yine sığmazsa "…" ile kısalır. Kolay Modda sığmayan başlık (ya da normal modda
/// yanında hiç yer kalmazsa) avatarın altına, kendi satırına iner; avatar, çip ve zil üst satırda yerinde kalır.
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.feed, required this.greeting, this.topInset, this.large = false});

  final HomeFeed feed;
  final HomeGreeting greeting;

  /// null → güvenli alan + 12 (tasarım 56 px).
  final double? topInset;

  /// Kolay Mod: büyük selam (16 / 28 px).
  final bool large;

  /// Selamın ve adın avatarla çip arasına sığmak için küçülebileceği en küçük ölçek; daha da küçülmesi
  /// gerekirse "…" ile kısalırlar (Kolay Modda alt satıra inerler).
  static const helloMinScale = .7, nameMinScale = .65;

  @override
  Widget build(BuildContext context) => BuanPointsBuilder(
        // Akış her yeniden geldiğinde (açılış, görev sonrası, aşağı çekip yenileme) puan da tazelenir.
        refreshKey: feed,
        builder: (context, points) => _build(context, points.balance, points.pending),
      );

  Widget _build(BuildContext context, int? sharedBalance, int pending) {
    final p = context.palette;
    final l = context.l10n;
    // TODO(varsayım): Misafirde (user null) ad yerine "Gezgin" gösterilir, BUAN çipi gizlenir.
    final user = feed.user;
    final wallet = feed.wallet;
    // Çocuk oturumunda BUAN kapalıysa puan, seri ve bekleyen puan şeridi çizilmez.
    final buanOn = ChildAccessScope.of(context).allows(ChildPermission.buan);
    final balance = buanOn ? (user == null ? null : sharedBalance) ?? wallet?.balance : null;
    final streakFits = !large && buanOn;
    // Seri cüzdandan bağımsız: canlıda [HomeFeed.wallet] yalnız puanı taşır (seri 0); seri `buan/seri`'den
    // ([HomeFeed.streak]) okunur. Okunan seri 0 olsa da çip çizilir ("0", 15 Ara 2026); okunamayan çip çizilmez.
    // Cüzdandaki seri yalnız mock `/home` akışında dolu: orada 0, canlıdaki boş cüzdanla karışmasın diye sayılmaz.
    final walletStreak = wallet?.streak ?? 0;
    final streak = feed.streak ?? (walletStreak > 0 ? walletStreak : null);
    final showStreak = streak != null && streakFits;
    final hello = switch (greeting) {
      HomeGreeting.morning => l.homeGreetingMorning,
      HomeGreeting.day => l.homeGreetingDay,
      HomeGreeting.evening => l.homeGreetingEvening,
      HomeGreeting.night => l.homeGreetingNight,
    };
    final name = user?.firstName ?? l.homeGuestName;
    final helloStyle = AppTypography.body(large ? 16 : 13, color: p.mut);
    final nameStyle = AppTypography.display(large ? 28 : 22, color: p.ink);
    // Karar en uzun selama göre verilir: başlık günün saatine göre seri çipiyle çipsiz arasında gidip gelmez.
    final greetings = [l.homeGreetingMorning, l.homeGreetingDay, l.homeGreetingEvening, l.homeGreetingNight];
    final titleMinWidth = math.max(
      greetings.map((g) => UnbrokenText.minWidthOf(context, g, style: helloStyle, maxLines: 1, minScale: helloMinScale)).reduce(math.max),
      UnbrokenText.minWidthOf(context, name, style: nameStyle, maxLines: 1, minScale: nameMinScale),
    );
    final header = _HeaderLayout(
      titleMinWidth: titleMinWidth,
      // Normal modda başlık alt satıra yalnız yanında okunur bir parça bile kalmazsa iner; Kolay Modda sığmazsa iner.
      stackBelow: large ? titleMinWidth : _RenderHeaderLayout.minBeside,
      // Alt satıra inen selam soldaki pembe blobun üstüne düşer; gri (mut) orada okunmaz (1.8:1), adla aynı renk okunur.
      // Kolay Modda blob yok.
      stackedTitleColor: large ? null : p.ink,
      leading: _Avatar(
        initials: user == null ? null : HomeViewModel.initialsOf(user),
        // Görsel oturumdan: Profil'de değişince başlık da hemen yenilenir (site üst menüsü gibi).
        url: user == null ? null : context.select<SessionController?, String?>((s) => s?.user?.avatarUrl),
      ),
      title: Semantics(
        header: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            UnbrokenText(hello, maxLines: 1, overflow: TextOverflow.ellipsis, minScale: helloMinScale, style: helloStyle),
            UnbrokenText(name, maxLines: 1, overflow: TextOverflow.ellipsis, minScale: nameMinScale, style: nameStyle),
          ],
        ),
      ),
      wallet: balance != null
          ? BuanBalanceChip(balance: balance, onTap: () => context.go(Routes.buan))
          : const SizedBox.shrink(),
      streak: showStreak
          ? StreakChip(days: streak, onTap: () => context.go(Routes.buan))
          : const SizedBox.shrink(),
      bell: NotificationBell(fallbackCount: feed.unreadCount, background: p.sf),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, topInset ?? MediaQuery.paddingOf(context).top + 12, 20, 0),
      // Şerit gelip gidince başlık yeniden kurulmasın diye ağaç hep aynı (Column).
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
        ],
      ),
    );
  }
}

/// [leading] · [title] · [wallet] · [streak] · [bell] tek satırda. Boş çip yerine `SizedBox.shrink()` verilir.
/// [title] aralarında en az [titleMinWidth] bulamazsa önce [streak] çekilir (çizilmez, dokunulmaz, okunmaz); yine de
/// yanında [stackBelow]'dan az yer kalırsa [title] avatarla çiplerin altına, tam genişlikte iner. Arada kalırsa
/// [title] bulduğu yere küçülerek / "…" ile sığar.
class _HeaderLayout extends MultiChildRenderObjectWidget {
  _HeaderLayout({
    required this.titleMinWidth,
    required this.stackBelow,
    required this.stackedTitleColor,
    required Widget leading,
    required Widget title,
    required Widget wallet,
    required Widget streak,
    required Widget bell,
  }) : super(children: [leading, title, wallet, streak, bell]);

  final double titleMinWidth;
  final double stackBelow;

  /// Alt satıra inen [title] bu tek renkle boyanır (null → kendi renkleriyle).
  final Color? stackedTitleColor;

  @override
  _RenderHeaderLayout createRenderObject(BuildContext context) => _RenderHeaderLayout(
    titleMinWidth: titleMinWidth,
    stackBelow: stackBelow,
    stackedTitleColor: stackedTitleColor,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(BuildContext context, _RenderHeaderLayout renderObject) => renderObject
    ..titleMinWidth = titleMinWidth
    ..stackBelow = stackBelow
    ..stackedTitleColor = stackedTitleColor
    ..textDirection = Directionality.of(context);
}

class _HeaderSlot extends ContainerBoxParentData<RenderBox> {}

typedef _Solved = ({Size size, bool stacked, bool streakShown, List<Offset> offsets, List<BoxConstraints> constraints});

class _RenderHeaderLayout extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _HeaderSlot>, RenderBoxContainerDefaultsMixin<RenderBox, _HeaderSlot> {
  _RenderHeaderLayout({
    required double titleMinWidth,
    required double stackBelow,
    required Color? stackedTitleColor,
    required TextDirection textDirection,
  }) : _titleMinWidth = titleMinWidth,
       _stackBelow = stackBelow,
       _stackedTitleColor = stackedTitleColor,
       _textDirection = textDirection;

  /// Avatar ile selam, selam ile çip arası; çipler arası; çip ile zil arası; alt satıra inen selamın üst boşluğu.
  static const _gapLead = 12.0, _gapTrail = 10.0, _gapChip = 8.0, _gapBell = 10.0, _gapBelow = 10.0;

  /// Normal modda başlığın avatarın yanında kalması için gereken en az yer (kısalmış ad "Ay…" okunur).
  static const minBeside = 40.0;

  double _titleMinWidth;
  set titleMinWidth(double v) {
    if (v == _titleMinWidth) return;
    _titleMinWidth = v;
    markNeedsLayout();
  }

  double _stackBelow;
  set stackBelow(double v) {
    if (v == _stackBelow) return;
    _stackBelow = v;
    markNeedsLayout();
  }

  Color? _stackedTitleColor;
  set stackedTitleColor(Color? v) {
    if (v == _stackedTitleColor) return;
    _stackedTitleColor = v;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  /// Son yerleşimde [title] alt satırda mı; seri çipi çiziliyor mu.
  bool _stacked = false, _streakShown = true;

  bool get _recolor => _stacked && _stackedTitleColor != null;

  final _recolorLayer = LayerHandle<ColorFilterLayer>();

  @override
  bool get alwaysNeedsCompositing => _recolor;

  TextDirection _textDirection;
  set textDirection(TextDirection v) {
    if (v == _textDirection) return;
    _textDirection = v;
    markNeedsLayout();
  }

  List<RenderBox> get _children => getChildrenAsList();
  RenderBox get _lead => _children[0];
  RenderBox get _title => _children[1];
  RenderBox get _wallet => _children[2];
  RenderBox get _streak => _children[3];
  RenderBox get _bell => _children[4];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HeaderSlot) child.parentData = _HeaderSlot();
  }

  /// Sağdaki blok genişliği ve çiplerin blok içindeki sol konumları (cüzdan, seri, zil).
  static ({double width, double wallet, double streak, double bell}) _trail(double wallet, double streak, double bell, bool withStreak) {
    final s = withStreak ? streak : 0.0;
    var x = 0.0;
    final walletX = x;
    x += wallet;
    if (wallet > 0 && s > 0) x += _gapChip;
    final streakX = x;
    x += s;
    if (wallet > 0 || s > 0) x += _gapBell;
    return (width: x + bell, wallet: walletX, streak: streakX, bell: x);
  }

  /// Selamın avatarla çip arasında bulacağı genişlik.
  static double _beside(double width, double lead, double trail) => math.max(0.0, width - lead - _gapLead - _gapTrail - trail);

  /// Seri çipi kalsın mı, başlık alt satıra insin mi.
  ({bool streak, bool stacked}) _decide(double width, double lead, double fullTrail, double compactTrail) {
    if (_titleMinWidth <= _beside(width, lead, fullTrail)) return (streak: true, stacked: false);
    return (streak: false, stacked: _stackBelow > _beside(width, lead, compactTrail));
  }

  /// Yerleşim: boyut, alt satır mı, seri çipi çiziliyor mu, çocukların konumları ve kısıtları (çocuk sırasıyla).
  /// [layoutChild] gerçek ya da kuru ölçüm.
  _Solved _solve(BoxConstraints c, ChildLayouter layoutChild) {
    final loose = BoxConstraints(maxWidth: c.maxWidth);
    final lead = layoutChild(_lead, loose);
    final wallet = layoutChild(_wallet, loose);
    final streak = layoutChild(_streak, loose);
    final bell = layoutChild(_bell, loose);
    final full = _trail(wallet.width, streak.width, bell.width, true);
    final compact = _trail(wallet.width, streak.width, bell.width, false);
    final width = c.maxWidth.isFinite
        ? c.maxWidth
        : lead.width + _gapLead + _title.getMaxIntrinsicWidth(double.infinity) + _gapTrail + full.width;
    final d = _decide(width, lead.width, full.width, compact.width);
    final trail = d.streak ? full : compact;
    final beside = _beside(width, lead.width, trail.width);
    final titleConstraints = BoxConstraints(maxWidth: d.stacked ? width : beside);
    final title = layoutChild(_title, titleConstraints);
    final trailH = math.max(math.max(wallet.height, bell.height), d.streak ? streak.height : 0.0);
    final rowH = math.max(math.max(lead.height, trailH), d.stacked ? 0.0 : title.height);
    double x(double left, double w) => _textDirection == TextDirection.ltr ? left : width - left - w;
    final trailLeft = width - trail.width;
    Offset chip(double left, Size s) => Offset(x(trailLeft + left, s.width), (rowH - s.height) / 2);
    return (
      size: c.constrain(Size(width, d.stacked ? rowH + _gapBelow + title.height : rowH)),
      stacked: d.stacked,
      streakShown: d.streak,
      offsets: [
        Offset(x(0, lead.width), (rowH - lead.height) / 2),
        if (d.stacked)
          Offset(x(0, title.width), rowH + _gapBelow)
        else
          Offset(x(lead.width + _gapLead, title.width), (rowH - title.height) / 2),
        chip(trail.wallet, wallet),
        chip(trail.streak, streak),
        chip(trail.bell, bell),
      ],
      constraints: [loose, titleConstraints, loose, loose, loose],
    );
  }

  @override
  void performLayout() {
    final solved = _solve(constraints, ChildLayoutHelper.layoutChild);
    size = solved.size;
    if (solved.stacked != _stacked) {
      _stacked = solved.stacked;
      markNeedsCompositingBitsUpdate();
    }
    if (solved.streakShown != _streakShown) {
      _streakShown = solved.streakShown;
      markNeedsSemanticsUpdate();
    }
    var child = firstChild;
    for (final offset in solved.offsets) {
      (child!.parentData! as _HeaderSlot).offset = offset;
      child = childAfter(child);
    }
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) => _solve(constraints, ChildLayoutHelper.dryLayoutChild).size;

  @override
  double? computeDryBaseline(covariant BoxConstraints constraints, TextBaseline baseline) {
    final solved = _solve(constraints, ChildLayoutHelper.dryLayoutChild);
    double? highest;
    final children = _children;
    for (var i = 0; i < children.length; i++) {
      if (i == 3 && !solved.streakShown) continue;
      final d = children[i].getDryBaseline(solved.constraints[i], baseline);
      if (d != null) highest = math.min(highest ?? double.infinity, d + solved.offsets[i].dy);
    }
    return highest;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => defaultComputeDistanceToHighestActualBaseline(baseline);

  double _trailWidth(double Function(RenderBox child) widthOf, bool withStreak) =>
      _trail(widthOf(_wallet), widthOf(_streak), widthOf(_bell), withStreak).width;

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    _lead.getMinIntrinsicWidth(height) + _gapLead + _trailWidth((c) => c.getMinIntrinsicWidth(height), false),
    _title.getMinIntrinsicWidth(height),
  );

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _lead.getMaxIntrinsicWidth(height) +
      _gapLead +
      _title.getMaxIntrinsicWidth(height) +
      _gapTrail +
      _trailWidth((c) => c.getMaxIntrinsicWidth(height), true);

  double _intrinsicHeight(double width, double Function(RenderBox child, double width) heightOf) {
    double w(RenderBox c) => c.getMaxIntrinsicWidth(double.infinity);
    final leadW = w(_lead);
    final full = _trailWidth(w, true), compact = _trailWidth(w, false);
    final d = _decide(width, leadW, full, compact);
    final beside = _beside(width, leadW, d.streak ? full : compact);
    final rowH = [
      heightOf(_lead, leadW),
      heightOf(_wallet, w(_wallet)),
      if (d.streak) heightOf(_streak, w(_streak)),
      heightOf(_bell, w(_bell)),
    ].reduce(math.max);
    final titleH = heightOf(_title, d.stacked ? width : beside);
    return d.stacked ? rowH + _gapBelow + titleH : math.max(rowH, titleH);
  }

  @override
  double computeMinIntrinsicHeight(double width) => _intrinsicHeight(width, (c, w) => c.getMinIntrinsicHeight(w));

  @override
  double computeMaxIntrinsicHeight(double width) => _intrinsicHeight(width, (c, w) => c.getMaxIntrinsicHeight(w));

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_recolor) _recolorLayer.layer = null;
    var child = firstChild;
    while (child != null) {
      final at = offset + (child.parentData! as _HeaderSlot).offset;
      if (child == _streak && !_streakShown) {
        // Seri çipi başlığa yer açmak için çekildi.
      } else if (child == _title && _recolor) {
        final title = child;
        _recolorLayer.layer = context.pushColorFilter(
          at,
          ColorFilter.mode(_stackedTitleColor!, BlendMode.srcIn),
          (context, offset) => context.paintChild(title, offset),
          oldLayer: _recolorLayer.layer,
        );
      } else {
        context.paintChild(child, at);
      }
      child = childAfter(child);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    var child = lastChild;
    while (child != null) {
      final parentData = child.parentData! as _HeaderSlot;
      if (child != _streak || _streakShown) {
        final hit = result.addWithPaintOffset(
          offset: parentData.offset,
          position: position,
          hitTest: (result, transformed) => child!.hitTest(result, position: transformed),
        );
        if (hit) return true;
      }
      child = parentData.previousSibling;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    visitChildren((child) {
      if (child != _streak || _streakShown) visitor(child);
    });
  }

  @override
  void dispose() {
    _recolorLayer.layer = null;
    super.dispose();
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials, this.url});

  final String? initials;

  /// Profil görseli (Bursa Hesabı); yoksa, yüklenirken ve yüklenemezse baş harfler.
  final String? url;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final Widget fallback = initials == null || initials!.isEmpty
        ? AppIcon(AppIcons.user, size: 22, color: p.ink)
        // Büyük yazıda baş harfler daireye sığacak kadar küçülür (WCAG 1.4.4).
        : Padding(
            padding: const EdgeInsets.all(6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(initials!, style: AppTypography.display(18, color: p.ink, height: 1)),
            ),
          );
    return Pressable(
      onTap: () => context.go(Routes.profile),
      scale: PressScale.small,
      circle: true,
      semanticLabel: context.l10n.homeProfileSemantics,
      child: ExcludeSemantics(
        child: Container(
          width: AppSpacing.minTouch,
          height: AppSpacing.minTouch,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.yelS,
            shape: BoxShape.circle,
            border: Border.all(color: p.yel, width: 2),
          ),
          child: switch (url) {
            final url? when url.isNotEmpty => ClipOval(
              child: CachedNetworkImage(
                imageUrl: url,
                width: AppSpacing.minTouch,
                height: AppSpacing.minTouch,
                fit: BoxFit.cover,
                memCacheWidth: (2 * AppSpacing.minTouch * MediaQuery.devicePixelRatioOf(context)).round(),
                placeholder: (_, _) => Center(child: fallback),
                errorWidget: (_, _, _) => Center(child: fallback),
              ),
            ),
            _ => fallback,
          },
        ),
      ),
    );
  }
}

/// "Fırsat, etkinlik, yer ara…" — dokununca Arama ekranı açılır. Kolay Mod: 56 px.
class HomeSearchField extends StatelessWidget {
  const HomeSearchField({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hint = context.l10n.homeSearchHint;
    final h = context.easyMode ? 56.0 : 48.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Pressable(
        onTap: () => context.push(Routes.search),
        borderRadius: BorderRadius.circular(h / 2),
        semanticLabel: hint,
        child: ExcludeSemantics(
          child: Container(
            height: h,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(h / 2), boxShadow: p.cardShadow),
            child: Row(
              children: [
                AppIcon(AppIcons.search, size: 20, color: p.mut),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(15, weight: FontWeight.w600, color: p.mut),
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
