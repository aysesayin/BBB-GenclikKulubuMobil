import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/core/network/token_refresher.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/state_views.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Çocuk profili (`profil=COCUK`) 403'leri: genel "uygun değilsin" yerine veliyi anan kısa metin; oturum kapanmaz.
void main() {
  final tr = lookupAppLocalizations(const Locale('tr'));
  final en = lookupAppLocalizations(const Locale('en'));

  ForbiddenException forbidden(String? code, {String? message, Map<String, Object?> extras = const {}}) =>
      ForbiddenException(code: code, serverMessage: message, extras: extras);

  group('errorMessageFor', () {
    test('cocuk.veli_gerekli → "velin yapabilir" (sunucu metninden önce)', () {
      final e = forbidden(ChildProfileCodes.parentRequired, message: 'Forbidden');
      expect(errorMessageFor(tr, e), 'Bu işlemi velin yapabilir.');
      expect(errorMessageFor(en, e), 'Only your parent can do this.');
      expect(childProfileMessageFor(tr, e), 'Bu işlemi velin yapabilir.');
    });

    test('cocuk.izin_kapali → "velin kapattı" (izin eki ne olursa olsun)', () {
      for (final izin in ['OYUN', 'BUAN', 'FIRSAT', 'HEDIYE']) {
        final e = forbidden(ChildProfileCodes.permissionOff, extras: {ChildProfileCodes.permissionExtra: izin});
        expect(errorMessageFor(tr, e), 'Bu bölüm velin tarafından kapatıldı.');
        expect(errorMessageFor(en, e), 'Your parent has turned off this section.');
      }
    });

    test('bilinmeyen 403 kodu genel metinde kalır', () {
      expect(errorMessageFor(tr, forbidden('buan.yas_uygun_degil')), tr.errorForbidden);
      expect(errorMessageFor(tr, forbidden(null)), tr.errorForbidden);
      expect(childProfileMessageFor(tr, forbidden('buan.yas_uygun_degil')), isNull);
    });

    test('403 olmayan hata aynı kodu taşısa da çocuk metni almaz', () {
      const notFound = NotFoundException(code: ChildProfileCodes.parentRequired);
      expect(childProfileMessageFor(tr, notFound), isNull);
      expect(errorMessageFor(tr, notFound), tr.errorNotFound);
      expect(errorMessageFor(tr, const ConflictException()), tr.errorConflict);
    });
  });

  test('ProblemDetails 403 → ForbiddenException(kod, izin eki); jeton reddi sayılmaz (çıkış yok)', () {
    final options = RequestOptions(path: '/x');
    final e = AppException.fromDio(
      DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: options,
          statusCode: 403,
          data: {'status': 403, 'title': 'Forbidden', 'kod': 'cocuk.izin_kapali', 'izin': 'OYUN'},
        ),
      ),
    );
    expect(e, isA<ForbiddenException>());
    expect(e.code, ChildProfileCodes.permissionOff);
    expect(e.extras[ChildProfileCodes.permissionExtra], 'OYUN');
    expect(errorMessageFor(tr, e), 'Bu bölüm velin tarafından kapatıldı.');
    expect(TokenRefresher.isRejection(403, ChildProfileCodes.parentRequired), isFalse);
    expect(TokenRefresher.isRejection(403, ChildProfileCodes.permissionOff), isFalse);
  });

  testWidgets('ErrorStateView: cocuk.veli_gerekli → veli metni, genel "uygun değilsin" yok', (tester) async {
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
        home: Scaffold(
          body: ErrorStateView(error: const ForbiddenException(code: ChildProfileCodes.parentRequired), onRetry: () async {}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Bu işlemi velin yapabilir.'), findsOneWidget);
    expect(find.text('Bu içerik için uygun değilsin.'), findsNothing);
    expect(find.text('Tekrar dene'), findsOneWidget);
  });
}
