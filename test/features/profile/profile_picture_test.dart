import 'dart:io';
import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/profile_picture.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/profile_picture_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/picture/profile_picture_flow.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/picture/view_model/profile_photo_check.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/picture/view_model/profile_picture_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/picture/widgets/child_picture_section.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/picture/widgets/profile_picture_sheet.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/picture/widgets/profile_picture_texts.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/view_model/picked_document.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/view_model/profile_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

class _MockRepo extends Mock implements ProfilePictureRepository {}

class _MockSecure extends Mock implements SecureStorage {}

const _fox = ProfileAvatarOption(id: 'a1', name: 'Tilki', url: 'https://hesap.test/a1.webp');
const _owl = ProfileAvatarOption(id: 'a2', name: 'Baykuş', url: 'https://hesap.test/a2.webp');

const _adult = ProfilePicture(status: ProfilePictureStatus.open, kind: ProfilePictureKind.none, photoUploadable: true, avatars: [_fox, _owl]);
const _teen = ProfilePicture(status: ProfilePictureStatus.open, kind: ProfilePictureKind.avatar, avatarId: 'a1', url: 'https://hesap.test/a1.webp', avatars: [_fox, _owl]);

final _jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0]);
final _heic = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 0x68, 0x65, 0x69, 0x63]);

void main() {
  late _MockRepo repo;
  final l = lookupAppLocalizations(const Locale('tr'));

  setUp(() => repo = _MockRepo());

  ProfilePictureViewModel vmOf({String? childId, bool enabled = true, Uint8List? head, List<String>? keys}) {
    final queue = [...?keys];
    var n = 0;
    return ProfilePictureViewModel(
      repo,
      childId: childId,
      enabled: enabled,
      keyFactory: () => queue.isNotEmpty ? queue.removeAt(0) : 'key-${++n}',
      readHead: (_) async => head ?? _jpeg,
    );
  }

  group('düğme', () {
    test('GET 404 (backend henüz yok): düğme yok, hata gösterilmez', () async {
      when(() => repo.picture()).thenAnswer((_) async => const Failure(NotFoundException()));
      final vm = vmOf();
      await vm.load();
      expect(vm.showButton, isFalse);
      expect(vm.info, isNull);
    });

    test('kodla / PIN ile bağlı çocuk cihazı: istek yok, düğme yok', () async {
      expect(profilePictureAllowed(const ChildAccess(isChild: true, linkPath: ChildLinkPath.code)), isFalse);
      expect(profilePictureAllowed(const ChildAccess(isChild: true, linkPath: ChildLinkPath.assign, pinSet: true)), isFalse);
      expect(profilePictureAllowed(const ChildAccess(isChild: true, linkPath: ChildLinkPath.selfLogin)), isTrue);
      expect(profilePictureAllowed(ChildAccess.adult), isTrue);
      final vm = vmOf(enabled: false);
      await vm.load();
      expect(vm.showButton, isFalse);
      verifyNever(() => repo.picture(childId: any(named: 'childId')));
    });

    test('her durum: açık ve yeniden bağlan → düğme; yakında ve veli gerekli → yok', () async {
      for (final (status, shown) in [
        (ProfilePictureStatus.open, true),
        (ProfilePictureStatus.reconnect, true),
        (ProfilePictureStatus.comingSoon, false),
        (ProfilePictureStatus.parentRequired, false),
      ]) {
        final info = status == ProfilePictureStatus.open ? _adult : ProfilePicture(status: status);
        when(() => repo.picture()).thenAnswer((_) async => Success(info));
        final vm = vmOf();
        await vm.load();
        expect(vm.showButton, shown, reason: '$status');
      }
    });

    test('düğme metni: yetişkin, çocuk oturumu, velinin çocuğu', () {
      expect(profilePictureButtonText(l, forChild: false, childSession: false), 'Fotoğrafını değiştir');
      expect(profilePictureButtonText(l, forChild: false, childSession: true), 'Avatarını değiştir');
      expect(profilePictureButtonText(l, forChild: true, childSession: false), 'Avatarı değiştir');
    });
  });

  group('fotoğraf denetimi', () {
    test('tür ilk baytlardan: JPEG, PNG, WebP geçer; HEIC geçmez', () {
      expect(profilePhotoMime(_jpeg), 'image/jpeg');
      expect(profilePhotoMime(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])), 'image/png');
      expect(profilePhotoMime(Uint8List.fromList([0x52, 0x49, 0x46, 0x46, 1, 2, 3, 4, 0x57, 0x45, 0x42, 0x50])), 'image/webp');
      expect(profilePhotoMime(_heic), isNull);
      expect(profilePhotoMime(null), isNull);
    });

    test('10 MB üstü ve izinsiz tür gönderilmeden reddedilir (site metniyle)', () async {
      when(() => repo.picture()).thenAnswer((_) async => const Success(_adult));
      final big = vmOf();
      await big.load();
      await big.pickPhoto(const PickedDocument(path: '/a.jpg', name: 'a.jpg', sizeBytes: profilePhotoMaxBytes + 1));
      expect(big.photoIssue, ProfilePhotoIssue.size);
      expect(big.photo, isNull);
      expect(big.canSave, isFalse);
      expect(profilePhotoIssueText(l, ProfilePhotoIssue.size), 'Fotoğraf en çok 10 MB olabilir.');

      final heic = vmOf(head: _heic);
      await heic.load();
      await heic.pickPhoto(const PickedDocument(path: '/a.jpg', name: 'a.jpg', sizeBytes: 1000));
      expect(heic.photoIssue, ProfilePhotoIssue.type);
      expect(profilePhotoIssueText(l, ProfilePhotoIssue.type), 'Yalnız JPEG, PNG ya da WebP yükleyebilirsin.');
      verifyNever(() => repo.uploadPhoto(path: any(named: 'path'), mime: any(named: 'mime'), key: any(named: 'key')));
    });
  });

  group('kaydet', () {
    test('avatar seçimi: yeni key, başarıda bilgi ve onChanged yeni adresle', () async {
      when(() => repo.picture()).thenAnswer((_) async => const Success(_adult));
      const saved = ProfilePicture(status: ProfilePictureStatus.open, kind: ProfilePictureKind.avatar, avatarId: 'a2', url: 'https://hesap.test/a2.webp', photoUploadable: true, avatars: [_fox, _owl]);
      when(() => repo.selectAvatar('a2', childId: null, key: 'key-1')).thenAnswer((_) async => const Success(saved));
      final vm = vmOf();
      await vm.load();
      ProfilePicture? changed;
      vm.onChanged = (p) => changed = p;
      vm
        ..beginEdit()
        ..selectAvatar('a2');
      expect(vm.previewUrl, 'https://hesap.test/a2.webp');
      expect(await vm.save(), ProfilePictureOutcome.changed);
      expect(changed?.url, 'https://hesap.test/a2.webp');
      expect(vm.info, saved);
    });

    test('yanıt yok: aynı key ile yeniden; yeni seçimde yeni key', () async {
      when(() => repo.picture()).thenAnswer((_) async => const Success(_adult));
      when(() => repo.selectAvatar(any(), childId: any(named: 'childId'), key: any(named: 'key')))
          .thenAnswer((_) async => const Failure(NetworkException()));
      final vm = vmOf();
      await vm.load();
      vm
        ..beginEdit()
        ..selectAvatar('a1');
      await vm.save();
      await vm.save();
      verify(() => repo.selectAvatar('a1', childId: null, key: 'key-1')).called(2);
      expect(profilePictureErrorText(l, vm.error!), 'İstek gönderilemedi; bağlantını denetleyip tekrar dene.');
      vm.selectAvatar('a2');
      await vm.save();
      verify(() => repo.selectAvatar('a2', childId: null, key: 'key-2')).called(1);
    });

    test('fotoğraf: denetimden geçen dosya MIME ile gider; kaldırma "removed" döner', () async {
      when(() => repo.picture()).thenAnswer((_) async => const Success(_adult));
      when(() => repo.uploadPhoto(path: '/p.jpg', mime: 'image/jpeg', key: 'key-1')).thenAnswer(
        (_) async => const Success(ProfilePicture(status: ProfilePictureStatus.open, kind: ProfilePictureKind.photo, url: 'https://hesap.test/f.jpg', photoUploadable: true)),
      );
      when(() => repo.remove(childId: null, key: 'key-2')).thenAnswer(
        (_) async => const Success(ProfilePicture(status: ProfilePictureStatus.open, kind: ProfilePictureKind.none, photoUploadable: true)),
      );
      final vm = vmOf();
      await vm.load();
      vm.beginEdit();
      await vm.pickPhoto(const PickedDocument(path: '/p.jpg', name: 'p.jpg', sizeBytes: 2000));
      expect(vm.photo?.mime, 'image/jpeg');
      expect(await vm.save(), ProfilePictureOutcome.changed);
      expect(await vm.remove(), ProfilePictureOutcome.removed);
    });

    test('sunucunun dosya hatası alanın altında; izin yetmiyorsa yeniden bağlan', () async {
      when(() => repo.picture()).thenAnswer((_) async => const Success(_adult));
      when(() => repo.uploadPhoto(path: any(named: 'path'), mime: any(named: 'mime'), key: any(named: 'key')))
          .thenAnswer((_) async => const Failure(ServerException(statusCode: 413, code: 'profil_gorseli.cok_buyuk')));
      when(() => repo.selectAvatar(any(), childId: any(named: 'childId'), key: any(named: 'key')))
          .thenAnswer((_) async => const Failure(ValidationException(code: 'profil_gorseli.scope_yetersiz')));
      final vm = vmOf();
      await vm.load();
      vm.beginEdit();
      await vm.pickPhoto(const PickedDocument(path: '/p.jpg', name: 'p.jpg', sizeBytes: 2000));
      await vm.save();
      expect(vm.photo, isNull);
      expect(profilePictureErrorText(l, vm.photoError!), 'Fotoğraf en çok 10 MB olabilir.');
      vm.selectAvatar('a2');
      await vm.save();
      expect(vm.reconnectNeeded, isTrue);
    });

    test('503 kapalı: metin gösterilir, düğme gider', () async {
      when(() => repo.picture()).thenAnswer((_) async => const Success(_adult));
      when(() => repo.selectAvatar(any(), childId: any(named: 'childId'), key: any(named: 'key')))
          .thenAnswer((_) async => const Failure(MaintenanceException(code: 'profil_gorseli.kapali')));
      final vm = vmOf();
      await vm.load();
      vm
        ..beginEdit()
        ..selectAvatar('a2');
      await vm.save();
      expect(vm.showButton, isFalse);
      expect(profilePictureErrorText(l, vm.error!), 'Profil görseli bu sitede henüz değiştirilemiyor.');
    });
  });

  test('hata kodu → site metni (403 / 404 / 413 / 503, 429 bekleme)', () {
    expect(profilePictureErrorText(l, const ForbiddenException(code: 'profil_gorseli.yas_siniri')),
        'Fotoğrafı yalnız 18 yaşını dolduranlar kendi profiline yükleyebilir.');
    expect(profilePictureErrorText(l, const ForbiddenException(code: 'profil_gorseli.veli_gerekli')),
        'Profil görselini velin kendi hesabından değiştirebilir.');
    expect(profilePictureErrorText(l, const NotFoundException(code: 'profil_gorseli.cocuk_bulunamadi')), 'Çocuk bulunamadı; listeyi yenile.');
    expect(profilePictureErrorText(l, const NotFoundException(code: 'profil_gorseli.avatar_bulunamadi')),
        'Bu avatar artık seçilemiyor; başka bir avatar seç.');
    expect(profilePictureErrorText(l, const ServerException(statusCode: 413, code: 'profil_gorseli.cok_buyuk')), 'Fotoğraf en çok 10 MB olabilir.');
    expect(profilePictureErrorText(l, const ServerException(statusCode: 413)), 'Fotoğraf en çok 10 MB olabilir.');
    expect(profilePictureErrorText(l, const MaintenanceException(code: 'profil_gorseli.kapali')), 'Profil görseli bu sitede henüz değiştirilemiyor.');
    expect(profilePictureErrorText(l, const MaintenanceException(code: 'profil_gorseli.merkez_ulasilamiyor')),
        "Bursa Hesabı'na şu anda ulaşılamıyor; biraz sonra tekrar dene.");
    expect(profilePictureErrorText(l, const RateLimitException(code: 'profil_gorseli.cok_sik', retryAfterSeconds: 30)),
        'Çok sık denendi. 30 saniye sonra tekrar dene.');
  });

  group('başarıda profil görseli hemen yenilenir', () {
    test('profil ekranı: başlığın görseli dönen adres', () async {
      final profile = MockProfileRepository();
      when(profile.me).thenAnswer((_) async => const Success(demoUser));
      when(profile.stats).thenAnswer((_) async => const Success(demoStats));
      final vm = ProfileViewModel(profile);
      await vm.load();
      vm.applyPicture('https://hesap.test/a2.webp');
      expect(vm.state.dataOrPrevious?.user.avatarUrl, 'https://hesap.test/a2.webp');
      vm.applyPicture('http://güvensiz');
      expect(vm.state.dataOrPrevious?.user.avatarUrl, isNull);
      verify(profile.me).called(1);
    });

    test('oturum kullanıcısı: adres yazılır ve saklanır', () async {
      SharedPreferences.setMockInitialValues({});
      final secure = _MockSecure();
      when(() => secure.saveTokens(access: any(named: 'access'), refresh: any(named: 'refresh'))).thenAnswer((_) async {});
      final session = SessionController(secure: secure, cache: await CacheStore.create());
      await session.signIn(accessToken: 'a', refreshToken: 'r', user: const SessionUser(id: 'u1', firstName: 'Ece', lastName: 'Kaya'));
      await session.updateAvatar('https://hesap.test/a2.webp');
      expect(session.user?.avatarUrl, 'https://hesap.test/a2.webp');
    });
  });

  group('pencere', () {
    // Gerçek yazı tipi: test yazı tipi çok daha geniş, taşma ölçümü yanıltırdı.
    setUpAll(() async {
      final loader = FontLoader('Nunito');
      for (final w in [600, 700, 800, 900]) {
        loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-$w.ttf').readAsBytesSync())));
      }
      await loader.load();
    });

    Future<void> pumpSheet(WidgetTester tester, ProfilePictureViewModel vm, {double scale = 1}) async {
      vm.beginEdit();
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ChangeNotifierProvider.value(
                value: vm,
                child: const ProfilePictureSheetBody(title: 'Fotoğrafını değiştir', initials: 'AS'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('18 yaş üstü: avatarlar, yükleme; avatarlar radyo grubu ve adlı', (tester) async {
      when(() => repo.picture()).thenAnswer((_) async => const Success(_adult));
      final vm = vmOf();
      await vm.load();
      await pumpSheet(tester, vm);
      expect(find.text('Hazır avatarlar'), findsOneWidget);
      expect(find.byKey(const Key('profilePictureUpload')), findsOneWidget);
      expect(find.byKey(const Key('profilePictureRemove')), findsNothing, reason: 'tur = yok iken Kaldır yok');
      final semantics = tester.ensureSemantics();
      await tester.tap(find.byKey(const Key('profileAvatar-a2')));
      await tester.pump();
      expect(
        tester.getSemantics(find.byKey(const Key('profileAvatar-a2'))),
        matchesSemantics(label: 'Baykuş', isChecked: true, hasCheckedState: true, isInMutuallyExclusiveGroup: true, hasTapAction: true, isEnabled: true, hasEnabledState: true, isFocusable: true, hasFocusAction: true),
      );
      semantics.dispose();
    });

    testWidgets('avatarın altında panelden gelen adı yazar; adı olmayanda hiçbir şey yazmaz', (tester) async {
      const unnamed = ProfileAvatarOption(id: 'a3', url: 'https://hesap.test/a3.webp');
      when(() => repo.picture()).thenAnswer((_) async => Success(_adult.copyWith(avatars: const [_fox, unnamed])));
      final vm = vmOf();
      await vm.load();
      await pumpSheet(tester, vm);
      final name = find.text('Tilki');
      expect(name, findsOneWidget);
      final tile = find.byKey(const Key('profileAvatar-a1'));
      expect(tester.getTopLeft(name).dy, greaterThanOrEqualTo(tester.getTopLeft(tile).dy + 64));
      expect(
        [for (final t in tester.widgetList<Text>(find.descendant(of: find.byKey(const Key('profileAvatar-a3')), matching: find.byType(Text)))) t.data],
        everyElement(isEmpty),
      );
      // Ada dokunmak da avatarı seçer (sitede ad `label` içinde).
      await tester.tap(name);
      expect(vm.selectedAvatar, 'a1');
    });

    for (final (scale, columns) in [(1.0, 3), (2.0, 2)]) {
      testWidgets('avatar adları 320 px, yazı $scale: taşmaz, $columns sütun', (tester) async {
        tester.view.physicalSize = const Size(320, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const names = ['Kaplumbağa', 'Kutup Ayısı', 'Uzun Kulaklı Çöl Tilkisi', 'Ayı', 'Baykuş', 'Sincap'];
        when(() => repo.picture()).thenAnswer(
          (_) async => Success(_adult.copyWith(avatars: [for (final (i, n) in names.indexed) ProfileAvatarOption(id: 'n$i', name: n)])),
        );
        final vm = vmOf();
        await vm.load();
        await pumpSheet(tester, vm, scale: scale);
        final tiles = [for (var i = 0; i < names.length; i++) tester.getRect(find.byKey(Key('profileAvatar-n$i')))];
        expect(tiles.where((r) => r.top == tiles.first.top), hasLength(columns));
        for (final (i, n) in names.indexed) {
          final text = tester.getRect(find.text(n));
          expect(text.left >= tiles[i].left - .5 && text.right <= tiles[i].right + .5, isTrue, reason: n);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('18 yaş altı / çocuk: yalnız avatar, yükleme yok; Kaldır avatar metniyle', (tester) async {
      when(() => repo.picture(childId: 'c1')).thenAnswer((_) async => const Success(_teen));
      final vm = vmOf(childId: 'c1');
      await vm.load();
      await pumpSheet(tester, vm);
      expect(find.text('Hazır avatarlar'), findsOneWidget);
      expect(find.byKey(const Key('profilePictureUpload')), findsNothing);
      expect(find.text('Avatarı kaldır'), findsOneWidget);
    });

    testWidgets('avatar listesi boş: avatar bölümü çizilmez', (tester) async {
      when(() => repo.picture()).thenAnswer(
        (_) async => const Success(ProfilePicture(status: ProfilePictureStatus.open, kind: ProfilePictureKind.photo, photoUploadable: true)),
      );
      final vm = vmOf();
      await vm.load();
      await pumpSheet(tester, vm);
      expect(find.text('Hazır avatarlar'), findsNothing);
      expect(find.byKey(const Key('profilePictureUpload')), findsOneWidget);
      expect(find.text('Fotoğrafı kaldır'), findsOneWidget);
    });

    testWidgets('yeniden bağlan: yalnız açıklama ve düğme', (tester) async {
      when(() => repo.picture()).thenAnswer((_) async => const Success(ProfilePicture(status: ProfilePictureStatus.reconnect)));
      final vm = vmOf();
      await vm.load();
      await pumpSheet(tester, vm);
      expect(find.text("Görseli değiştirmek için Bursa Hesabı'na bir kez yeniden bağlan; sonra bu sayfaya dönersin."), findsOneWidget);
      expect(find.byKey(const Key('profilePictureReconnect')), findsOneWidget);
      expect(find.byKey(const Key('profilePictureSave')), findsNothing);
    });

    testWidgets('velinin çocuk ekranı: uç yoksa bölüm yok, varsa "Avatarı değiştir"', (tester) async {
      Future<void> pumpSection(ProfilePictureViewModel vm) => tester.pumpWidget(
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
          home: Scaffold(body: ChildPictureSection(key: UniqueKey(), childId: 'c1', name: 'Ela Su', viewModel: vm)),
        ),
      );
      when(() => repo.picture(childId: 'c1')).thenAnswer((_) async => const Failure(NotFoundException()));
      final missing = vmOf(childId: 'c1');
      await missing.load();
      await pumpSection(missing);
      expect(find.byKey(const Key('childPicture')), findsNothing);

      when(() => repo.picture(childId: 'c1')).thenAnswer((_) async => const Success(_teen));
      final vm = vmOf(childId: 'c1');
      await vm.load();
      await pumpSection(vm);
      await tester.pump();
      expect(find.text('Avatarı değiştir'), findsOneWidget);
    });
  });
}
