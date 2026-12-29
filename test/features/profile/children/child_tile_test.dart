// Çocuk satırı: profil görseli; görsel yoksa ve yüklenirken baş harf.
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_profile.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/widgets/child_tile.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../events/discover_test_app.dart';

void main() {
  const ela = ChildProfile(id: 'c', displayName: 'Ela Ö.', initial: 'E', age: 10);

  Future<void> pump(WidgetTester tester, ChildProfile child) async {
    final prefs = await testUiPrefs();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: prefs,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: ChildTile(child: child, index: 0)),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('görsel varsa çizilir, yüklenirken baş harf; yoksa yalnız baş harf', (tester) async {
    await pump(tester, ela.copyWith(avatarUrl: 'https://hesap.test/c.webp'));
    expect(tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage)).imageUrl, 'https://hesap.test/c.webp');
    expect(find.text('E'), findsOneWidget);
    await pump(tester, ela);
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.text('E'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
