// SSS sayfası: kategoriler `icerik/sss/kategoriler`'den gelirse sorular panel sırasıyla başlıklar altında; uç yoksa
// (404 → depo boş liste) eskisi gibi düz liste, hata gösterilmez. Odak sorusu kendi grubunda açık gelir.
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/site_content.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/support.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/faq/view/faq_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/support/widgets/support_lists.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements ContentRepository {}

const _items = [
  FaqItem(id: 'g1', question: 'Üyelik ücretli mi?', answer: 'Hayır.', category: 'GENEL'),
  FaqItem(id: 'h1', question: 'Havuza bone gerekir mi?', answer: 'Evet, zorunlu.', category: 'HAVUZ'),
  FaqItem(id: 'x1', question: 'Kodsuz soru?', answer: 'Yanıt.'),
];

void main() {
  late _Repo repo;
  late UiPrefsController prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = UiPrefsController(await CacheStore.create());
  });

  setUp(() {
    repo = _Repo();
    sl.allowReassignment = true;
    sl.registerSingleton<ContentRepository>(repo);
    when(() => repo.faq()).thenAnswer((_) async => const Success(_items));
    when(() => repo.pageSlider(any())).thenAnswer((_) async => const Success(null));
  });

  tearDown(sl.reset);

  Future<void> pump(WidgetTester tester, {String? focusId}) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: FaqView(focusId: focusId),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('kategoriler panel sırasıyla başlık; listede olmayan soru sonda başlıksız; odak kendi grubunda açık', (tester) async {
    when(() => repo.faqCategories()).thenAnswer(
      (_) async => const [FaqCategoryInfo(code: 'HAVUZ', name: 'Havuz', order: 1), FaqCategoryInfo(code: 'GENEL', name: 'Genel', order: 2)],
    );
    await pump(tester, focusId: 'g1');
    final headers = tester.widgetList<SectionHeader>(find.byType(SectionHeader)).map((h) => h.title).toList();
    expect(headers, ['Havuz', 'Genel']);
    expect(find.byType(FaqList), findsNWidgets(3));
    final lists = tester.widgetList<FaqList>(find.byType(FaqList)).toList();
    expect(lists.map((l) => l.items.map((f) => f.id).toList()), [['h1'], ['g1'], ['x1']]);
    expect(lists.map((l) => l.openIndex), [-1, 0, -1], reason: 'odak sorusu Genel grubunda açık');
    expect(tester.getTopLeft(find.text('Havuz')).dy, lessThan(tester.getTopLeft(find.text('Genel')).dy));

    await tester.tap(find.text('Havuza bone gerekir mi?'));
    await tester.pump(const Duration(milliseconds: 400));
    final after = tester.widgetList<FaqList>(find.byType(FaqList)).map((l) => l.openIndex).toList();
    expect(after, [0, -1, -1], reason: 'tek soru açık; açık soru gruplar arasında taşınır');
  });

  testWidgets('kategori ucu yok (404 → boş liste): eskisi gibi tek düz liste, başlık ya da hata yok', (tester) async {
    when(() => repo.faqCategories()).thenAnswer((_) async => const <FaqCategoryInfo>[]);
    await pump(tester);
    expect(find.byType(SectionHeader), findsNothing);
    expect(tester.widget<FaqList>(find.byType(FaqList)).items, hasLength(3));
    expect(find.byType(ErrorStateView), findsNothing);
  });
}
