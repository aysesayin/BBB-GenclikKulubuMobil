import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import 'game_motion.dart';

/// "Nasıl oynanır?" sayfasının tek adımı: ikon + kısa cümle (+ isteğe bağlı küçük örnek, ör. renkli harf karosu).
@immutable
class GameIntroStep {
  const GameIntroStep({required this.icon, required this.text, this.example})
    : assert(icon is IconData || icon is String, 'icon: IconData ya da SVG yolu (AppIcons / GameIcons)');

  /// Uygulamanın çizgi ikonları için `AppIcons` / `GameIcons` yolu (String, önerilen) ya da Material [IconData].
  final Object icon;
  final String text;
  final Widget? example;
}

/// Oyunun "Nasıl oynanır?" alt sayfası: başlık, 2–4 kısa adım, "Anladım". Hem ilk açılış tanıtımı
/// ([maybeShowOnce]) hem "?" düğmesi ([show]) bunu açar.
abstract final class GameIntro {
  /// Tanıtımın görüldüğünü tutan anahtar. `user.` öneki YOK: çıkışta / hesap değişiminde silinmez, cihazda kalır —
  /// oyunu öğrenen kişiye başka hesapla girince yeniden anlatılmaz. Testte önceden yazılarak tanıtım atlanabilir:
  /// `SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.groups): true})`.
  static String storeKey(String gameId) => 'game.intro.$gameId';

  // Depo yoksa (servis bulucu kurulmamış) uygulama açık kaldıkça bir kez.
  static final Set<String> _seenWithoutStore = {};

  /// Alt sayfayı açar; kapanınca biter.
  static Future<void> show(BuildContext context, {required String title, required List<GameIntroStep> steps}) =>
      AppSheet.show<void>(context, builder: (c) => _GameIntroSheet(title: title, steps: steps));

  /// Oyun ilk kez açıldığında tanıtımı gösterir, sonra bir daha göstermez (gösterildiği an "görüldü" yazılır;
  /// kapatma biçimi fark etmez). Gösterdiyse true. İlk kareden sonra çağrılır:
  /// `WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) unawaited(GameIntro.maybeShowOnce(context, …)); })`.
  /// [store] verilmezse servis bulucudaki `CacheStore`.
  static Future<bool> maybeShowOnce(
    BuildContext context, {
    required String gameId,
    required String title,
    required List<GameIntroStep> steps,
    CacheStore? store,
  }) async {
    final s = store ?? (sl.isRegistered<CacheStore>() ? sl<CacheStore>() : null);
    final key = storeKey(gameId);
    if (s == null ? _seenWithoutStore.contains(key) : (s.readBool(key) ?? false)) return false;
    if (!context.mounted) return false;
    if (s == null) {
      _seenWithoutStore.add(key);
    } else {
      // Bellekteki değer hemen yazılır (art arda iki çağrıda ikincisi görmez); diske yazım beklenmez.
      unawaited(s.writeBool(key, value: true).then<void>((_) {}, onError: (Object _) {}));
    }
    await show(context, title: title, steps: steps);
    return true;
  }
}

class _GameIntroSheet extends StatelessWidget {
  const _GameIntroSheet({required this.title, required this.steps});

  final String title;
  final List<GameIntroStep> steps;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final overline = l.gameWordHelpTitle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != overline) ...[
          Text(overline, style: AppTypography.body(13, weight: FontWeight.w800, color: p.teal)),
          const SizedBox(height: 2),
        ],
        Semantics(header: true, child: Text(title, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 16),
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) const SizedBox(height: 14),
          GamePopIn(delay: Duration(milliseconds: 70 * i), from: .96, child: _StepRow(step: step)),
        ],
        const SizedBox(height: 22),
        AppButton(label: l.gameFrameGotIt, size: AppButtonSize.medium, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});

  final GameIntroStep step;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final icon = step.icon;
    final example = step.example;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(12)),
            alignment: Alignment.center,
            child: icon is IconData ? Icon(icon, size: 22, color: p.teal) : AppIcon(icon as String, size: 22, color: p.teal),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.text, style: AppTypography.body(15, color: p.ink, height: 1.4)),
                if (example != null) ...[const SizedBox(height: 8), example],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
