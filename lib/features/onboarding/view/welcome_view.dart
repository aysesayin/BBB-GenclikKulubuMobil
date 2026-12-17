import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/app_repository.dart';
import '../../../l10n/l10n.dart';
import '../view_model/welcome_view_model.dart';
import '../widgets/poster_title.dart';
import '../widgets/welcome_parts.dart';

/// A3 · Karşılama / karar ekranı. Kolay Mod: marquee şeritleri yerine düz başlık,
/// kinetik poster yerine sade Baloo başlık, nefes alan CTA yerine standart 56 px buton.
class WelcomeView extends StatelessWidget {
  const WelcomeView({super.key, this.from});

  final String? from;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => WelcomeViewModel(sl<SessionController>(), sl<AppRepository>(), from: from),
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.read<WelcomeViewModel>();
    final pad = MediaQuery.paddingOf(context);
    final h = MediaQuery.sizeOf(context).height;
    final easy = context.easyMode;
    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        children: [
          if (easy)
            Positioned(
              left: 24,
              right: 24,
              top: pad.top + 32,
              child: Semantics(
                header: true,
                child: Text(l.onbWelcomeEasyTitle, style: AppTypography.display(30, color: p.teal)),
              ),
            )
          else
            Positioned(left: 0, right: 0, top: pad.top - 8, child: WelcomeMarquee(tags: WelcomeViewModel.tagsFor(l.onbWelcomeTags))),
          Positioned(
            left: 0,
            right: 0,
            top: h * .39,
            height: 140,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [p.bg.withValues(alpha: 0), p.bg],
                ),
              ),
            ),
          ),
          Positioned(left: 0, right: 0, top: h * .39 + 139, bottom: 0, child: ColoredBox(color: p.bg)),
          // Yatay ekranda ya da büyük yazıda sığmayan içerik kayar (WCAG 1.3.4 / 1.4.4); sığınca altta durur.
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, pad.top, 24, 40 + pad.bottom),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: math.max(0, c.maxHeight - pad.top - 40 - pad.bottom)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (easy)
                        Text('${l.onbWelcomeLine1} ${l.onbWelcomeLine2}', style: AppTypography.display(44, height: 1, color: p.ink))
                      else
                        PosterTitle(
                          lines: [l.onbWelcomeLine1, l.onbWelcomeLine2],
                          size: 92,
                          highlight: p.teal,
                          from: const Offset(0, 40),
                          stagger: const Duration(milliseconds: 120),
                        ),
                      // Bonus yoksa (canlı) rozet aynı yerde tutarsız: "BU'AN seni bekliyor".
                      if (vm.showsPill) ...[
                        const SizedBox(height: 18),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: WelcomeBonusPill(label: vm.bonus > 0 ? l.onbWelcomeBonus(Fmt.number(vm.bonus)) : l.onbWelcomeBonusLive),
                        ),
                      ],
                      const SizedBox(height: 28),
                      if (easy)
                        AppButton(label: l.onbWelcomeStart, onPressed: () => context.push(Routes.interests))
                      else
                        BreathingCta(label: l.onbWelcomeStart, onPressed: () => context.push(Routes.interests)),
                      const SizedBox(height: 10),
                      AppButton(
                        label: l.onbWelcomeLogin,
                        variant: AppButtonVariant.outlineInk,
                        onPressed: () => context.push(vm.loginRoute),
                      ),
                      const SizedBox(height: 10),
                      _GuestLink(
                        label: l.onbWelcomeGuest,
                        onTap: () async {
                          final route = await vm.continueAsGuest();
                          if (context.mounted) context.go(route);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuestLink extends StatelessWidget {
  const _GuestLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = context.palette.ink;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          child: Text(
            label,
            style: AppTypography.body(15, weight: FontWeight.w800, color: ink).copyWith(
              decoration: TextDecoration.underline,
              decorationColor: ink,
            ),
          ),
        ),
      ),
    );
  }
}
