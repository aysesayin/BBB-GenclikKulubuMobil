// GK-033: panelde yazılan şart başlığı, açıklaması ve beyan cümlesi vatandaşa birebir gösterilir (sözleşme
// `mobil-program-kayit.md` §9). Kayda sunucunun metni geçer; kişi başka bir cümleyi onaylamış olmasın.
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_conditions.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/widgets/condition_parts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _own = 'Bone takacağımı ve en az 25 metre yüzebildiğimi beyan ederim.';

Future<AppLocalizations> _pump(WidgetTester tester, ConditionItem item, {String language = 'tr', double scale = 1}) async {
  tester.view.physicalSize = const Size(320, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: Scaffold(
        body: SingleChildScrollView(
          child: ConditionCard(
            item: item,
            met: item.satisfied(const {}),
            declared: (_) => false,
            onDeclare: (_, {required value}) {},
            onUpload: (_) {},
          ),
        ),
      ),
    ),
  );
  return tester.element(find.byType(ConditionCard)).l10n;
}

ConditionItem _item({String message = _own, String text = _own, bool custom = true, ConditionStatus status = ConditionStatus.missing}) =>
    ConditionItem(
      id: 'k',
      type: 'BECERI_BEYANI',
      required: true,
      title: 'Havuz kuralları',
      message: message,
      status: status,
      declarations: [ConditionDeclaration(code: 'YUZME_BILEN', text: text, customText: custom)],
    );

void main() {
  // Gerçek yazı tipi: test yazı tipi çok daha geniş, taşma ölçümü yanıltırdı.
  setUpAll(() async {
    final loader = FontLoader('Nunito');
    for (final w in [600, 700, 800, 900]) {
      loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-$w.ttf').readAsBytesSync())));
    }
    await loader.load();
  });

  for (final language in ['tr', 'en']) {
    testWidgets('$language: panelde yazılan beyan aynen, bir kez; hazır cümle yok', (tester) async {
      final l = await _pump(tester, _item(), language: language);
      expect(find.text('Havuz kuralları'), findsOneWidget);
      expect(find.text(_own), findsOneWidget);
      expect(find.text(l.svcCondDeclSwim), findsNothing);
    });
  }

  testWidgets('standart cümle (ya da alanı göndermeyen eski sunucu): uygulama dilindeki hazır cümle', (tester) async {
    final l = await _pump(tester, _item(message: '', text: 'Yüzme biliyorum.', custom: false), language: 'en');
    expect(find.text(l.svcCondDeclSwim), findsOneWidget);
    expect(find.text('Yüzme biliyorum.'), findsNothing);
  });

  testWidgets('beyandan farklı açıklama başlığın altında; büyük yazıda taşmaz', (tester) async {
    await _pump(tester, _item(message: 'Bone zorunludur.'), scale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text(_own), findsOneWidget);
    expect(tester.getTopLeft(find.text('Bone zorunludur.')).dy, greaterThan(tester.getTopLeft(find.text('Havuz kuralları')).dy));
    expect(tester.getTopLeft(find.text('Bone zorunludur.')).dy, lessThan(tester.getTopLeft(find.text(_own)).dy));
  });

  testWidgets('şart sağlandıysa kutu yok, yazılan metin açıklama olarak kalır', (tester) async {
    await _pump(tester, _item(status: ConditionStatus.met));
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text(_own), findsOneWidget);
  });
}
