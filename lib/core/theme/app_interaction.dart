import 'package:flutter/material.dart';

import 'app_palette.dart';

/// Etkileşim kuralları: basılı / fare üzerinde / klavyeyle odakta / pasif durumlarının tek kaynağı.
///
/// Material bileşenleri (TextButton, IconButton, Checkbox, Switch, InkWell …) bunları temadan kendiliğinden alır;
/// kendi çizdiğimiz dokunulabilir bileşenler aynı davranış için `Pressable` kullanır. Ekranlar değer yazmaz.
@immutable
class AppInteraction extends ThemeExtension<AppInteraction> {
  const AppInteraction({
    required this.overlayBase,
    required this.focusRing,
    this.pressedOpacity = .10,
    this.focusOpacity = .08,
    this.hoverOpacity = .05,
    this.pressedScale = .97,
    this.pressedScaleSmall = .92,
    this.focusRingWidth = 2.5,
    this.focusRingGap = 2,
    this.pressIn = const Duration(milliseconds: 90),
    this.pressOut = const Duration(milliseconds: 220),
    this.pressInCurve = Curves.easeOut,
    this.pressOutCurve = Curves.easeOutBack,
  });

  factory AppInteraction.of(AppPalette p) => AppInteraction(overlayBase: p.ink, focusRing: p.teal);

  /// Durum örtüsünün rengi (yüzeyin üstüne bu rengin saydam tonu çizilir) ve klavye odak halkası.
  final Color overlayBase, focusRing;

  /// Örtü saydamlıkları: basılı > odakta > fare üzerinde.
  final double pressedOpacity, focusOpacity, hoverOpacity;

  /// Basılıyken küçülme: düğme / kart %97, çip / ikon düğmesi %92. Bırakınca hafif yaylanarak geri gelir.
  final double pressedScale, pressedScaleSmall;

  /// Odak halkası kalınlığı ve bileşenle arasındaki boşluk (px).
  final double focusRingWidth, focusRingGap;

  /// Basma (hızlı) ve bırakma (yaylı) süreleri; çok kısa dokunuşta da basma en az [pressIn] kadar görünür.
  final Duration pressIn, pressOut;
  final Curve pressInCurve, pressOutCurve;

  /// Material bileşenlerinin `overlayColor`'ı: [base] renginin duruma göre saydam tonu.
  WidgetStateProperty<Color> overlayFor(Color base) => WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return Colors.transparent;
        if (s.contains(WidgetState.pressed)) return base.withValues(alpha: pressedOpacity);
        if (s.contains(WidgetState.focused)) return base.withValues(alpha: focusOpacity);
        if (s.contains(WidgetState.hovered)) return base.withValues(alpha: hoverOpacity);
        return Colors.transparent;
      });

  @override
  AppInteraction copyWith() => this;

  @override
  AppInteraction lerp(ThemeExtension<AppInteraction>? other, double t) =>
      (other is AppInteraction && t >= .5) ? other : this;
}

extension AppInteractionX on BuildContext {
  AppInteraction get interaction => Theme.of(this).extension<AppInteraction>() ?? _fallback;
}

/// Tema dışında (ör. çıplak MaterialApp'li test) çizilen bileşen düşmesin.
final _fallback = AppInteraction.of(AppPalette.light);
