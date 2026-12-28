import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import 'game_top_bar.dart';

/// Her oyunun ortak çerçevesi: geri + başlık (+ küçük alt başlık) + sağda eylemler ve "?" düğmesi, aynı zemin ve kenar
/// boşluğu, tablet / webde [maxWidth] genişlikte ortalanmış gövde ve güvenli alana oturan alt düğme şeridi.
///
/// Üst şerit başta zeminle birdir; gövde kaydırılınca yüzey rengini, ince alt çizgiyi ve yumuşak gölgeyi alır. Zeminin
/// üst kısmında [accent] renginde çok hafif bir ışık ve köşede soluk bir blob vardır ([decorated]); "Hareketi azalt"ta
/// (Kolay Mod dahil) süs çizilmez, zemin düzdür.
///
/// Gövdenin türü (ya da anahtarı) değişince (oyun → sonuç) eski gövde yumuşakça kaybolur, yenisi belirir; her gövde
/// kendi kaydırmasıyla gelir (sonuç ekranı en üstten başlar). "Hareketi azalt" açıksa geçiş anında olur. Testte:
/// değişimden sonra iki kez `pump(GameScaffold.switchSettle)` ya da `pumpAndSettle()`; yoksa bir an iki gövde birden
/// ağaçtadır.
class GameScaffold extends StatefulWidget {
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
    this.accent,
    this.decorated = true,
    this.celebration,
  });

  final String title;

  /// Başlığın altında küçük satır (ör. gün: "16 Aralık").
  final String? subtitle;

  /// Verilirse sağ üstte "?" düğmesi (genelde `GameIntro.show`).
  final VoidCallback? onHelp;

  /// "?" düğmesinin solundaki ek düğmeler (48 px, AppSpacing.minTouch).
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

  /// Zemindeki ışığın ve blob'un rengi (palette'ten; ör. `GameLook.tileOf(p, GameIds.groups)`); varsayılan `primary`.
  final Color? accent;

  /// false → zemin düz (süs yok). Fotoğraf / harita gibi kendi zemini olan oyunda.
  final bool decorated;

  /// Kutlama katmanı (ör. `CelebrationOverlay(play: vm.finishedNow && vm.won, haptic: false)`): zeminin üstünde ama
  /// içeriğin ve üst şeridin ARKASINDA çizilir; konfeti başlığın, madalyanın ve yazıların üstüne binmez. Dokunulmaz.
  /// [overlay]'den farkı yalnız katmanı: her şeyin üstünde olması gereken katman (geri sayım perdesi …) için [overlay].
  final Widget? celebration;

  /// Gövdenin varsayılan kenar boşluğu (ekran yatay boşluğu 20).
  static const defaultPadding = EdgeInsets.fromLTRB(AppSpacing.screenH, 8, AppSpacing.screenH, 24);

  /// Gövde değişim (oyun → sonuç) geçişinin süresi.
  static const switchDuration = Duration(milliseconds: 260);

  /// Testte geçişi kesin bitiren bekleme: [switchDuration]'dan biraz uzun (animasyon süreyi AŞINCA biter). Gövde bir
  /// dokunuş / zamanlayıcı / Future ile değişiyorsa yeni gövde sonraki karede kurulup geçiş orada başlar; bu yüzden iki kez:
  /// `await t.pump(GameScaffold.switchSettle); await t.pump(GameScaffold.switchSettle);`
  static const switchSettle = Duration(milliseconds: 300);

  @override
  State<GameScaffold> createState() => _GameScaffoldState();
}

class _GameScaffoldState extends State<GameScaffold> {
  // Gövde kaydırıldı: üst şerit yüzey rengini ve alt çizgiyi alır.
  bool _scrolled = false;

  Object _bodyKey(GameScaffold w) => w.body.key ?? w.body.runtimeType;

  @override
  void didUpdateWidget(GameScaffold old) {
    super.didUpdateWidget(old);
    // Yeni gövde en üstten başlar.
    if (_bodyKey(old) != _bodyKey(widget)) _scrolled = false;
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final scrolled = n.metrics.pixels > n.metrics.minScrollExtent + .5;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final p = context.palette;
    final reduce = context.reduceMotion;
    final duration = reduce ? Duration.zero : GameScaffold.switchDuration;
    final hasBar = w.bottomBar != null;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GameTopBar(
          title: w.title,
          subtitle: w.subtitle,
          onHelp: w.onHelp,
          actions: w.actions,
          onBack: w.onBack,
          raised: _scrolled,
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              // Gövdeler kalan alanı tam doldurur (varsayılan Stack gevşek kısıtla ortalardı).
              layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0, .025), end: Offset.zero).animate(animation),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey<Object>(_bodyKey(w)),
                child: _GameBody(
                  scrollable: w.scrollable,
                  maxWidth: w.maxWidth,
                  padding: w.padding ?? GameScaffold.defaultPadding,
                  safeBottom: !hasBar,
                  child: w.body,
                ),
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
              ? _GameBottomBar(
                  key: const ValueKey('game-bottom-bar'),
                  child: Center(
                    child: ConstrainedBox(constraints: BoxConstraints(maxWidth: w.maxWidth), child: w.bottomBar),
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('game-no-bottom-bar')),
        ),
      ],
    );
    final overlay = w.overlay;
    final celebration = w.celebration;
    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        children: [
          if (w.decorated && !reduce) Positioned.fill(child: _Backdrop(accent: w.accent ?? p.primary)),
          if (celebration != null) Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(child: celebration))),
          Positioned.fill(child: content),
          if (overlay != null) Positioned.fill(child: overlay),
        ],
      ),
    );
  }
}

/// Zemin süsü: üstte vurgu renginde çok hafif ışık, sağ üst köşede soluk blob. Dokunulmaz, ekran okuyucu görmez.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.accent});

  final Color accent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final glow = p.isDark ? .14 : .10;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 280,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [accent.withValues(alpha: glow), accent.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
              Positioned(top: -150, right: -130, child: Blob(shape: BlobShape.a, color: accent, opacity: glow, width: 300)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Alt şerit: yüzey rengi, ince üst çizgi, yukarı doğru çok hafif gölge; alttaki güvenli alanı bırakır.
class _GameBottomBar extends StatelessWidget {
  const _GameBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.sf,
        border: Border(top: BorderSide(color: p.line)),
        boxShadow: [BoxShadow(color: p.shadowColor, blurRadius: 16, offset: const Offset(0, -4))],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(AppSpacing.screenH, 12, AppSpacing.screenH, 12 + MediaQuery.paddingOf(context).bottom),
        child: child,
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
      final insets = EdgeInsetsDirectional.fromSTEB(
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
