# Mimari ve Kodlama Kuralları

Bursa Büyükşehir Gençlik Kulübü — Flutter (MVVM + Repository). Bu belge hem ekip hem de özellik
geliştiren ajanlar için **bağlayıcı sözleşmedir**.

Flutter SDK bu makinede PATH'te değil: `C:\flutter\bin\flutter` (Bash: `/c/flutter/bin/flutter`, Dart: `/c/flutter/bin/dart`).

## Katmanlar

```
View (Widget)  →  ViewModel (ChangeNotifier)  →  Repository (abstract + Impl)  →  Service (DioClient)  →  API / assets/mock
```

| Katman | Konum | Kural |
|---|---|---|
| View | `lib/features/<f>/view/` | Yalnız UI. İş mantığı yok. `context.watch/select` ile VM okur. |
| Widget | `lib/features/<f>/widgets/` | Küçük, yeniden kullanılabilir parçalar. |
| ViewModel | `lib/features/<f>/view_model/` | `BaseViewModel` veya `LoadableViewModel<T>`'den türer. UI durumu `ViewState<T>`. |
| Repository | `lib/data/repositories/<f>_repository.dart` | `abstract interface class XRepository` + `XRepositoryImpl`. `Future<ApiResult<T>>` döner. |
| Service | `lib/data/services/<f>_service.dart` | `DioClient` ile uç nokta çağrısı + JSON → model. |
| Canlı service | `lib/data/services/live/live_<f>_service.dart` | Aynı service'i ezer (eşleyiciler `live/mappers/`). DI'da `LiveFeatures.on(LiveDomain.x)` ile seçilir; istemci `sl<DioClient>(instanceName: liveInstance)`. Ayrıntı: `docs/CANLI_API_ESLEME.md` › Mimari. |
| Model | `lib/data/models/<f>/` | `freezed` + `json_serializable` (örnek: `lib/data/models/app/app_config.dart`). |
| DI | `lib/core/di/modules/<f>_module.dart` | Yalnız service + repository kaydı (`registerLazySingleton`). VM kaydedilmez. |
| Rotalar | `lib/features/<f>/<f>_routes.dart` | Özellik kendi `List<RouteBase>` listelerini yayınlar; `app_router.dart` bunları bağlar. |

View ↔ VM bağlama kalıbı:

```dart
class OpportunityListView extends StatelessWidget {
  const OpportunityListView({super.key});
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) => OpportunityListViewModel(sl<OpportunityRepository>())..load(),
        child: const _Body(),
      );
}
```

Durumlar: `ViewStateBuilder<T>` (lib/core/base/base_view.dart) → skeleton / boş / hata-çevrimdışı / içerik.
Çevrimdışı: `DioClient.get(..., cacheKey: 'x')` verirseniz ağ hatasında önbellek `Success(fromCache: true)` döner,
UI üstte `OfflineBanner` gösterir.

**Anında açılış:** okuma ekranı `LoadableViewModel.memoKey`'i ezer (parametresizse `''`, ayrıntıda kayıt kimliği,
süzgeçli listede süzgeç). Ekran yeniden açılınca son verisi iskelet yerine hemen `ViewSuccess` olarak çizilir, istek
arkada sürer. Kayıtlar girişte / çıkışta / dil değişince silinir (`locator.dart`). Form, ödeme, sepet, QR ve sayaçlı
görev ekranları `memoKey` vermez. İkinci aşamada yüklenen parça (ör. seçili havuzun hizmetleri) `recallPart` /
`rememberPart` ile, kendi yüklemesini yapan sayfalı listeler (Fırsatlar, Haberler) `ScreenMemo` ile aynı kaydı kullanır.
Birbirini beklemeyen istekler aynı turda başlar (ör. detay + kayıt listesi); konum listeyi bekletmez, liste önce
çizilir, konum gelince yeniden sıralanır. Ağ görseline `memCacheWidth: imageCacheWidth(context, …)` verin
(`lib/core/utils/image_sizing.dart`): görsel kaynak çözünürlüğünde değil kutu boyunda çözülür.

## Ağ

- **Tüm URL'ler yalnız** `lib/core/network/api_endpoints.dart` içinde (canlı yollar aynı kütüphanenin `part`'ı
  `live_endpoints.dart`'ta); servislerde path dizesi yazılmaz.
  Önce mevcut sabitleri kullanın. Eksik varsa bu dosyaya **yalnız Edit aracıyla** (asla Write ile değil; başka
  ajanlar da aynı anda ekliyor olabilir) ilgili bölümün sonuna satır ekleyin.
- Zarf yalnız mock'ta: `{ "success", "data", "message", "errors": [{field,message}], "meta": {page,pageSize,total} }`.
  Canlı API zarfsızdır (`DioClient(envelope: false)`); hatalar RFC 9457, `AppException.code` = `kod`.
- Hatalar `sealed AppException` (NetworkException, ConflictException …). Kullanıcı mesajı: `errorMessageOf(context, e)`.
- POST'larda idempotency gerekiyorsa `headers: {'Idempotency-Key': ...}`.

### Mock modu (`ApiConfig.useMock`; varsayılan kapalı, `--dart-define=BACKEND=mock` ile açılır)

`MockInterceptor` istekleri `assets/mock/` altındaki **düz** dosya adlarından yanıtlar:

| İstek | Dosya |
|---|---|
| `GET /buan/wallet` | `buan.wallet.json` |
| `GET /opportunities/opp-burulas` | `opportunities.opp-burulas.json` → yoksa `opportunities._.json` |
| `POST /opportunities/opp-1/claim` | `opportunities._.claim.post.json` (veya `.json`) |

`_` herhangi bir id'yi karşılar; sorgu parametreleri yok sayılır (filtreleri **VM tarafında da** uygulayın ki demo çalışsın).
Dosya içeriği tam zarftır. `"_status": 409` eklemek hata simülasyonu yapar. Alt klasör YOK.
Dosyalar asset değildir: `dart run tool/codegen.dart` onları `lib/core/network/interceptors/mock_data.g.dart`'a gömer
(JSON'u değiştirince yeniden çalıştırın). Canlı release derlemesine (`BACKEND=live`) mock verisi hiç girmez.
Mock içerik metinleri (fırsat başlıkları vb.) API içeriğidir; l10n'e girmez.

Paylaşılan demo kimlikleri (özellikler arası tutarlılık için bu id'leri kullanın):

- Kullanıcı: `usr-demo`, Ayşe Su (baş harf "AS"), maskeli TCKN `1234*****90`, BUAN bakiye **12450**, seri **7**, lig **Gümüş · 14.**
- Fırsatlar: `opp-burulas`, `opp-extrempark`, `opp-kitapduragi`, `opp-teleferik`, `opp-dilokulu`, `opp-kafe`
- Etkinlikler: `evt-uludag-yuruyus`, `evt-kariyer-cv`, `evt-zumba`, `evt-genclik-kampi`
- Yerler: `plc-asik-veysel-gm`, `plc-sehir-tiyatrosu`, `plc-millet-gsm`
- Ödüller: `rwd-kapadokya`, `rwd-teleferik`, `rwd-oyun-kodu`, `rwd-market`, `rwd-kitap`, `rwd-giyim`, `rwd-yks`, `rwd-ingilizce`, `rwd-ogle-yemegi`
- Hikâyeler: `sto-yeni-firsat`, `sto-genclik-kampi`, `sto-konser`, `sto-duyuru`, `sto-uludag`
- Hizmet kalemleri: `itm-fethiye-gunluk`, `itm-fethiye-yetiskin`, `itm-mihrapli-kurs`

**Çocuk profili (mock):** oturumun erişimi `users.me.access.json` (yetişkin). Çocuk oturumunu denemek için
`--dart-define=BACKEND=mock --dart-define=CHILD_MOCK=true`: `users.me.access-child.json` okunur (veli kodla bağlamış
çocuk; OYUN ve BUAN açık, FIRSAT ve HEDIYE kapalı, çıkış onaylı, PIN tanımlı). Menü, sekmeler ve rota koruması
`lib/features/child_profile/child_access_policy.dart` tablosundan çizilir. Çıkış (B2) mock'ta bellekte çalışır
(`MockChildSignOut`): PIN `2580` çıkar, `0000` hemen kilitler, başka PIN kalan deneme düşer (5 yanlışta 15 dk kilit);
"Velimden iste" üç yoklamadan sonra onaylanır; velinin kodu `123456`.

## Tasarım sistemi

- Renkler YALNIZ `context.palette.*` (lib/core/theme/app_palette.dart). Adlar tasarım dosyalarındaki `t.xxx` ile aynı:
  `bg, sf, sf2, ink, mut, line, teal, tealB, tealS, grn, grnT, grnS, pur, purT, purS, yel, yelS, pink, pinkT, pinkS,
  mint, sky, blob, cta, onCta, ctaShadow, buanFill, onBuan, buanShadow, coinMark, hotFill, tile1..tile6, onTile, chip,
  onChip, paper, success*, warning*, error*`. Gölge: `palette.cardShadow`. Gradyan: `palette.buanGradient`, `heroGradient`, `storyRing`.
  Tasarımdaki `t.secondaryText` → `grnT`, `t.primaryText` → `teal`, `t.hotText` → `pinkT`, `t.surfaceAlt` → `sf2`,
  `t.border` → `line`, `t.textSecondary` → `mut`, `t.accentSoft` → `yelS`, `t.buanSoft` → `purS`.
- Hex sabit renk YASAK (yalnız palette). SVG dizelerine renk: `p.teal.hex`.
- Tipografi: `AppTypography.display(size)` (Baloo 2), `.body(size, weight:)` (Nunito), `.number(size)` (tabular).
  Kısayollar: `screenTitle` (30), `pageTitle` (26), `sectionTitle` (21), `cardTitle`, `caption`, `label`, `buttonL`.
- Boşluk/köşe/süre: `AppSpacing`, `AppRadii`, `AppDurations`.
- Etkileşim (basılı / fare üzerinde / odakta / pasif): kurallar `context.interaction` (lib/core/theme/app_interaction.dart).
  Material bileşenleri (TextButton, IconButton, Checkbox, Switch, InkWell) temadan alır. Kendi çizdiğiniz dokunulabilir
  öğeyi `GestureDetector`/`InkWell` yerine `Pressable` ile sarın: basınca küçülür (`PressScale.regular` kart/düğme,
  `.small` çip/ikon), örtü ve klavye odak halkası çizer, Enter/Boşluk ile çalışır, haptik verir (`PressHaptic`),
  `context.reduceMotion`'da küçülmez. Duruma göre görünüm: `Pressable(builder: (context, states) => …)`.
- İkonlar: `AppIcon(AppIcons.x)` — tasarımdaki SVG `d` yolu birebir. Özelliğe özgü ikon yollarını
  `lib/features/<f>/widgets/<f>_icons.dart` içinde tutun. `<circle>/<rect>` öğelerini path'e çevirin.
  Serbest çizimler (banner illüstrasyonu, harita süsü): `SvgArt('<svg viewBox=..>…</svg>')`, renkler palette'ten.
- Bileşenler (`import '../../../core/widgets/widgets.dart';`):
  `AppButton` (cta / buan / outline / outlineInk / text; 56-48-40), `AppIconButton` (44 px, semanticLabel zorunlu),
  `Pressable`, `FilterPill`, `PillRow`, `SegmentedTabs`, `TagBadge`, `BuanCoin`, `BuanPointsBadge` (asla satır kırmaz),
  `BuanBalanceChip`, `StreakChip`, `CountUpText`, `AppCard`, `IconTile`, `SectionHeader`, `AppBackHeader`,
  `TabScreenHeader`, `StickyBottomBar`, `AppProgressBar`, `ProgressRing`, `DaysLeftLabel`, `CountdownText`,
  `Blob`/`BlobBackground`, `Mascot` (happy/celebrate/surprised/sleepy), `Shimmer` + `SkeletonBox`, `EmptyState`,
  `ErrorStateView`, `OfflineBanner`, `AppSheet.show`, `AuthGate.guard/show` (misafir duvarı),
  `showRewardToast`, `CelebrationOverlay` (konfeti / coin), `AppTextField`.
- Alt navigasyonlu sekme ekranları: kabuk `extendBody: true` olduğundan gövdedeki `MediaQuery.paddingOf(context).bottom`
  zaten tab bar yüksekliğini içerir → `padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16)`.
- Tasarım 393×852 (iOS) ve 360×800 (Android) için çizildi → sabit genişlik yok; `Expanded`, `LayoutBuilder`, oranlar.
- Koyu tema zorunlu: yalnız palette kullanırsanız otomatik çalışır.

## Metinler (l10n)

- Widget içinde sabit Türkçe metin YOK. Her özellik kendi parçasını yazar:
  `lib/l10n/parts/<f>_tr.arb` ve aynı adla `_en`, `_ar`, `_de`, `_ru`, `_zh`. Anahtarlar özellik önekiyle:
  `homeGreeting`, `oppClaimCta`… Çevirisi olmayan anahtar o dilde Türkçe görünür; codegen eksikleri dil dil yazar.
- Diller siteyle aynı altı dildir (`LocaleController.supported`). Tarih ve sayı rakamları her dilde 0–9'dur.
- **Sağdan sola (Arapça):** boşluk, hiza ve konum yön duyarlı yazılır: `EdgeInsetsDirectional`, `AlignmentDirectional`,
  `PositionedDirectional`, `BorderRadiusDirectional`, `TextAlign.start`. Çizim, harita ve oyun tahtası gibi yönü sabit
  yerde `left`/`right` kalır. Yön gösteren ikon `AppIcons.directional` kümesine eklenir, Arapçada kendiliğinden döner.
- Uygulamanın kendi koyduğu metin mapper'da kalmaz ya da ekranda çevrilir (ör. `buanFrequencyText`); panelden gelen metin
  geldiği dildedir.
- Sonra çalıştırın: `/c/flutter/bin/dart run tool/codegen.dart` (birleştirir + `gen-l10n`). Kilitlidir; paralel çalışabilir.
  gen-l10n'in çıktısı `.dart_tool/gen_l10n`'de kalır; uygulamaya tek sınıf + dil başına tek metin tablosu girer (6 dilde
  ~22.000 işlev yerine; paket küçülür). ARB'de tarih / sayı `format`'ı desteklenmez: `Fmt` ile biçimleyip String verin.
- Flutter'ın kendi metinleri (düğme, takvim, ekran okuyucu) ve tarih adları `lib/l10n/flutter_texts.dart`'tan gelir: yalnız
  uygulamanın dilleri pakete girer. `GlobalMaterialLocalizations` / `initializeDateFormatting` `lib/` içinde kullanılmaz (80
  dilin verisini getirir). Yeni dil eklenince oradaki üç listeye de yazın.
- Kullanım: `context.l10n.homeGreeting` (`import '../../../l10n/l10n.dart';`).
- Ortak metinler `core_tr.arb`'da (commonBack, commonRetry, daysLeft, buanAmount …) — DÜZENLEMEYİN, kullanın.
- Büyük harf: `trUpper()` (i → İ). `toUpperCase()` kullanmayın.
- Sayılar: `Fmt.number(12450)` → "12.450", `Fmt.signed(2000)` → "+2.000" (Arapçada işaret sayının solunda kalır), `Fmt.mmss`, `Fmt.maskTckn`.

## Kod üretimi

`/c/flutter/bin/dart run tool/codegen.dart --build` → l10n + freezed/json_serializable. Kilitli; başka biri çalıştırıyorsa bekler.
Başkasının yarım dosyası build_runner'da hata verebilir; yalnız kendi dosyalarınızın üretildiğini kontrol edin.

## Kalite

- Dosya başına ≤ 300 satır. Widget'ları küçük tutun. (Sınırı aşan eski dosyalar: `docs/MOBIL_EKSIKLER.md` C5.)
- `flutter analyze` sıfır sorun: `/c/flutter/bin/flutter analyze` (tüm proje; ara denemede değişen klasörler yeter).
- Her ViewModel için unit test: `test/features/<f>/…_view_model_test.dart`, `mocktail` ile sahte repository.
- Erişilebilirlik (WCAG 2.2 AA): dokunma hedefi ≥ 44 px (asgari 24 px), ikon butonlarında `semanticLabel`, durumlar
  yalnız renkle değil metin/ikonla, `Semantics(header: true)` başlıklar, `context.reduceMotion` iken döngüsel animasyon
  yok. Ayrıntı: aşağıdaki "Erişilebilirlik" bölümü.
- Haptik: `Haptics.medium()` kazanımda, `Haptics.selection()` seçimde.
- Belirsiz iş kuralı → varsayım yapın, `// TODO(varsayım): …` ile işaretleyin.
- Kurumsal kişi adı / fotoğrafı, ödül, görev puanı, yasal metin kodda sabit OLMAZ — hepsi API (mock) verisi.

## Paralel çalışma

Aynı klasörde birden fazla oturum (kişi ya da ajan) aynı anda çalışabilir.

- Başlamadan açık değişikliklere bakın (`git status`). Başkasının üzerinde çalıştığı dosyaya girmeden önce haber
  verin; ortak dosyada (README, `api_endpoints.dart`, `.arb`) yalnız kendi satırlarınızı değiştirin.
- Commit'e yalnız kendi değişikliklerinizi alın; aynı dosyadaki başkasının satırlarını dışarıda bırakın
  (`git add -A` / `git commit -a` kullanmayın). Başkasının dosyasını silmeden ya da geri almadan önce sorun.
- Çekirdek (`lib/core/**`, `lib/main.dart`, `lib/app.dart`, `pubspec.yaml`, `android/`, `ios/`) değiştirilebilir;
  etkisi tüm uygulamaya yayıldığından tam `flutter analyze` ve ilgili testler çalıştırılır.
- Üretilen dosyalar elle düzenlenmez (`lib/l10n/arb/*`, `lib/l10n/generated/*`, `*.g.dart`, `*.freezed.dart`):
  `dart run tool/codegen.dart` üretir.

## Kolay Mod (ileri yaş / sade arayüz)

`context.easyMode` (lib/core/theme/ui_prefs_controller.dart) true iken: yazı ölçeği 1.2, `context.reduceMotion` true,
`context.touchTarget` 56. Her özellik kendi ekranında şunları uygular: hikâye/karusel/dekoratif blob gizlenir,
yatay kaydırmalı listeler dikey tek sütuna döner, en fazla 4 ana eylem büyük kartlarla gösterilir, ikincil menü
satırları "Daha fazla" altına alınır, sayılar ve CTA'lar büyür. Ayarlar → Görünüm'de anahtar var (profile özelliği).

## Tanıtım turu

`lib/features/tour`: ana sayfa ilk kez göründüğünde bir kez açılan, "Geç" ile kapanan tur (ana sayfa, Etkinlikler
kısayolu, Fırsatlar, Kartım, BUAN, Profil). Hesap ayarlarındaki "Rehberi tekrar göster" turu yeniden açar
(`AppTour.replay`). `TourHost` ana kabuğu sarar; gösterilecek öğe `TourTarget(spot: …)` ile sarılır,
adımlar ve metin anahtarları `AppTour.steps` içindedir. Ekranda yeri olmayan adım (gizli sekme, kaydırınca gelen
kısayol) atlanır. Görüldü bilgisi cihazda `AppTour.storeKey` ile tutulur (çıkışta silinmez); testte bu anahtar önceden
yazılarak tur atlanır. Yeni adım: `TourSpot`'a değer, öğeye `TourTarget`, `AppTour.steps`'e satır, `tour_*.arb`'a metin.

## Kutlama şeridi (GK-117)

`lib/features/theme_strip`: panelde zamanlanan temanın (`GET tema` › `hazirTema`) ana sayfadaki şeridi; sözleşme web
reposunda `docs/entegrasyon/mobil-tema-seridi.md`. `ThemeStripController` okur, saklar ve tema bitince kaldırır; ana sayfa
açıkken ilk kez gelen tema içeriği itmesin diye sayfa gizlenene ya da yenilenene dek bekler. Metin yalnız panelden gelir
(tek istisna mahyanın sabit yazısı). Süsler tek kaynaktan çizilir: web reposundaki `mobil-tema-seridi-susler.md` aynen
`tool/theme_strip/` altına kopyalanır, `tool/codegen.dart` gömer. Ay yıldız yalnız bütün olarak ölçeklenir; aynalanmaz,
döndürülmez, canlandırılmaz (ortak karar 0090, oran testi `strip_rules_test.dart`). Renkler temadan hesaplanır ve açık /
koyu temada aynıdır; bu yüzden hex yasağının dışındadır (`strip_colors.dart`, `strip_painters.dart`).

Kar ve konfeti (`effect/`) yalnız Keşfet'tedir: dokunmayı geçirir, "hareketi azalt" ve Kolay Modda çalışmaz, sayfa gizliyken durur.
Kapatma düğmesi şerittedir; tercih cihazda `zamanlamaId` ile durur, yeni zamanlamada efekt yeniden açılır.

## Erişilebilirlik (WCAG 2.2 AA)

Uygulama WCAG 2.2 AA'yı hedefler. Yeni ekranda şunlar korunur:

- **Renk karşıtlığı:** metin ≥ 4.5:1, denetim kenarlığı / odak / ilerleme dolgusu ≥ 3:1. Renkler `AppPalette`
  token'larından gelir; giriş, onay kutusu, seçili sekme gibi denetim sınırında `borderStrong`, yalnız süs çizgisinde
  `line`. Metin üstüne saydamlık (`withValues(alpha: …)`) vermeyin; soluk metin için `mut`. Görsel üstündeki metnin
  arkasına karartma koyun. `test/core/theme/palette_contrast_test.dart` token'ları denetler.
- **Büyük yazı ve yatay ekran:** `AppMediaScope` (lib/core/theme/ui_prefs_controller.dart) yazıyı en çok 2.0'a
  büyütür, ekran yönü kilitli değildir. Metin taşıyan kutuya sabit `height` yerine `minHeight` verin, satırları
  `Wrap` / `Flexible` ile kırın. Denetim: `flutter test test/audit --dart-define=TASMA_DENETIMI=true
  --dart-define=TASMA_WCAG=true` (360×640 yazı 2.0 ve 640×360 yatay).
- **Dokunulan her şey** `Pressable`, `AppButton`, `AppIconButton` ya da `AppCard(onTap:)` olur: klavye odağı, odak
  halkası, ekran okuyucu adı ve dokunma eylemi hazır gelir. Seçim için `selected`, açma/kapama için `toggled` /
  `checked`, açılır bölüm için `expanded` verin. `GestureDetector`'ı `Semantics(excludeSemantics: true)` içine
  koymayın: ekran okuyucu dokunma eylemini kaybeder.
- **Formlar:** `AppTextField` görünen etiketi alanın adı yapar; zorunlu alanda `*` ve `a11yRequired`, formun başında
  `a11yRequiredLegend`. Hata alanın altında metinle yazar, yalnız kırmızı çerçeveyle değil.
- **Durum mesajları:** `SnackBar(persist: context.keepMessagesOpen)` — ekran okuyucu ya da "Mesajları açık tut"
  açıkken mesaj kendiliğinden kapanmaz. Ekranda beliren ama odak almayan sonuç `context.announce(…)`
  (lib/core/utils/a11y.dart) ile söylenir.
- **Kendiliğinden ilerleyen içerik** (karusel, hikâye): görünür durdur/başlat düğmesi; ekran okuyucu ya da
  "Hareketi azalt" açıkken otomatik geçiş yok.
- **Sayfa adı:** `AppBackHeader` / `TabScreenHeader` başlığı ekran okuyucuda sayfa adı olarak okunur.
- **Ayarlar → Görünüm:** "Hareketi azalt" ve "Mesajları açık tut" telefon ayarından bağımsız açılabilir.
