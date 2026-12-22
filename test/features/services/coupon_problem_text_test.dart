import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/view_model/cart_data.dart';
import 'package:bbb_genclik_kulubu_app/features/services/cart/widgets/coupon_code.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kupon sayfasının uyarısı: geçersiz kuponda kupon metni, başka hatada (çocuk profili 403, ağ …) ortak hata metni.
void main() {
  final tr = lookupAppLocalizations(const Locale('tr'));

  group('couponProblemText', () {
    test('geçersiz kupon: sunucunun sebebi, yoksa kupon uyarısı', () {
      expect(couponProblemText(tr, const CouponProblem.invalid('Süresi dolmuş.')), 'Süresi dolmuş.');
      expect(couponProblemText(tr, const CouponProblem.invalid()), tr.svcCouponCodeInvalid);
      expect(couponProblemText(tr, const CouponProblem.invalid(' ')), tr.svcCouponCodeInvalid);
    });

    test('çocuk profili 403: velinin/iznin metni, "kupon geçersiz" değil', () {
      const parent = CouponProblem.error(ForbiddenException(code: 'cocuk.veli_gerekli', serverMessage: 'Forbidden'));
      const off = CouponProblem.error(ForbiddenException(code: 'cocuk.izin_kapali', extras: {'izin': 'FIRSAT'}));
      expect(couponProblemText(tr, parent), tr.errorChildParentRequired);
      expect(couponProblemText(tr, off), tr.errorChildPermissionOff);
    });

    test('ağ / sunucu hatası: ortak metin', () {
      expect(couponProblemText(tr, const CouponProblem.error(NetworkException())), isNot(tr.svcCouponCodeInvalid));
      expect(couponProblemText(tr, const CouponProblem.error(ServerException())), tr.errorMessage);
      expect(couponProblemText(tr, const CouponProblem.error(ServerException(serverMessage: 'Bakımda.'))), 'Bakımda.');
    });
  });

  testWidgets('sayfa: çocuk 403 alanın altında velinin metniyle, sayfa açık kalır', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => CouponCodeSheet.show(
                context,
                onApply: (_) async => const CouponProblem.error(ForbiddenException(code: 'cocuk.veli_gerekli')),
              ),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'genc40');
    await tester.tap(find.text(tr.svcCouponCodeApply));
    await tester.pumpAndSettle();
    expect(find.text(tr.errorChildParentRequired), findsOneWidget);
    expect(find.text(tr.svcCouponCodeInvalid), findsNothing);
    expect(find.text(tr.svcCouponCodeTitle), findsWidgets, reason: 'sayfa kapanmadı');
  });
}
