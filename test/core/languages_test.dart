import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/locale_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/formatters.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/sports.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_tabs_header.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/settings/widgets/appearance_card.dart';
import 'package:bbb_genclik_kulubu_app/features/services/widgets/group_format.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../features/events/discover_test_app.dart';

/// Arayüzün altı dili: metinler yüklenir, Arapça sağdan sola, tarih Latin rakamla.
void main() {
  test('her dilin metinleri var; adı ve çevirisi eksik dil yok', () {
    expect({for (final l in AppLocalizations.supportedLocales) l.languageCode}, LocaleController.supported.toSet());
    expect(LocaleController.names.keys, LocaleController.supported);
    final titles = {for (final c in LocaleController.supported) lookupAppLocalizations(Locale(c)).profileLanguage};
    expect(titles, hasLength(LocaleController.supported.length), reason: 'çevrilmemiş dil Türkçe metne düşerdi');
  });

  test('yalnız tr/en içerik: Türkçe dışında İngilizce', () {
    expect([for (final c in LocaleController.supported) LocaleController.trOrEn(c)], ['tr', 'en', 'en', 'en', 'en', 'en']);
  });

  test('Arapça tarih ve saat Latin rakamla', () async {
    for (final c in LocaleController.supported) {
      await initializeDateFormatting(c);
    }
    DateFormat.useNativeDigitsByDefaultFor('ar', false);
    final d = DateTime(2026, 12, 21, 18, 5);
    for (final c in LocaleController.supported) {
      expect(Fmt.time(d, c), '18:05', reason: c);
      expect(Fmt.fullDate(d, c), allOf(contains('21'), contains('2026')), reason: c);
    }
  });

  test('gün ve ay sırası dilin kendi yazımıyla', () async {
    for (final c in LocaleController.supported) {
      await initializeDateFormatting(c);
    }
    final d = DateTime(2026, 12, 23, 9, 30);
    String f(String p, String c) => Fmt.pattern(p, c).format(d);
    expect([for (final p in ['d MMMM', 'd MMMM EEEE', 'd MMM HH:mm', 'd MMM y']) f(p, 'tr')], ['23 Aralık', '23 Aralık Çarşamba', '23 Ara 09:30', '23 Ara 2026']);
    expect([for (final p in ['d MMMM', 'd MMMM EEEE', 'EEEE d MMMM', 'd MMM HH:mm', 'd MMM yyyy']) f(p, 'zh')], ['12月23日', '12月23日 星期三', '12月23日 星期三', '12月23日 09:30', '2026年12月23日']);
    expect([for (final p in ['d MMMM', 'EEEE d MMMM', 'd MMMM y']) f(p, 'de')], ['23. Dezember', 'Mittwoch 23. Dezember', '23. Dezember 2026']);

    final a = DateTime(2026, 10, 24), b = DateTime(2026, 10, 26);
    expect([for (final c in ['tr', 'de', 'zh']) Fmt.dayRange(a, b, 'MMMM', c)], [('24', '26 Ekim'), ('24.', '26. Oktober'), ('10月24日', '26日')]);
  });

  test('uygulamanın kendi metinleri: görev sıklığı ve yaş grubu her dilde; tanınmayan metin aynen', () {
    final tr = lookupAppLocalizations(const Locale('tr')), de = lookupAppLocalizations(const Locale('de'));
    const known = ['Günde 1', '3 günde 1', 'Haftada 2', '2 haftada 1', 'Ayda 4', '1 kez'];
    expect([for (final t in known) buanFrequencyText(tr, t)], known);
    expect([for (final t in known) buanFrequencyText(de, t)], everyElement(isNot(anyOf(known))));
    expect(buanFrequencyText(de, '6.240 / 8.000 adım'), '6.240 / 8.000 adım');

    String age(AppLocalizations l, String id) => GroupFormat.ageGroup(l, AgeGroup(id: id, label: 'kendi adı'));
    expect([for (final id in ['age-7-9', 'age-18-x', 'age-x-12', 'age-x-x', 'minik']) age(tr, id)], ['7–9 yaş', '18+ yaş', '12 yaş ve altı', 'Tüm yaşlar', 'kendi adı']);
    expect(age(de, 'age-7-9'), isNot(contains('yaş')));
  });

  test('Arapçada artı ve eksi işareti sayının solunda kalır; öteki dillerde görünmez im yok', () {
    addTearDown(() => Fmt.signMark = '');
    expect(Fmt.signed(750), '+750');
    Fmt.signMark = '\u200E';
    expect(Fmt.signed(750), '\u200E+750');
    expect(Fmt.signed(-8000), '\u200E−8.000');
    expect(lookupAppLocalizations(const Locale('ar')).eventCheckInBadge('150'), contains('\u200E+150'));
  });

  testWidgets('dil çipleri: hepsi kendi adıyla, seçim kodu bildirir', (tester) async {
    String? picked;
    await pumpDiscoverScreen(
      tester,
      Scaffold(body: LanguageChips(languages: LocaleController.supported, language: 'tr', onChanged: (c) => picked = c)),
      size: const Size(320, 640),
    );
    for (final name in LocaleController.names.values) {
      expect(find.text(name), findsOneWidget);
    }
    await tester.tap(find.text('العربية'));
    expect(picked, 'ar');
    expect(tester.takeException(), isNull);
  });

  testWidgets('sağdan sola: yön gösteren ikonlar aynalanır, ötekiler aynı kalır', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Directionality(textDirection: TextDirection.rtl, child: Row(children: [AppIcon(AppIcons.back), AppIcon(AppIcons.search)])),
      ),
    );
    final pics = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
    expect([for (final s in pics) (s.bytesLoader, s.matchTextDirection).$2], [true, false]);
  });
}
