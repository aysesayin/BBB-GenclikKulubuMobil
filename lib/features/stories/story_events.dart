import 'package:flutter/foundation.dart';

/// Görüntüleyicide bir segment ekrana geldi: hikâye kimliği ve segmentin sırası.
typedef StorySlideViewed = ({String storyId, int index});

/// Hikâye görüntüleyicisi her segment ekrana geldiğinde ateşler. Keşfet halkası dinler: dönüşte, akış yenilenmeden,
/// izlenen dilimler gri çizilir (açılıp kapatılan halka "İzlendi" görünmez, sonuna kadar izlenen de yeni kalmaz).
abstract final class StoryEvents {
  static final ValueNotifier<StorySlideViewed?> _viewed = ValueNotifier<StorySlideViewed?>(null);

  /// Son ekrana gelen segment; dinleyici her bildirimi kendisi biriktirir.
  static ValueListenable<StorySlideViewed?> get viewed => _viewed;

  /// [storyId] hikâyesinin [index]. segmenti ekrana geldi.
  static void slideViewed(String storyId, int index) => _viewed.value = (storyId: storyId, index: index);
}
