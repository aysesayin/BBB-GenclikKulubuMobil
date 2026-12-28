import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../content/widgets/safe_html_text.dart';

/// Akordeon bölümü: başlık + madde listesi ya da [html] (sunucuda temizlenmiş zengin metin, `SafeHtmlText`).
class DetailSection {
  const DetailSection(this.title, [this.items = const [], this.html]);

  /// Fırsat açıklaması gibi biçimli gövde (madde imi yok).
  const DetailSection.html(this.title, String this.html) : items = const [];

  final String title;
  final List<String> items;
  final String? html;
}

/// Açıklama / Şartlar / Geçerlilik / Yaş sınırı akordeonu (tek bölüm açık).
class DetailAccordion extends StatelessWidget {
  const DetailAccordion({super.key, required this.sections, required this.expanded, required this.onToggle});

  final List<DetailSection> sections;
  final int expanded;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < sections.length; i++)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: p.line)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Pressable(
                    onTap: () => onToggle(i),
                    haptic: PressHaptic.selection,
                    child: Semantics(
                      expanded: expanded == i,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                sections[i].title,
                                style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink),
                              ),
                            ),
                            AnimatedRotation(
                              turns: expanded == i ? .5 : 0,
                              duration: AppDurations.fast,
                              child: AppIcon(AppIcons.chevronDown, size: 20, color: p.ink, strokeWidth: 2.6),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: AppDurations.fast,
                    alignment: Alignment.topCenter,
                    child: expanded == i ? _body(context, sections[i]) : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Widget _body(BuildContext context, DetailSection s) => switch (s.html) {
  final html? => Padding(
    padding: const EdgeInsetsDirectional.only(start: 6, bottom: 14),
    child: SafeHtmlText(html, color: context.palette.mut),
  ),
  null => _Bullets(items: s.items),
};

class _Bullets extends StatelessWidget {
  const _Bullets({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTypography.body(14, weight: FontWeight.w600, height: 1.5, color: p.mut);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•', style: style),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t, style: style)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
