import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';

/// Her oyunun ortak çerçevesi: geri + başlık (+ küçük alt başlık) + sağda eylemler ve "?" düğmesi, aynı zemin ve kenar
/// boşluğu, tablet / webde [maxWidth] genişlikte ortalanmış gövde ve güvenli alana oturan alt düğme şeridi.
///
/// Gövdenin türü (ya da anahtarı) değişince (oyun → sonuç) eski gövde yumuşakça kaybolur, yenisi belirir; her gövde
/// kendi kaydırmasıyla gelir (sonuç ekranı en üstten başlar). "Hareketi azalt" açıksa geçiş anında olur. Testte:
/// geçişten sonra `pump(GameScaffold.switchDuration)` ya da `pumpAndSettle()`; yoksa bir an iki gövde birden ağaçtadır.
class GameScaffold extends StatelessWidget {
  const GameScaffold({
    super.key,
    required this.title,
    this.subtitle,
    this.onHelp,
    this.actions = const [],
    required this.body,
    this.bottomBar,
    this.scrollable = true,
    this.maxWidth = 520,
    this.padding,
    this.overlay,
    this.onBack,
  });

  final String title;

  /// Başlığın altında küçük satır (ör. gün: "16 Aralık").
  final String? subtitle;

  /// Verilirse sağ üstte "?" düğmesi (genelde `GameIntro.show`).
  final VoidCallback? onHelp;

  /// "?" düğmesinin solundaki ek düğmeler (44 px `AppIconButton`).
  final List<Widget> actions;
  final Widget body;

  /// Alt şerit: ana eylem düğmesi (Gönder, Kontrol et …). Güvenli alanı kendisi bırakır.
  final Widget? bottomBar;

  /// false → gövde kalan alanı tam doldurur (ekrana sığdırılan ızgara + klavye gibi); kaydırma oyunun işidir.
  final bool scrollable;

  /// Gövde içeriğinin en büyük genişliği (kenar boşlukları hariç).
  final double maxWidth;

  /// Gövde kenar boşluğu; varsayılan [defaultPadding].
  final EdgeInsetsGeometry? padding;

  /// Her şeyin üstünde tam ekran katman (ör. `IgnorePointer(child: CelebrationOverlay(...))`).
  final Widget? overlay;

  /// Geri düğmesi; varsayılan `Navigator.maybePop`.
  final VoidCallback? onBack;

  /// Gövdenin varsayılan kenar boşluğu (ekran yatay boşluğu 20).
  static const defaultPadding = EdgeInsets.fromLTRB(AppSpacing.screenH, 8, AppSpacing.screenH, 24);

  /// Gövde değişim (oyun → sonuç) geçişinin süresi.
  static const switchDuration = Duration(milliseconds: 260);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final duration = context.reduceMotion ? Duration.zero : switchDuration;
    final hasBar = bottomBar != null;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GameTopBar(title: title, subtitle: subtitle, onHelp: onHelp, actions: actions, onBack: onBack),
        Expanded(
          child: AnimatedSwitcher(
            duration: duration,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            // Gövdeler kalan alanı tam doldurur (varsayılan Stack gevşek kısıtla ortalardı).
            layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(begin: const Offset(0, .03), end: Offset.zero).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey<Object>(body.key ?? body.runtimeType),
              child: _GameBody(
                scrollable: scrollable,
                maxWidth: maxWidth,
                padding: padding ?? defaultPadding,
                safeBottom: !hasBar,
                child: body,
              ),
            ),
          ),
        ),
        AnimatedSwitcher(
          duration: duration,
          transitionBuilder: (child, animation) => SizeTransition(
            sizeFactor: animation,
            axisAlignment: -1,
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: hasBar
              ? StickyBottomBar(
                  key: const ValueKey('game-bottom-bar'),
                  child: Center(
                    child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: bottomBar),
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('game-no-bottom-bar')),
        ),
      ],
    );
    return Scaffold(
      backgroundColor: p.bg,
      body: overlay == null ? content : Stack(children: [Positioned.fill(child: content), Positioned.fill(child: overlay!)]),
    );
  }
}

/// Üst şerit: [AppBackHeader] ile aynı ölçüler (güvenli alan + 8, 44 px düğmeler), başlık 24 px.
class _GameTopBar extends StatelessWidget {
  const _GameTopBar({required this.title, required this.subtitle, required this.onHelp, required this.actions, required this.onBack});

  final String title;
  final String? subtitle;
  final VoidCallback? onHelp;
  final List<Widget> actions;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final sub = subtitle;
    return Padding(
      padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 8, 12, 4),
      child: Row(
        children: [
          AppIconButton(
            icon: AppIcons.back,
            semanticLabel: l.commonBack,
            color: p.ink,
            iconSize: 24,
            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppTypography.display(24, color: p.ink)),
                ),
                if (sub != null && sub.isNotEmpty)
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(13, color: p.mut)),
              ],
            ),
          ),
          for (final a in actions) ...[const SizedBox(width: 4), a],
          if (onHelp != null) ...[
            const SizedBox(width: 4),
            AppIconButton(icon: AppIcons.question, semanticLabel: l.gameWordHelpTitle, color: p.ink, onPressed: onHelp),
          ],
        ],
      ),
    );
  }
}

/// Gövde: [maxWidth]'te ortalanır; kaydırılıyorsa kaydırma tüm genişlikte çalışır (tabletin boş kenarında da).
class _GameBody extends StatelessWidget {
  const _GameBody({required this.scrollable, required this.maxWidth, required this.padding, required this.safeBottom, required this.child});

  final bool scrollable;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  /// Alt şerit yoksa gövde alttaki güvenli alanı (ev çubuğu) kendisi bırakır.
  final bool safeBottom;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final pad = padding.resolve(Directionality.of(context));
      final inner = math.max(0.0, c.maxWidth - pad.horizontal);
      final side = (inner - math.min(inner, maxWidth)) / 2;
      final insets = EdgeInsets.fromLTRB(
        pad.left + side,
        pad.top,
        pad.right + side,
        pad.bottom + (safeBottom ? MediaQuery.paddingOf(context).bottom : 0),
      );
      if (scrollable) return SingleChildScrollView(padding: insets, child: child);
      return Padding(padding: insets, child: child);
    },
  );
}
