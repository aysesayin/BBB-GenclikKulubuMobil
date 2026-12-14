import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_approval.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_profile.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/profile_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/child_approval_inbox_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/view_model/child_approval_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/widgets/child_approval_inbox_card.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/children/widgets/child_approval_sheet.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/widgets/profile_header.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'helpers.dart';

const _can = ChildProfile(id: 'chd-can', displayName: 'Can Ö.', initial: 'C', age: 7);

Widget _app(Widget home) => MaterialApp(
  theme: AppTheme.light,
  locale: const Locale('tr'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: Scaffold(body: home),
);

void main() {
  late MockProfileRepository repo;

  setUpAll(() async {
    registerProfileFallbacks();
    await initializeDateFormatting('tr');
  });

  setUp(() async {
    repo = MockProfileRepository();
    await sl.reset();
    sl.registerSingleton<ProfileRepository>(repo);
  });

  testWidgets('gelen istek kartı: satır, red onayı, snack; liste boşalınca kart çizilmez', (tester) async {
    when(() => repo.incomingChildApprovals()).thenAnswer(
      (_) async => Success([
        IncomingChildApproval(
          id: 'in-1',
          requesterMaskedName: 'Me*** Ka**',
          childName: 'Deniz S.',
          expiresAt: DateTime.utc(2026, 12, 15, 8),
        ),
      ]),
    );
    when(() => repo.decideChildApproval('in-1', approve: false)).thenAnswer((_) async => const Success(null));
    final inbox = ChildApprovalInboxViewModel(repo);
    await inbox.load();
    await tester.pumpWidget(_app(ChangeNotifierProvider.value(value: inbox, child: ListView(children: const [ChildApprovalInboxCard()]))));

    expect(find.text('Onay bekleyen istekler'), findsOneWidget);
    expect(find.text('Me*** Ka**, Deniz S. için veli olmak istiyor'), findsOneWidget);
    expect(find.textContaining('Son geçerlilik: 15 Aralık 2026'), findsOneWidget);

    await tester.tap(find.text('Reddet'));
    await tester.pumpAndSettle();
    expect(find.text('İsteği reddet'), findsOneWidget);
    await tester.tap(find.text('Reddet').last);
    await tester.pumpAndSettle();

    verify(() => repo.decideChildApproval('in-1', approve: false)).called(1);
    expect(find.text('İstek reddedildi.'), findsOneWidget);
    expect(find.text('Onay bekleyen istekler'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('onay sheet\'i: veli seçenekleri → onay iste → kod → onaylandı sonucu', (tester) async {
    when(
      () => repo.requestChildApproval(selectionId: 'sec-1', idempotencyKey: any(named: 'idempotencyKey')),
    ).thenAnswer(
      (_) async => const Success(
        ChildApprovalRequest(
          id: 'req-1',
          status: ChildApprovalStatus.pending,
          parentMaskedName: 'Ay** Yı****',
          codeChannel: 'sms',
          codeSent: true,
          resendSeconds: 60,
        ),
      ),
    );
    when(() => repo.submitChildApprovalCode('req-1', '654321')).thenAnswer(
      (_) async => const Success(
        ChildApprovalRequest(id: 'req-1', status: ChildApprovalStatus.approved, profileId: 'chd-can', children: [_can]),
      ),
    );
    ChildApprovalResult? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showChildApprovalSheet(context, const [
              ChildApprovalParent(selectionId: 'sec-1', maskedName: 'Ay** Yı****', phoneEnding: '42', codeChannel: 'sms'),
              ChildApprovalParent(selectionId: 'sec-2', maskedName: 'Me*** Ka**'),
            ]),
            child: const Text('aç'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();

    expect(find.text('Velinin onayı gerekli'), findsOneWidget);
    expect(find.text('Kod, sonu 42 ile biten telefona gider'), findsOneWidget);
    expect(find.text('Kod gönderilemiyor; veli yalnız hesabından onaylayabilir'), findsOneWidget);

    await tester.tap(find.text('Onay iste'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Velinin kodunu gir'), findsOneWidget);
    expect(find.text('Durumu yenile'), findsOneWidget);
    expect(find.text('İsteği iptal et'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '654321');
    await tester.tap(find.text('Kodu onayla'));
    await tester.pumpAndSettle();

    expect(result?.outcome, ChildApprovalOutcome.approved);
    expect(result?.request?.added, _can);
    expect(find.text('Velinin kodunu gir'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profil başlığı: kullanıcı kodu ABCD-EFGH, aynı biçimle kopyalanır; kod yoksa satır yok', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(_app(ProfileHeader(user: demoUser.copyWith(userCode: 'K7M2P9QX'), onEditAvatar: () {})));
    expect(find.text('Kullanıcı kodun'), findsOneWidget);
    expect(find.text('K7M2-P9QX'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Kullanıcı kodunu kopyala'));
    await tester.pump();
    expect(copied, ['K7M2-P9QX']);
    expect(find.text('Kopyalandı'), findsOneWidget);

    await tester.pumpWidget(_app(ProfileHeader(user: demoUser, onEditAvatar: () {})));
    expect(find.text('Kullanıcı kodun'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
