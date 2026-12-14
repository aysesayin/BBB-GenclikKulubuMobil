import 'package:freezed_annotation/freezed_annotation.dart';

import '../home/app_link.dart';

part 'search_result.freezed.dart';
part 'search_result.g.dart';

/// Arama sonucu türü. Fırsat + BUAN ödülü aynı "Fırsatlar" grubunda gösterilir.
/// [program]: etkinlik dışı program (kurs, havuz seansı, kiralama…). Dokununca seans ekranı açılır.
/// [news], [announcement], [page]: CMS içeriği (uygulama içi içerik sayfası); [faq]: sıkça sorulan soru.
enum SearchResultType { opportunity, reward, event, place, program, news, announcement, page, faq }

/// Tek arama sonucu. Canlıda `GET arama` grubundaki öğe: [category] sunucunun grup kodu (`tesis`, `havuz`, …),
/// [link] sitedeki yolun (`yol`) uygulama hedefi (karşılığı yoksa `web`).
@freezed
abstract class SearchResult with _$SearchResult {
  const factory SearchResult({
    required String id,
    @JsonKey(unknownEnumValue: SearchResultType.place) required SearchResultType type,
    required String title,
    @Default('') String subtitle,
    @Default('') String category,
    AppLink? link,
    String? imageUrl,
  }) = _SearchResult;

  factory SearchResult.fromJson(Map<String, dynamic> json) => _$SearchResultFromJson(json);
}
