import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/services_icons.dart';

/// Bölüm başlığı.
class ApplySectionTitle extends StatelessWidget {
  const ApplySectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
    child: Semantics(header: true, child: Text(text, style: AppTypography.display(19, color: context.palette.ink))),
  );
}

enum NoticeTone { info, warning, danger }

/// Bilgi (teal), uyarı (sarı) ya da engel (pembe) kutusu.
class ApplyNotice extends StatelessWidget {
  const ApplyNotice({super.key, required this.text, this.tone = NoticeTone.info, this.child, this.live = false});

  final String text;
  final NoticeTone tone;
  final Widget? child;

  /// Sonradan beliren uyarı (banka dönüşü, ödeme hatası, ön kontrol): ekran okuyucu metni kendiliğinden okur (WCAG 4.1.3).
  final bool live;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg, icon) = switch (tone) {
      NoticeTone.info => (p.tealS, p.ink, AppIcons.info),
      NoticeTone.warning => (p.yelS, p.warningText, AppIcons.info),
      NoticeTone.danger => (p.pinkS, p.pinkT, SvcIcons.alert),
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIcon(icon, size: 16, color: fg, strokeWidth: 2.6),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  liveRegion: live,
                  child: Text(text, style: AppTypography.body(13, weight: FontWeight.w800, color: fg, height: 1.35)),
                ),
              ),
            ],
          ),
          ?child,
        ],
      ),
    );
  }
}

/// İşaret kutulu satır (en az 44 px dokunma alanı). [trailing] ör. "Oku" bağlantısı.
class ApplyCheckRow extends StatelessWidget {
  const ApplyCheckRow({super.key, required this.label, required this.value, required this.onChanged, this.trailing, this.semanticLabel, this.spans});

  final String label;

  /// [label]'ın biçimli hâli (kalın bölümler); null → düz metin.
  final List<InlineSpan>? spans;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget? trailing;

  /// Görünenden farklı erişilebilir ad (ör. zorunlu onayda "Ad *" yerine "Ad, zorunlu").
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          child: Pressable(
            onTap: () => onChanged(!value),
            haptic: PressHaptic.selection,
            borderRadius: BorderRadius.circular(12),
            semanticLabel: semanticLabel ?? label,
            // Onay durumu satırın kendi düğümünde (WCAG 4.1.2); içteki kutu ayrı bir odak durağı olmaz (2.4.3).
            checked: value,
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
                child: Row(
                  children: [
                    ExcludeFocus(child: Checkbox(value: value, onChanged: (v) => onChanged(v ?? false))),
                    Expanded(
                      child: Text.rich(
                        TextSpan(text: spans == null ? label : null, children: spans),
                        style: AppTypography.body(14, weight: spans == null ? FontWeight.w800 : FontWeight.w600, color: p.ink, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Tek seçimli satır (grup listesi).
class ApplyRadioRow extends StatelessWidget {
  const ApplyRadioRow({super.key, required this.title, required this.subtitle, required this.selected, required this.onTap, this.trailing});

  final String title, subtitle;
  final bool selected;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Dış boşluk Pressable'ın dışında: örtü ve odak halkası yalnız kartın üstüne çizilsin.
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Pressable(
        onTap: onTap,
        haptic: PressHaptic.selection,
        borderRadius: BorderRadius.circular(18),
        // Radyo durumu Pressable'ın kendi düğümünde (dıştan Semantics işe yaramaz, WCAG 4.1.2).
        checked: selected,
        inMutuallyExclusiveGroup: true,
        child: AnimatedContainer(
          duration: AppDurations.chip,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: p.sf,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? p.teal : Colors.transparent, width: 2),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: AppDurations.chip,
                width: 22,
                height: 22,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? p.teal : p.borderStrong, width: 2)),
                alignment: Alignment.center,
                child: selected ? Container(width: 12, height: 12, decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle)) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                    if (subtitle.isNotEmpty) Text(subtitle, style: AppTypography.body(12, color: p.mut)),
                    // Kalan yer alt satırda: uzun "Dolu · bekleme listesi açık" dar ekranda taşmasın.
                    if (trailing case final t?) Text(t, style: AppTypography.body(12, weight: FontWeight.w900, color: p.ink)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Seçenekli soru (seçim ya da evet/hayır): yatay hap düğmeleri.
class ApplyChoice extends StatelessWidget {
  const ApplyChoice({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.labels,
    this.semanticLabel,
    this.errorText,
  });

  final String label;

  /// Görünenden farklı erişilebilir ad (zorunlu soruda "Soru, zorunlu").
  final String? semanticLabel;

  /// Boş bırakılan zorunlu soruda seçeneklerin altındaki hata (WCAG 3.3.1).
  final String? errorText;
  final List<String> options;

  /// Ekranda gösterilecek metinler (yoksa [options]).
  final List<String>? labels;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Semantics(
        container: true,
        label: semanticLabel ?? label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Text(label, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < options.length; i++)
                  FilterPill(label: labels?[i] ?? options[i], selected: value == options[i], onTap: () => onChanged(options[i])),
              ],
            ),
            if (errorText case final e?) ...[
              const SizedBox(height: 6),
              Text(e, style: AppTypography.body(12, weight: FontWeight.w800, color: p.errorText)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Serbest metin yanıtı; denetleyici kendi durumunu tutar (yeniden çizimde yazılan kaybolmaz).
class ApplyTextAnswer extends StatefulWidget {
  const ApplyTextAnswer({
    super.key,
    required this.label,
    required this.initial,
    required this.maxLength,
    required this.onChanged,
    this.semanticLabel,
    this.errorText,
  });

  final String label, initial;
  final int maxLength;
  final ValueChanged<String> onChanged;

  /// Görünenden farklı erişilebilir ad (zorunlu alanda "Ad *" yerine "Ad, zorunlu").
  final String? semanticLabel;
  final String? errorText;

  @override
  State<ApplyTextAnswer> createState() => _ApplyTextAnswerState();
}

class _ApplyTextAnswerState extends State<ApplyTextAnswer> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxLines = widget.maxLength > 120 ? 3 : 1;
    final formatters = [LengthLimitingTextInputFormatter(widget.maxLength)];
    final a11y = widget.semanticLabel;
    if (a11y == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: AppTextField(
          label: widget.label,
          controller: _controller,
          maxLines: maxLines,
          inputFormatters: formatters,
          textInputAction: TextInputAction.next,
          errorText: widget.errorText,
          onChanged: widget.onChanged,
        ),
      );
    }
    // AppTextField'ın aynısı; yalnız erişilebilir ad görünen "Ad *" yerine "Ad, zorunlu" (WCAG 1.3.1 / 3.3.2).
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Text(widget.label, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink))),
          const SizedBox(height: 6),
          Semantics(
            label: a11y,
            child: TextField(
              controller: _controller,
              maxLines: maxLines,
              inputFormatters: formatters,
              textInputAction: TextInputAction.next,
              onChanged: widget.onChanged,
              style: AppTypography.body(17, color: p.ink),
              decoration: InputDecoration(
                errorText: widget.errorText,
                constraints: maxLines == 1 ? const BoxConstraints(minHeight: 52) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Zorunlu alanın erişilebilir adı: görünen "Ad *" yerine "Ad, zorunlu" (WCAG 1.3.1 / 3.3.2).
String requiredFieldSemantics(AppLocalizations l, String label) => '$label, ${l.a11yRequired}';

/// "* işaretli alanlar zorunludur." — formda bir kez, ilk yıldızlı alandan önce (WCAG 3.3.2).
class RequiredLegend extends StatelessWidget {
  const RequiredLegend({super.key, this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 0)});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(context.l10n.a11yRequiredLegend, style: AppTypography.body(12, weight: FontWeight.w700, color: context.palette.mut)),
  );
}

/// Onay metni alt sayfası: düz metin (sunucuda temizlenmiş) + kapat.
Future<void> showConsentText(BuildContext context, {required String title, required String body}) => AppSheet.show<void>(
  context,
  builder: (ctx) {
    final p = ctx.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(title, style: AppTypography.display(22, color: p.ink))),
        const SizedBox(height: 12),
        Text(body, style: AppTypography.body(14, color: p.ink, height: 1.5)),
        const SizedBox(height: 16),
        AppButton.outline(label: ctx.l10n.commonClose, onPressed: () => Navigator.of(ctx).pop()),
      ],
    );
  },
);
