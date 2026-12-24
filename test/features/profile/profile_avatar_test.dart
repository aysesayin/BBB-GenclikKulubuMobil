import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_profile.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/widgets/profile_header.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Profil görseli (`GET profil` `avatarUrl`, Bursa Hesabı `picture` claim'i; değişiklik defteri 2026-12-24): doluysa
/// görsel, boşsa ya da yüklenemezse ad-soyadın baş harfleri.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(body: Center(child: child)),
      ),
    );
    await tester.pump();
  }

  testWidgets('avatarUrl yoksa baş harfler, görsel yok', (tester) async {
    await pump(tester, const ProfileHeader(user: UserProfile(id: 'u1', firstName: 'ece', lastName: 'kaya'), onEditAvatar: null));
    expect(find.text('EK'), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });

  testWidgets('avatarUrl doluysa görsel çizilir; yüklenirken ve yüklenemezse baş harfler', (tester) async {
    const url = 'https://hesap.test/avatar/u1.jpg';
    const user = UserProfile(id: 'u1', firstName: 'Ece', lastName: 'Kaya', avatarUrl: url);
    await pump(tester, const ProfileHeader(user: user, onEditAvatar: null));
    final image = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(image.imageUrl, url);
    // Yüklenirken yer tutucu baş harfler.
    expect(find.text('EK'), findsOneWidget);
    // Yüklenemedi: hata görünümü de baş harfler.
    final context = tester.element(find.byType(CachedNetworkImage));
    final error = image.errorWidget!(context, url, Exception('404'));
    await pump(tester, error);
    expect(find.text('EK'), findsOneWidget);
  });

  testWidgets('boş avatarUrl → baş harfler', (tester) async {
    await pump(tester, const ProfileAvatar(initials: 'EK', avatarUrl: ''));
    expect(find.text('EK'), findsOneWidget);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });
}
