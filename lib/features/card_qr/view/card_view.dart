import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/di/locator.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/card/digital_card.dart';
import '../../../data/repositories/buan_repository.dart';
import '../../../data/repositories/card_repository.dart';
import '../../../data/repositories/coupon_repository.dart';
import '../../../data/repositories/opportunity_repository.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../../l10n/l10n.dart';
import '../../buan/points/buan_points_store.dart';
import '../utils/keep_awake.dart';
import '../view_model/card_usage_view_model.dart';
import '../view_model/card_view_model.dart';
import '../widgets/card_actions.dart';
import '../widgets/card_color_picker.dart';
import '../widgets/card_details.dart';
import '../widgets/card_flip.dart';
import '../widgets/card_guest_wall.dart';
import '../widgets/card_usage.dart';
import '../widgets/holo_card.dart';

/// D1 · Kartım sekmesi. Misafirde yumuşak duvar; üyede sırasıyla: çevrilebilir kart (ön yüz ad + kullanıcı kodu, sağ
/// üstte küçük QR simgesi; arka yüz dinamik QR + kod; QR sayfada açık durmaz), kart rengi, "Kart bilgileri", "QR Oku" /
/// "QR Göster", tek şeritte bakiyeler, "Kartımla kullanılanlar" (Fırsatlarım, Hediyelerim, Kuponlarım, İndirimlerim — her satır kendi
/// ekranına) ve "Son günü yaklaşanlar". Sekme her açıldığında kart eğik ve aşağıdan yerine oturur, altındakiler sırayla
/// belirir ("hareketi azalt"ta animasyonsuz).
/// Kolay Mod: tam genişlik alt alta butonlar.
class CardView extends StatelessWidget {
  const CardView({super.key});

  @override
  Widget build(BuildContext context) {
    final member = context.select<SessionController, bool>((s) => s.isAuthenticated);
    if (!member) return const CardGuestWall();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => CardViewModel(
            sl<CardRepository>(),
            // Kart yüzündeki seviye rozeti (`buan/seviye`); çocukta BUAN izni kapalıysa istenmez.
            buan: sl<BuanRepository>(),
            childAccess: () => ChildAccessScope.read(context),
          )..load(),
        ),
        ChangeNotifierProvider(
          create: (_) => CardUsageViewModel(
            opportunities: sl<OpportunityRepository>(),
            buan: sl<BuanRepository>(),
            points: BuanPointsStore.shared,
            coupons: sl<CouponRepository>(),
            profile: sl<ProfileRepository>(),
            // `create` dinleyemez: erişim yükleme anında okunur.
            childAccess: () => ChildAccessScope.read(context),
          )..load(),
        ),
      ],
      child: const _Gate(),
    );
  }
}

/// Kart kodu ucu canlıda kapalıysa sekme genel hata ekranını ("Tekrar dene") açar; kart gövdesi (parlaklık artırma,
/// sayaç) kurulmaz.
class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    // Yalnız bu hâl değişince kurulur (sayaç her saniye bildirir).
    final error = context.select<CardViewModel, AppException?>((vm) => vm.unavailable ? vm.tokenError : null);
    if (error == null) return const _Body();
    final vm = context.read<CardViewModel>();
    return Scaffold(
      body: SafeArea(
        child: ErrorStateView(
          error: error,
          onRetry: () async {
            // Gövde yeniden kurulunca sayaç baştan başlasın.
            vm.setActive(false);
            await vm.refreshToken();
          },
        ),
      ),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  /// Kart çevrilip QR görünürken parlaklık %100 ve ekran uykuya geçmez (ön yüze dönünce, sekme gizlenince ya da
  /// uygulama arka plana geçince bırakılır).
  final _awake = KeepAwake();
  bool _visible = false;
  bool _bright = false;
  bool _resumed = true;
  bool _flipped = false;

  /// Açılış animasyonu: 0 → kart ve altındakiler gizli/yerinden kaymış, 1 → yerinde. Sekme her görünür olduğunda baştan.
  late final AnimationController _intro;
  bool _played = false;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Sekme kabuğu gizli dalları TickerMode(false) ile sarar → görünürlük.
    final was = _visible;
    _visible = TickerMode.of(context);
    if (!_visible) {
      _played = false;
      _flipped = false;
    } else if (!was) {
      _playIntro();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  Future<void> _sync() async {
    final on = _visible && _resumed;
    context.read<CardViewModel>().setActive(on);
    if (on && _flipped) {
      final ok = await _awake.enable();
      if (mounted && ok != _bright) setState(() => _bright = ok);
    } else {
      await _awake.disable();
      if (mounted && _bright) setState(() => _bright = false);
    }
  }

  /// Kart verisi gelince ve sekme görünürken bir kez oynar (sekme gizlenip açılınca yeniden).
  void _playIntro() {
    if (_played || !_visible || context.read<CardViewModel>().card.dataOrNull == null) return;
    _played = true;
    if (context.reduceMotion) {
      _intro.value = 1;
    } else {
      _intro.forward(from: 0);
    }
  }

  Future<void> _copyCode(String code) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } on Object {
      return; // pano erişilemezse (web izin vermezse) sessizce geç: kod "Kart bilgileri"nde seçilebilir metin
    }
    Haptics.selection();
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.l10n.cardUserCodeCopied)));
  }

  void _showDetails(DigitalCard card, VoidCallback? copy, String? level) => AppSheet.show<void>(
    context,
    builder: (_) => CardDetails(card: card, levelName: level, onCopyCode: copy),
  );

  @override
  void dispose() {
    _intro.dispose();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_awake.disable());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Model her saniye bildirir (turnike ekranı için); sayfa yalnız bu alanlar değişince yeniden kurulur, geri sayım arka
    // yüzde kendi satırında yenilenir. Burada modelden yeni bir alan okunursa bu listeye de eklenmeli.
    context.select<CardViewModel, Object?>((vm) => (vm.card, vm.offline, vm.active, vm.token?.token, vm.pin, vm.ttl, vm.levelName, vm.color));
    final vm = context.read<CardViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    final card = vm.card.dataOrNull;
    final cardOffline = vm.card is ViewError || (vm.card is ViewSuccess<DigitalCard> && (vm.card as ViewSuccess<DigitalCard>).fromCache);
    if (card != null && !_played) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _playIntro() : null);
    // Veri yokken (iskelet / hata) animasyon beklemez: altındakiler görünür.
    final intro = card == null || !_played ? kAlwaysCompleteAnimation : _intro;
    // Kullanıcı kodu ekrandaki biçimiyle (`ABCD-EFGH`) kopyalanır, profildeki gibi.
    final code = card?.displayUserCode;
    final VoidCallback? copy = code == null ? null : () => _copyCode(code);
    // "Personel" etiketi çocuk oturumunda çizilmez (velinin niteliği çocuğun kartına geçmez; sözleşme §7).
    final staff = (card?.staff ?? false) && !ChildAccessScope.of(context).isChild;
    final level = vm.levelName;
    // Site `dugmeAdi` sırası: ad, kullanıcı kodu, Personel, seviye; çevirme ipucu düğümün hint'inde (FlipCard).
    final frontLabel = card == null
        ? ''
        : [
            card.memberNo.isEmpty ? card.fullName : l.cardSemantics(card.fullName, card.memberNo),
            if (code != null) l.cardUserCodeSemantics(code),
            if (staff) l.cardStaffTag,
            ?level,
          ].join(', ');
    return Scaffold(
      backgroundColor: p.bg,
      body: RefreshIndicator(
        color: p.teal,
        onRefresh: () => Future.wait([vm.refresh(), context.read<CardUsageViewModel>().refresh()]),
        child: ListView(
          padding: EdgeInsets.only(bottom: bottom + 24),
          children: [
            TabScreenHeader(
              title: l.tabCard,
              trailing: [if (_bright) BrightChip(label: l.cardBrightnessUp)],
            ),
            if (vm.offline || cardOffline) const OfflineBanner(margin: EdgeInsets.fromLTRB(20, 12, 20, 0)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: switch (vm.card) {
                ViewError(:final error, cached: null) => SizedBox(
                  height: 260,
                  child: ErrorStateView(error: error, onRetry: vm.refresh),
                ),
                _ when card == null => const Shimmer(
                  child: AspectRatio(aspectRatio: 1 / .595, child: SkeletonBox(radius: 26)),
                ),
                _ => _CardIntro(
                  animation: intro,
                  child: FlipCard(
                    flipped: _flipped,
                    onTap: () {
                      setState(() => _flipped = !_flipped);
                      _sync();
                    },
                    // Ekran okuyucu görünen yüzün içeriğini duyar: ad + kullanıcı kodu / QR + kod + kalan süre (WCAG 1.1.1).
                    frontLabel: frontLabel,
                    backLabel: cardBackSemantics(l, token: vm.token?.token, pin: vm.pin, offline: vm.offline),
                    secondsLeft: vm.token == null ? null : vm.countdown,
                    front: HoloCard(
                      live: vm.active && !_flipped,
                      qrBadge: true,
                      name: card.fullName,
                      memberNo: card.memberNo,
                      userCode: code,
                      levelLabel: level,
                      staff: staff,
                      semanticLabel: frontLabel,
                      palette: vm.color.palette,
                    ),
                    back: CardBackFace(
                      token: vm.token?.token,
                      pin: vm.pin,
                      secondsLeft: vm.countdown,
                      ttl: vm.ttl,
                      palette: vm.color.palette,
                    ),
                  ),
                ),
              },
            ),
            if (card != null) ...[
              // Kartın hemen altında: renk değişirken kart görünür. Arka yüzdeyken de çalışır (arka yüz aynı palette).
              _Reveal(
                animation: intro,
                begin: .28,
                child: const Padding(padding: EdgeInsets.only(top: 24), child: CardColorPicker()),
              ),
              _Reveal(
                animation: intro,
                begin: .34,
                // Çevirme ipucu solda, "Kart bilgileri" (alt sayfa) sağda: ayrıntılar sayfada yer kaplamaz.
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(24, 4, 12, 0),
                  child: Row(
                    children: [
                      Expanded(
                        // Kendi düğümü: ekran okuyucu odağı (ve kontrast ölçümü) yalnız yazıyı kapsar, satırın tamamını değil.
                        child: Semantics(
                          container: true,
                          child: Text(
                            l.cardFlipHint,
                            style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                          ),
                        ),
                      ),
                      // Büyük yazıda (320 px, ×2) düğme satırı taşırmaz: etiketi kendi payında alt satıra geçer.
                      Flexible(
                        child: TextButton.icon(
                          onPressed: () => _showDetails(card, copy, level),
                          style: TextButton.styleFrom(minimumSize: const Size(AppSpacing.minTouch, AppSpacing.minTouch), foregroundColor: p.teal),
                          icon: AppIcon(AppIcons.info, size: 16, color: p.teal, strokeWidth: 2.4),
                          label: Text(
                            l.cardDetailsTitle,
                            style: AppTypography.body(13, weight: FontWeight.w800, color: p.teal),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            _Reveal(
              animation: intro,
              begin: .40,
              child: const Padding(padding: EdgeInsets.fromLTRB(20, 12, 20, 0), child: CardActions()),
            ),
            _Reveal(
              animation: intro,
              begin: .52,
              child: const Padding(padding: EdgeInsets.fromLTRB(20, 22, 20, 0), child: CardUsage()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kart açılışı: aşağıdan, geriye yatık ve küçük gelir; yerine hafif yaylanarak oturur.
class _CardIntro extends StatelessWidget {
  const _CardIntro({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  static final _move = CurveTween(curve: const Interval(0, .55, curve: Curves.easeOutBack));
  static final _fade = CurveTween(curve: const Interval(0, .30, curve: Curves.easeOut));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final t = _move.evaluate(animation);
      final o = _fade.evaluate(animation);
      return Opacity(
        opacity: o,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 1 / 900)
            ..translateByDouble(0, (1 - t) * 60, 0, 1)
            ..rotateX((1 - t) * .9)
            ..scaleByDouble(.86 + .14 * t, .86 + .14 * t, 1, 1),
          child: child,
        ),
      );
    },
  );
}

/// Kartın altındakiler: [begin]'den itibaren sırayla aşağıdan kayarak belirir.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.animation, required this.begin, required this.child});

  final Animation<double> animation;
  final double begin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // drive(): dinleyici yalnız çizilirken bağlı kalır (her yeniden kurulumda sızıntı olmaz).
    final a = animation.drive(CurveTween(curve: Interval(begin, (begin + .35).clamp(0, 1), curve: Curves.easeOutCubic)));
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .18), end: Offset.zero).animate(a),
        child: child,
      ),
    );
  }
}
