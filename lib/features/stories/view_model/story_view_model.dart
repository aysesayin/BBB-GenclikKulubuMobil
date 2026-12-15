import 'dart:async';

import '../../../core/base/base_view_model.dart';
import '../../../core/base/view_state.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/stories/story.dart';
import '../../../data/repositories/story_repository.dart';
import '../story_events.dart';

/// B4 · Hikâye görüntüleyici: segment gezinmesi + görüldü bildirimi.
/// Zamanlama (6 sn/segment, basılı tut = duraklat) görünümdeki AnimationController'dadır;
/// VM yalnız konum ve durum tutar.
///
/// Keşfet'te bir halka birkaç segment taşır (kaynağa göre gruplu halkalar): görüntüleyici ilk görülmemiş segmentten
/// başlar (hepsi görülmüşse baştan) ve ekrana gelen her segment bir kez "görüldü" bildirilir; Keşfet halkası için
/// [StoryEvents] de ateşlenir.
class StoryViewModel extends LoadableViewModel<Story> {
  StoryViewModel(this._repo, this.storyId);

  final StoryRepository _repo;
  final String storyId;

  /// Segment süresi (tasarım notu: 6 sn).
  static const segmentDuration = Duration(seconds: 6);

  int _index = 0;
  int get index => _index;

  /// Her gezinmede artar; görünüm ilerleme animasyonunu buna göre sıfırlar
  /// (ilk segmentte "geri" = segmenti baştan başlat).
  int _generation = 0;
  int get generation => _generation;

  bool _paused = false;
  bool get paused => _paused;

  bool _finished = false;

  /// Son segment bitti / ileri geçildi → görünüm kapanır.
  // TODO(varsayım): Son segmentten sonra sıradaki hikâyeye geçilmez, görüntüleyici kapanır.
  bool get finished => _finished;

  bool _started = false;

  /// "Görüldü" bildirilen segmentler (her biri bir kez).
  final _seen = <String>{};

  @override
  Future<ApiResult<Story>> fetch() => _repo.detail(storyId);

  @override
  bool isEmpty(Story data) => data.slides.isEmpty;

  @override
  Future<void> load() async {
    await super.load();
    if (state is! ViewSuccess<Story> || _started) return;
    _started = true;
    final firstUnseen = slides.indexWhere((s) => !s.seen);
    _index = firstUnseen < 0 ? 0 : firstUnseen;
    _markCurrent();
  }

  void _markCurrent() {
    final slide = current;
    if (slide == null || !_seen.add(slide.id)) return;
    unawaited(_repo.markSeen(storyId, slide.id));
    StoryEvents.slideViewed(storyId, _index);
  }

  List<StorySlide> get slides => state.dataOrNull?.slides ?? const [];
  int get count => slides.length;
  StorySlide? get current => _index < count ? slides[_index] : null;

  void next() {
    if (_finished || count == 0) return;
    if (_index < count - 1) {
      _index++;
      _markCurrent();
    } else {
      _finished = true;
    }
    _generation++;
    notify();
  }

  void previous() {
    if (_finished) return;
    if (_index > 0) _index--;
    _generation++;
    notify();
  }

  void setPaused({required bool value}) {
    if (_paused == value) return;
    _paused = value;
    notify();
  }

  /// Görünen segmentin yayın anı (segmentte yoksa hikâyeninki).
  DateTime? get publishedAt => current?.publishedAt ?? state.dataOrNull?.publishedAt;

  /// "2 sa" gibi yaş etiketi için.
  Duration ageAt(DateTime now) {
    final published = publishedAt;
    if (published == null) return Duration.zero;
    final d = now.difference(published);
    return d.isNegative ? Duration.zero : d;
  }
}
