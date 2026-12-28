import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../view_model/appearance_view_model.dart';
import '../widgets/appearance_previews.dart';
import '../widgets/nav_x.dart';
import '../widgets/poster_title.dart';

/// A0 · Görünüm tercihi. Yan yana iki küçük telefon (Normal hareketli, Kolay sade), altlarında seçim ve seçilen
/// görünümün özeti.
/// - İlk açılış (hikâyeden önce): altta sonradan menüden nasıl değiştirileceği; "Devam" → Normal: hikâye,
///   Kolay: karşılama.
/// - Ayarlar › Ekran görünümü ([fromSettings]): geri düğmesi, menü yolu yazılmaz; "Kaydet" kaydedip geri döner
///   (sonuç: Kolay Mod açıldıysa true).
class AppearanceView extends StatelessWidget {
  const AppearanceView({super.key, this.fromSettings = false});

  final bool fromSettings;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (c) => AppearanceViewModel(c.read<UiPrefsController>()),
        child: _Body(fromSettings: fromSettings),
      );
}

class _Body extends StatelessWidget {
  const _Body({required this.fromSettings});

  final bool fromSettings;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<AppearanceViewModel>();
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Ayarlar'dan açıldığında geri düğmesi üstte sabit (kaydırınca kaybolmaz).
          if (fromSettings)
            Padding(
              padding: EdgeInsets.fromLTRB(12, pad.top + 4, 12, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppIconButton(
                  icon: AppIcons.back,
                  semanticLabel: l.commonBack,
                  iconSize: 24,
                  onPressed: () => context.popOr(Routes.profile),
                ),
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, fromSettings ? 4 : pad.top + 28, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PosterTitle(
                    lines: [l.onbLookLine1, l.onbLookLine2],
                    size: 44,
                    lineHeight: .95,
                    highlight: p.teal,
                    from: const Offset(50, 0),
                    stagger: Duration.zero,
                  ),
                  const SizedBox(height: 8),
                  Text(l.onbLookSubtitle, style: AppTypography.body(15, weight: FontWeight.w800, color: p.mut)),
                  const SizedBox(height: 22),
                  Semantics(
                    container: true,
                    label: l.onbLookGroup,
                    child: LookPreviewClock(
                      builder: (context, t) => Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _LookOption(easy: false, t: t)),
                          const SizedBox(width: 16),
                          Expanded(child: _LookOption(easy: true, t: t)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _Points(easy: vm.easy),
                  if (!fromSettings) ...[const SizedBox(height: 12), const LookChangeHint()],
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, 32 + pad.bottom),
            child: fromSettings
                ? AppButton(
                    label: l.commonSave,
                    onPressed: () async {
                      await vm.save();
                      if (!context.mounted) return;
                      if (context.canPop()) {
                        context.pop(vm.easy);
                      } else {
                        context.go(Routes.profile);
                      }
                    },
                  )
                : AppButton(
                    label: l.commonContinue,
                    onPressed: () async {
                      final route = await vm.confirm();
                      if (context.mounted) context.go(route);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Bir seçenek: küçük telefon (seçiliyse turkuaz halka), altında radyo + ad + kısa açıklama. Tümü tek dokunma alanı.
class _LookOption extends StatelessWidget {
  const _LookOption({required this.easy, required this.t});

  final bool easy;
  final Animation<double> t;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<AppearanceViewModel>();
    final on = vm.easy == easy;
    final title = easy ? l.onbLookEasy : l.onbLookNormal;
    final sub = easy ? l.onbLookEasySub : l.onbLookNormalSub;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      child: Pressable(
        onTap: () => vm.select(easy: easy),
        haptic: PressHaptic.selection,
        selected: on,
        semanticLabel: '$title. $sub',
        borderRadius: BorderRadius.circular(AppRadii.lg),
        overlay: false,
        child: ExcludeSemantics(
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, c) {
                  final w = math.min(LookPhone.width, c.maxWidth - 14);
                  final r = LookPhone.radius * w / LookPhone.width;
                  return AnimatedContainer(
                    duration: AppDurations.fast,
                    width: w,
                    height: w * LookPhone.height / LookPhone.width,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(r),
                      boxShadow: on
                          ? [BoxShadow(color: p.tealB, spreadRadius: 7), BoxShadow(color: p.bg, spreadRadius: 4)]
                          : const [],
                    ),
                    child: FittedBox(child: easy ? EasyLookPhone(t: t) : NormalLookPhone(t: t)),
                  );
                },
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RadioDot(on: on),
                  const SizedBox(width: 8),
                  // Büyük yazıda sözcük harf ortasından bölünmez (WCAG 1.4.4).
                  Flexible(child: UnbrokenText(title, style: AppTypography.display(20, color: on ? p.teal : p.ink))),
                ],
              ),
              const SizedBox(height: 2),
              Text(sub, textAlign: TextAlign.center, style: AppTypography.body(13, color: p.mut)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppDurations.fast,
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? p.teal : p.borderStrong, width: 2.5)),
      child: AnimatedScale(
        scale: on ? 1 : 0,
        duration: AppDurations.fast,
        child: Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: p.teal)),
      ),
    );
  }
}

/// Seçilen görünümde neler olduğu: üç kısa madde.
class _Points extends StatelessWidget {
  const _Points({required this.easy});

  final bool easy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final points = easy
        ? [l.onbLookEasyPoint1, l.onbLookEasyPoint2, l.onbLookEasyPoint3]
        : [l.onbLookNormalPoint1, l.onbLookNormalPoint2, l.onbLookNormalPoint3];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(AppRadii.md)),
      child: Semantics(
        liveRegion: true,
        child: AnimatedSwitcher(
          duration: AppDurations.fast,
          child: Column(
            key: ValueKey(easy),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < points.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                Row(
                  children: [
                    AppIcon(AppIcons.check, size: 18, color: p.teal, strokeWidth: 3),
                    const SizedBox(width: 8),
                    Expanded(child: Text(points[i], style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink))),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Sonra değiştirmek istersen": menüdeki yol. Üye: Profil › Hesap ayarları › Ekran görünümü;
/// misafir: Profil › Ekran görünümü (ayarlar sayfası oturum ister). Satır bu ekranı yeniden açar.
class LookChangeHint extends StatelessWidget {
  const LookChangeHint({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    const sep = ' › ';
    final member = [l.tabProfile, l.profileMenuSettings, l.onbLookRowTitle].join(sep);
    final guest = [l.tabProfile, l.onbLookRowTitle].join(sep);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: p.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(AppIcons.settings, size: 22, color: p.teal),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.onbLookChangeTitle, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
                const SizedBox(height: 4),
                Text(member, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.3)),
                const SizedBox(height: 6),
                Text(l.onbLookChangeGuest(guest), style: AppTypography.body(13, color: p.mut)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
