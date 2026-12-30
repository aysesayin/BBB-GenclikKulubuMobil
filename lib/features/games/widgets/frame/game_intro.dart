import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game_settings.dart';
import '../../../../data/repositories/game_day_store.dart';
import '../../../../l10n/l10n.dart';
import '../game_goal_text.dart';
import 'game_goal_line.dart';
import 'game_look.dart';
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

/// Oyunun "Nasıl oynanır?" alt sayfası: oyunun renkli ikon karosuyla başlık, numaralı adım kartları (2–4), altta
/// sabit büyük "Anladım" (adımlar uzunsa yalnız onlar kayar). Hem ilk açılış tanıtımı ([maybeShowOnce]) hem "?" düğmesi ([show]) bunu açar.
///
/// Puanlı oyunda adımların altında puan koşulu yazar ([gameGoalText], tutar panelden); `gameId:` verilmezse yazmaz.
///
/// Başlık karosunun ikonu ve rengi [GameLook]'tan gelir: `show`'a da `gameId:` verin ki "?" ile açılan sayfa ilk
/// tanıtımla aynı görünsün; özel oyunda `icon:` / `color:` ile değiştirilebilir.
abstract final class GameIntro {
  /// Tanıtımın görüldüğünü tutan anahtar. `user.` öneki YOK: çıkışta / hesap değişiminde silinmez, cihazda kalır —
  /// oyunu öğrenen kişiye başka hesapla girince yeniden anlatılmaz. Testte önceden yazılarak tanıtım atlanabilir:
  /// `SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.groups): true})`.
  static String storeKey(String gameId) => 'game.intro.$gameId';

  // Depo yoksa (servis bulucu kurulmamış) uygulama açık kaldıkça bir kez.
  static final Set<String> _seenWithoutStore = {};

  /// Alt sayfayı açar; kapanınca biter.
  ///
  /// [gameId] → başlık karosunda oyunun ikonu ve rengi ([GameLook]); [icon] (`AppIcons` / `GameIcons` yolu) ve [color]
  /// (karo dolgusu, palette'ten; üstündeki ikon `onTile`) bunların yerine geçer. Hiçbiri yoksa genel oyun ikonu.
  static Future<void> show(
    BuildContext context, {
    required String title,
    required List<GameIntroStep> steps,
    String? gameId,
    String? icon,
    Color? color,
  }) => AppSheet.show<void>(
    context,
    // Sayfa kendisi kaydırmaz: adımlar kayar, "Anladım" altta hep görünür.
    scrollable: false,
    builder: (c) => _GameIntroSheet(title: title, steps: steps, gameId: gameId, icon: icon, color: color),
  );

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
    String? icon,
    Color? color,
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
    await show(context, title: title, steps: steps, gameId: gameId, icon: icon, color: color);
    return true;
  }
}

class _GameIntroSheet extends StatelessWidget {
  const _GameIntroSheet({required this.title, required this.steps, this.gameId, this.icon, this.color});

  final String title;
  final List<GameIntroStep> steps;
  final String? gameId;
  final String? icon;
  final Color? color;

  /// Oyunun puan koşulu ve tutarı; oyun puansızsa ya da tutarı daha bilinmiyorsa null.
  ({String text, int reward})? _goal(AppLocalizations l) {
    final id = gameId;
    if (id == null || !sl.isRegistered<GameDayController>()) return null;
    final reward = sl<GameDayController>().gameOf(id)?.reward ?? 0;
    final settings = sl.isRegistered<GameSettingsController>() ? sl<GameSettingsController>().settings : GameSettings.none;
    final text = gameGoalText(l, id, settings.thresholdOf(id));
    return reward <= 0 || text == null ? null : (text: text, reward: reward);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final overline = l.gameWordHelpTitle;
    final tile = color ?? GameLook.tileOf(p, gameId);
    final onTile = color != null ? p.onTile : GameLook.onTileOf(p, gameId);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: tile,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [BoxShadow(color: p.shadowColor, blurRadius: 12, offset: const Offset(0, 4))],
                ),
                alignment: Alignment.center,
                child: AppIcon(icon ?? GameLook.iconOf(gameId), size: 28, color: onTile, strokeWidth: 2.2),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != overline)
                    Text(overline, style: AppTypography.body(13, weight: FontWeight.w800, color: p.teal, height: 1.3)),
                  Semantics(header: true, child: Text(title, style: AppTypography.display(24, color: p.ink, height: 1.15))),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          GamePopIn(delay: Duration(milliseconds: 60 * i), from: .97, rise: 10, child: _StepCard(number: i + 1, step: step)),
        ],
        if (_goal(l) case (:final text, :final reward)?) ...[
          const SizedBox(height: 16),
          Text(l.gameGoalLabel, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut, height: 1.3)),
          const SizedBox(height: 6),
          GameGoalLine(goal: text, reward: reward),
        ],
      ],
    );
    // Başlık + adımlar kayar; "Anladım" altta sabit (360×640'ta, büyük yazıda ve yatay ekranda da görünür).
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(child: SingleChildScrollView(padding: const EdgeInsets.only(bottom: 4), child: content)),
        const SizedBox(height: 16),
        AppButton(label: l.gameFrameGotIt, icon: AppIcons.check, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

/// Numaralı adım kartı: solda ikon dairesi (köşesinde adım numarası), sağda cümle (+ örnek).
class _StepCard extends StatelessWidget {
  const _StepCard({required this.number, required this.step});

  final int number;
  final GameIntroStep step;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final icon = step.icon;
    final example = step.example;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 14, 12),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(AppRadii.md)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: 46,
              height: 46,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(13)),
                      alignment: Alignment.center,
                      child: icon is IconData ? Icon(icon, size: 22, color: p.teal) : AppIcon(icon as String, size: 22, color: p.teal),
                    ),
                  ),
                  Positioned(
                    left: -2,
                    top: -2,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: p.ink,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        border: Border.all(color: p.sf2, width: 2),
                      ),
                      alignment: Alignment.center,
                      // Sıra numarası süs: büyük yazıda biraz büyür, kartı itmez.
                      child: Text(
                        '$number',
                        style: AppTypography.number(10, color: p.sf, height: 1),
                        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 11),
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
      ),
    );
  }
}
