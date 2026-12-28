import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/locale_controller.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/app_icon_picker.dart';
import '../../widgets/profile_ui.dart';
import '../../widgets/theme_color_picker.dart';
import '../../widgets/theme_mode_selector.dart';
import 'settings_rows.dart';

/// Görünüm kartı: en üstte Ekran görünümü satırı (Normal / Kolay seçimini açar), Hareketleri azalt ve Mesajlar
/// kendiliğinden kapanmasın anahtarları, altında tema, tema rengi, uygulama ikonu, dil çipleri ve yazı boyutu notu.
/// [languages] tek dilse çipler gizlenir.
class AppearanceCard extends StatelessWidget {
  const AppearanceCard({super.key, this.languages = const [], this.language = 'tr', this.onLanguage});

  /// Seçilebilen dil kodları ve etkin dil.
  final List<String> languages;
  final String language;
  final ValueChanged<String>? onLanguage;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final onLang = onLanguage;
    final prefs = context.watch<UiPrefsController>();
    return DividedCard(
      children: [
        const AppearanceModeRow(),
        // Erişilebilirlik (WCAG 2.2.2 / 2.2.1): Kolay Moddan bağımsız; telefonun "hareketi azalt" ayarı da işler.
        SettingsSwitchRow(
          title: l.a11yReduceMotionTitle,
          subtitle: l.a11yReduceMotionSub,
          value: prefs.reduceMotion,
          onChanged: prefs.setReduceMotion,
        ),
        SettingsSwitchRow(
          title: l.a11yKeepMessagesTitle,
          subtitle: l.a11yKeepMessagesSub,
          value: prefs.keepMessages,
          onChanged: prefs.setKeepMessages,
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ThemeModeSelector(),
              const SizedBox(height: 14),
              const ThemeColorPicker(),
              const SizedBox(height: 14),
              const AppIconPicker(),
              if (languages.length > 1 && onLang != null) ...[
                const SizedBox(height: 14),
                LabeledSegment(
                  label: l.profileLanguage,
                  child: LanguageChips(languages: languages, language: language, onChanged: onLang),
                ),
              ],
              const SizedBox(height: 14),
              Text(l.profileTextSizeNote, style: AppTypography.body(12, color: p.mut)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Dil çipleri: her dil kendi adıyla ve kendi diliyle okunur (ekran okuyucu).
class LanguageChips extends StatelessWidget {
  const LanguageChips({super.key, required this.languages, required this.language, required this.onChanged});

  final List<String> languages;
  final String language;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final code in languages)
        FilterPill(
          label: LocaleController.names[code] ?? code,
          locale: Locale(code),
          selected: code == language,
          height: context.touchTarget,
          onTap: () => onChanged(code),
        ),
    ],
  );
}

/// "Ekran görünümü: Normal / Kolay · Değiştir" satırı. Anahtar yok: dokununca ilk açılıştaki görünüm seçimi açılır
/// ([Routes.appearanceChange]); Kolay seçilip kaydedilince kısa bir toast gösterir.
class AppearanceModeRow extends StatelessWidget {
  const AppearanceModeRow({super.key});

  Future<void> _open(BuildContext context) async {
    final l = context.l10n;
    final wasEasy = context.read<UiPrefsController>().easyMode;
    final easy = await context.push<bool>(Routes.appearanceChange);
    if (easy == true && !wasEasy && context.mounted) showProfileSnack(context, l.easyModeOnToast);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final easy = context.easyMode;
    return SettingsActionRow(
      title: l.onbLookRowTitle,
      value: easy ? '${l.onbLookEasy} · ${l.onbLookEasySub}' : '${l.onbLookNormal} · ${l.onbLookNormalSub}',
      action: l.profileChange,
      onTap: () => _open(context),
    );
  }
}
