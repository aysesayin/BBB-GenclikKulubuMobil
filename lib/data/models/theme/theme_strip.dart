import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../../core/theme/brand_colors.dart';

/// Panelde zamanlanan temanın (29 Ekim, Ramazan, 10 Kasım …) şeridi: `GET tema` › `hazirTema` ve üç rengi (GK-117).
/// Hangi temanın etkin olduğunu sunucu seçer; uygulama takvim tutmaz. Metin panelde girilmediyse null kalır, uygulama
/// kendi sloganını yazmaz.
@immutable
class ThemeStrip {
  const ThemeStrip._(this._source, this._theme, this._colors);

  /// `GET tema` yanıtından (ya da [toJson] çıktısından); etkin tema yoksa null.
  static ThemeStrip? parse(Object? body) {
    if (body is! Map) return null;
    final theme = body['hazirTema'];
    if (theme is! Map) return null;
    final vars = body['cssDegiskenleri'];
    final source = {
      'hazirTema': {for (final k in _fields) k: theme[k]},
      'cssDegiskenleri': {for (final k in _vars) k: vars is Map ? vars[k] : null},
    };
    return ThemeStrip._(jsonEncode(source), source['hazirTema']!, source['cssDegiskenleri']!);
  }

  static const _fields = [
    'zamanlamaId', 'kod', 'sus', 'sade', 'efekt', 'bantGorseli', 'bitis', 'seritMetni', 'seritAltMetni', //
  ];
  static const _vars = ['--c-primary', '--c-secondary', '--c-cta'];

  final String _source;
  final Map<Object?, Object?> _theme, _colors;

  String _text(String key) => switch (_theme[key]) {
    final String s => s.trim(),
    _ => '',
  };

  String get scheduleId => _text('zamanlamaId');

  /// Tema kodu (`29-ekim`); panelden eklenen temada `ozel`.
  String get code => _text('kod');

  /// Süs kodu; bu sürümün tanımadığı kod gelebilir.
  String get ornament => _text('sus');

  /// Anma ve yas teması.
  bool get plain => _theme['sade'] == true;

  /// Süs efekti kodu (`kar`, `konfeti`); yoksa boş. Anma temasında efekt olmaz.
  String get effect => plain ? '' : _text('efekt');

  /// Şeridin metinleri; yoksa boş.
  String get title => _text('seritMetni');
  String get subtitle => _text('seritAltMetni');

  /// API köküne göre göreli bant görseli; başka adres kullanılmaz.
  String? get bandImage {
    final path = _text('bantGorseli');
    return path.startsWith('/api/v1/medya/') ? path : null;
  }

  /// Temanın biteceği an (UTC); okunamazsa null.
  DateTime? get endsAt => DateTime.tryParse(_text('bitis'))?.toUtc();

  Color? get primary => BrandColors.parseHex(_colors['--c-primary']);
  Color? get secondary => BrandColors.parseHex(_colors['--c-secondary']);
  Color? get accent => BrandColors.parseHex(_colors['--c-cta']);

  Map<String, dynamic> toJson() => jsonDecode(_source) as Map<String, dynamic>;

  @override
  bool operator ==(Object other) => other is ThemeStrip && other._source == _source;

  @override
  int get hashCode => _source.hashCode;
}
