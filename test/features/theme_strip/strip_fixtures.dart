import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/data/models/theme/theme_strip.dart';
import 'package:flutter/services.dart';

/// Web reposunun ürettiği çizim verisi belgesi (gömülen verinin kaynağı; denetim alanlarıyla).
final Map<String, dynamic> stripDoc = () {
  final md = File('tool/theme_strip/mobil-tema-seridi-susler.md').readAsStringSync();
  return jsonDecode(RegExp(r'```json\s*([\s\S]*?)```').firstMatch(md)![1]!) as Map<String, dynamic>;
}();

List<Map<String, dynamic>> get catalog => (stripDoc['temalar'] as List).cast<Map<String, dynamic>>();

Map<String, dynamic> themeJson({
  String code = 'ozel',
  String ornament = 'balon',
  bool plain = false,
  String? effect,
  String? band,
  String? title,
  String? subtitle,
  String end = '2030-01-01T00:00:00Z',
  String id = 'z1',
  String primary = '#c8102e',
  String secondary = '#1d4ed8',
  String accent = '#f2b705',
}) => {
  'cssDegiskenleri': {'--c-primary': primary, '--c-secondary': secondary, '--c-cta': accent},
  'hazirTema': {
    'zamanlamaId': id,
    'kod': code,
    'sus': ornament,
    'sade': plain,
    'efekt': effect,
    'bantGorseli': band,
    'bitis': end,
    'ozelTemaId': null,
    'seritMetni': title,
    'seritAltMetni': subtitle,
  },
};

/// Katalogdaki hazır tema, kendi renkleriyle.
ThemeStrip catalogStrip(String code, {String? title, String? subtitle, String? effect}) {
  final t = catalog.firstWhere((t) => t['kod'] == code);
  final colors = t['renkler'] as Map<String, dynamic>;
  return ThemeStrip.parse(
    themeJson(
      code: code,
      ornament: t['sus'] as String,
      plain: t['sade'] as bool,
      title: title,
      subtitle: subtitle,
      effect: effect,
      primary: colors['ana'] as String,
      secondary: colors['ikincil'] as String,
      accent: colors['vurgu'] as String,
    ),
  )!;
}

Future<void> loadNunito() async {
  final loader = FontLoader('Nunito');
  for (final w in const [400, 500, 600, 700, 800, 900]) {
    loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-$w.ttf').readAsBytesSync())));
  }
  await loader.load();
}
