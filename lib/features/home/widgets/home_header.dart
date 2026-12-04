import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_feed.dart';
import '../../../l10n/l10n.dart';
import '../view_model/home_view_model.dart';
import 'home_soon.dart';

/// Keşfet başlığı: avatar · selam + ad · BUAN çipi · seri çipi · zil.
/// Seri çipi yalnız geniş ekranda ([streakMinWidth]) çizilir: dar ekranda ad sığmıyordu (UX incelemesi).
/// Canlıda puan backend'i gelene dek BUAN çipi yerine "Yakında" çipi ([HomeSoonWalletChip]).
/// Selam ve ad kesilmez: yer darsa önce biraz küçülür ([helloMinScale], [nameMinScale]); yine sığmazsa (dar ekran,
/// büyük yazı / Kolay Mod, uzun ad) avatarın altına, kendi satırına iner. Avatar, çip ve zil üst satırda yerinde kalır.
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.feed, required this.greeting, this.topInset, this.large = false});

  final HomeFeed feed;
  final HomeGreeting greeting;

  /// null → güvenli alan + 12 (tasarım 56 px).
  final double? topInset;

  /// Kolay Mod: büyük selam (16 / 28 px).
  final bool large;

  /// Seri çipinin de sığdığı en dar ekran (adın en az ~90 px'i kalır).
  static const streakMinWidth = 406.0;

  /// Selamın ve adın avatarla çip arasına sığmak için küçülebileceği en küçük ölçek; daha da küçülmesi
  /// gerekirse alt satıra inerler.
  static const helloMinScale = .8, nameMinScale = .75;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // TODO(varsayım): Misafirde (user null) ad yerine "Gezgin" gösterilir, BUAN çipi gizlenir.
    final user = feed.user;
    final wallet = feed.wallet;
    final showStreak = wallet != null && wallet.streak > 0 && !large && MediaQuery.sizeOf(context).width >= streakMinWidth;
    final hello = switch (greeting) {
      HomeGreeting.morning => l.homeGreetingMorning,
      HomeGreeting.day => l.homeGreetingDay,
      HomeGreeting.evening => l.homeGreetingEvening,
      HomeGreeting.night => l.homeGreetingNight,
    };
    final name = user?.firstName ?? l.homeGuestName;
    final helloStyle = AppTypography.body(large ? 16 : 13, color: p.mut);
    final nameStyle = AppTypography.display(large ? 28 : 22, color: p.ink);
    // Karar en uzun selama göre verilir: başlık günün saatine göre tek satırla iki satır arasında gidip gelmez.
    final greetings = [l.homeGreetingMorning, l.homeGreetingDay, l.homeGreetingEvening, l.homeGreetingNight];
    final titleMinWidth = math.max(
      greetings.map((g) => UnbrokenText.minWidthOf(context, g, style: helloStyle, maxLines: 1, minScale: helloMinScale)).reduce(math.max),
      UnbrokenText.minWidthOf(context, name, style: nameStyle, maxLines: 1, minScale: nameMinScale),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, topInset ?? MediaQuery.paddingOf(context).top + 12, 20, 0),
      child: _HeaderLayout(
        titleMinWidth: titleMinWidth,
        // Alt satıra inen selam soldaki pembe blobun üstüne düşer; gri (mut) orada okunmaz (1.8:1), adla aynı renk okunur.
        // Kolay Modda blob yok.
        stackedTitleColor: large ? null : p.ink,
        leading: _Avatar(initials: user == null ? null : HomeViewModel.initialsOf(user)),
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
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (wallet != null) ...[
              BuanBalanceChip(balance: wallet.balance, onTap: () => context.go(Routes.buan)),
              if (showStreak) ...[
                const SizedBox(width: 8),
                StreakChip(days: wallet.streak, onTap: () => context.go(Routes.buan)),
              ],
              const SizedBox(width: 10),
            ] else if (HomeViewModel.walletSoon(feed)) ...[
              const HomeSoonWalletChip(),
              const SizedBox(width: 10),
            ],
            AppIconButton(
              icon: AppIcons.bell,
              semanticLabel: l.homeNotificationsSemantics(feed.unreadCount),
              background: p.sf,
              shadow: true,
              badge: feed.unreadCount > 0,
              onPressed: () => context.push(Routes.notifications),
            ),
          ],
        ),
      ),
    );
  }
}

/// [leading] · [title] · [trailing] tek satırda; [title] aralarında en az [titleMinWidth] bulamazsa [leading] ve
/// [trailing] üst satırda yerinde kalır, [title] altlarına tam genişlikte iner.
class _HeaderLayout extends MultiChildRenderObjectWidget {
  _HeaderLayout({
    required this.titleMinWidth,
    required this.stackedTitleColor,
    required Widget leading,
    required Widget title,
    required Widget trailing,
  }) : super(children: [leading, title, trailing]);

  final double titleMinWidth;

  /// Alt satıra inen [title] bu tek renkle boyanır (null → kendi renkleriyle).
  final Color? stackedTitleColor;

  @override
  _RenderHeaderLayout createRenderObject(BuildContext context) => _RenderHeaderLayout(
        titleMinWidth: titleMinWidth,
        stackedTitleColor: stackedTitleColor,
        textDirection: Directionality.of(context),
      );

  @override
  void updateRenderObject(BuildContext context, _RenderHeaderLayout renderObject) => renderObject
    ..titleMinWidth = titleMinWidth
    ..stackedTitleColor = stackedTitleColor
    ..textDirection = Directionality.of(context);
}

class _HeaderSlot extends ContainerBoxParentData<RenderBox> {}

class _RenderHeaderLayout extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _HeaderSlot>, RenderBoxContainerDefaultsMixin<RenderBox, _HeaderSlot> {
  _RenderHeaderLayout({required double titleMinWidth, required Color? stackedTitleColor, required TextDirection textDirection})
      : _titleMinWidth = titleMinWidth,
        _stackedTitleColor = stackedTitleColor,
        _textDirection = textDirection;

  /// Avatar ile selam, selam ile çip arası; alt satıra inen selamın üst boşluğu.
  static const _gapLead = 12.0, _gapTrail = 10.0, _gapBelow = 10.0;

  double _titleMinWidth;
  set titleMinWidth(double v) {
    if (v == _titleMinWidth) return;
    _titleMinWidth = v;
    markNeedsLayout();
  }

  Color? _stackedTitleColor;
  set stackedTitleColor(Color? v) {
    if (v == _stackedTitleColor) return;
    _stackedTitleColor = v;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  /// Son yerleşimde [title] alt satırda mı.
  bool _stacked = false;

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

  RenderBox get _lead => firstChild!;
  RenderBox get _title => childAfter(firstChild!)!;
  RenderBox get _trail => lastChild!;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HeaderSlot) child.parentData = _HeaderSlot();
  }

  /// Selamın avatarla çip arasında bulacağı genişlik.
  static double _beside(double width, double lead, double trail) => math.max(0.0, width - lead - _gapLead - _gapTrail - trail);

  /// Yerleşim: boyut, alt satır mı, çocukların konumları ve kısıtları (çocuk sırasıyla). [layoutChild] gerçek ya da
  /// kuru ölçüm.
  ({Size size, bool stacked, List<Offset> offsets, List<BoxConstraints> constraints}) _solve(
    BoxConstraints c,
    ChildLayouter layoutChild,
  ) {
    final loose = BoxConstraints(maxWidth: c.maxWidth);
    final lead = layoutChild(_lead, loose);
    final trail = layoutChild(_trail, loose);
    final width = c.maxWidth.isFinite
        ? c.maxWidth
        : lead.width + _gapLead + _title.getMaxIntrinsicWidth(double.infinity) + _gapTrail + trail.width;
    final beside = _beside(width, lead.width, trail.width);
    final stacked = _titleMinWidth > beside;
    final titleConstraints = BoxConstraints(maxWidth: stacked ? width : beside);
    final title = layoutChild(_title, titleConstraints);
    final rowH = math.max(math.max(lead.height, trail.height), stacked ? 0.0 : title.height);
    double x(double left, double w) => _textDirection == TextDirection.ltr ? left : width - left - w;
    return (
      size: c.constrain(Size(width, stacked ? rowH + _gapBelow + title.height : rowH)),
      stacked: stacked,
      offsets: [
        Offset(x(0, lead.width), (rowH - lead.height) / 2),
        if (stacked)
          Offset(x(0, title.width), rowH + _gapBelow)
        else
          Offset(x(lead.width + _gapLead, title.width), (rowH - title.height) / 2),
        Offset(x(width - trail.width, trail.width), (rowH - trail.height) / 2),
      ],
      constraints: [loose, titleConstraints, loose],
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
    var child = firstChild;
    var i = 0;
    while (child != null) {
      final d = child.getDryBaseline(solved.constraints[i], baseline);
      if (d != null) highest = math.min(highest ?? double.infinity, d + solved.offsets[i].dy);
      child = childAfter(child);
      i++;
    }
    return highest;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => defaultComputeDistanceToHighestActualBaseline(baseline);

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
        _lead.getMinIntrinsicWidth(height) + _gapLead + _trail.getMinIntrinsicWidth(height),
        _title.getMinIntrinsicWidth(height),
      );

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _lead.getMaxIntrinsicWidth(height) +
      _gapLead +
      _title.getMaxIntrinsicWidth(height) +
      _gapTrail +
      _trail.getMaxIntrinsicWidth(height);

  double _intrinsicHeight(double width, double Function(RenderBox child, double width) heightOf) {
    final leadW = _lead.getMaxIntrinsicWidth(double.infinity);
    final trailW = _trail.getMaxIntrinsicWidth(double.infinity);
    final beside = _beside(width, leadW, trailW);
    final stacked = _titleMinWidth > beside;
    final rowH = math.max(heightOf(_lead, leadW), heightOf(_trail, trailW));
    final titleH = heightOf(_title, stacked ? width : beside);
    return stacked ? rowH + _gapBelow + titleH : math.max(rowH, titleH);
  }

  @override
  double computeMinIntrinsicHeight(double width) => _intrinsicHeight(width, (c, w) => c.getMinIntrinsicHeight(w));

  @override
  double computeMaxIntrinsicHeight(double width) => _intrinsicHeight(width, (c, w) => c.getMaxIntrinsicHeight(w));

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_recolor) {
      _recolorLayer.layer = null;
      defaultPaint(context, offset);
      return;
    }
    var child = firstChild;
    while (child != null) {
      final at = offset + (child.parentData! as _HeaderSlot).offset;
      if (child == _title) {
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
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void dispose() {
    _recolorLayer.layer = null;
    super.dispose();
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials});

  final String? initials;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: context.l10n.homeProfileSemantics,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => context.go(Routes.profile),
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.yelS,
            shape: BoxShape.circle,
            border: Border.all(color: p.yel, width: 2),
          ),
          child: initials == null || initials!.isEmpty
              ? AppIcon(AppIcons.user, size: 22, color: p.ink)
              : Text(initials!, style: AppTypography.display(18, color: p.ink, height: 1)),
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
      child: Semantics(
        button: true,
        label: hint,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () => context.push(Routes.search),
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
