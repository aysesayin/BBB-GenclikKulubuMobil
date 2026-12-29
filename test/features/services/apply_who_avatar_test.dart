// "Kim için" kartları: oturum sahibinin ve çocuğun profil görseli; görsel yokken baş harf.
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/features/services/apply/widgets/apply_form_sections.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import '../events/discover_test_app.dart';

class _Session extends Mock implements SessionController {}

const _url = 'https://hesap.test/a1.webp';
const _self = Participant(id: 'u', name: 'Deniz Kaya', age: 19, relation: Relation.self);
const _child = Participant(id: 'c', name: 'Ece Kaya', age: 9, relation: Relation.child);

void main() {
  Future<void> pump(WidgetTester tester, {String? url, List<Participant> people = const [_self, _child]}) async {
    final session = _Session();
    when(() => session.user).thenReturn(SessionUser(id: 'u', firstName: 'Deniz', lastName: 'Kaya', avatarUrl: url));
    final prefs = await testUiPrefs();
    await tester.pumpWidget(
      MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider.value(value: prefs),
          ChangeNotifierProvider<SessionController>.value(value: session),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(child: ApplyWhoPicker(participants: people, selectedId: 'u', onSelect: (_) {})),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('oturumdaki görsel yalnız "Kendim" kartında çizilir; yüklenirken baş harf görünür', (tester) async {
    await pump(tester, url: _url);
    expect(tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage)).imageUrl, _url);
    expect(find.text('D'), findsOneWidget, reason: 'yüklenirken baş harf');
    expect(find.text('E'), findsOneWidget, reason: 'görseli olmayan çocukta baş harf');
    expect(tester.takeException(), isNull);
  });

  testWidgets('çocuğun görseli kendi kartında çizilir', (tester) async {
    const childUrl = 'https://hesap.test/c.webp';
    await pump(tester, people: [_self, _child.copyWith(avatarUrl: childUrl)]);
    expect(tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage)).imageUrl, childUrl);
    expect(find.text('E'), findsOneWidget, reason: 'yüklenirken baş harf');
    expect(tester.takeException(), isNull);
  });

  testWidgets('görsel yoksa ve misafir kartında baş harf kalır', (tester) async {
    await pump(tester);
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.text('D'), findsOneWidget);
    await pump(tester, url: _url, people: const []);
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.text('K'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
