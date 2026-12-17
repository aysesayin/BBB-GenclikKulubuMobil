import 'dart:io';
import 'dart:math';

import 'package:bbb_genclik_kulubu_app/features/games/older/data/landmarks.dart';
import 'package:flutter_test/flutter_test.dart';

Landmark _lm(String id, int year) =>
    Landmark(id: id, nameTr: id, nameEn: id, year: year, event: LandmarkEvent.built, kind: LandmarkKind.mosque);

List<String> _ids(List<Landmark> xs) => [for (final x in xs) x.id];

/// Yan yana iki kartın en küçük yıl farkı.
int _minGap(List<Landmark> xs) => [for (var i = 1; i < xs.length; i++) (xs[i].year - xs[i - 1].year).abs()].reduce(min);

/// Yapı havuzu: büyüklük, tekil kimlik ve yıl, makul yıllar, her kayıtta kaynak yorumu; [Landmarks.spaced] sözleşmesi.
void main() {
  const all = Landmarks.all;

  group('havuz', () {
    test('en az 60 yapı; kimlikler ve yıllar tekil (her soruda tek doğru cevap)', () {
      expect(all.length, greaterThanOrEqualTo(60));
      expect(_ids(all).toSet(), hasLength(all.length));
      expect({for (final x in all) x.year}, hasLength(all.length));
    });

    test('kayıtlı ilerleme ve testler için ilk 23 yapının kimliği duruyor', () {
      const kept = [
        'orhan-gazi-camii', 'hudavendigar-camii', 'yildirim-camii', 'ulu-cami', 'yesil-turbe', 'muradiye-camii', 'koza-han',
        'pirinc-han', 'tophane-saat-kulesi', 'heykel-ataturk-aniti', 'tayyare', 'merinos-fabrikasi', 'kulturpark',
        'uludag-milli-parki', 'teleferik', 'tofas-fabrikasi', 'arkeoloji-muzesi', 'ataturk-evi', 'bursaray', 'kent-muzesi',
        'karagoz-muzesi', 'merinos-akkm', 'timsah-arena',
      ];
      expect(_ids(all), containsAll(kept));
    });

    test('kimlik kebap biçiminde, adlar dolu, yıllar makul (MS 100 ile bu yıl arası)', () {
      final kebab = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
      for (final x in all) {
        expect(kebab.hasMatch(x.id), isTrue, reason: x.id);
        expect(x.nameTr.trim(), isNotEmpty, reason: x.id);
        expect(x.nameEn.trim(), isNotEmpty, reason: x.id);
        expect(x.name('tr'), x.nameTr);
        expect(x.name('en'), x.nameEn);
        expect(x.year, inInclusiveRange(100, DateTime.now().year), reason: x.id);
      }
    });

    test('çeşitlilik: yeni türlerin hepsi havuzda (köprü, hamam, kilise, kamu binası)', () {
      final kinds = {for (final x in all) x.kind};
      expect(kinds, containsAll([LandmarkKind.bridge, LandmarkKind.bath, LandmarkKind.church, LandmarkKind.civic]));
    });

    test('her yapının hemen üstünde kaynak yorumu var', () {
      final lines = File('lib/features/games/older/data/landmarks.dart').readAsLinesSync();
      final entry = RegExp(r"^\s*Landmark\(id: '([^']+)'");
      final sourced = <String>{};
      for (var i = 0; i < lines.length; i++) {
        final m = entry.firstMatch(lines[i]);
        if (m == null) continue;
        expect(lines[i - 1].trim(), startsWith('// Kaynak: '), reason: m.group(1));
        expect(lines[i - 1].trim().length, greaterThan('// Kaynak: '.length + 3), reason: m.group(1));
        sourced.add(m.group(1)!);
      }
      expect(sourced, _ids(all).toSet());
    });
  });

  group('spaced', () {
    test('günün karıştırmasından sonra yan yana yılları ±5 yakın kart yok (3000 tohum); kartlar eksiksiz, girdi değişmez', () {
      final before = _ids(all);
      for (var seed = 0; seed < 3000; seed++) {
        final shuffled = [...all]..shuffle(Random(seed * 4099 + 11));
        final copy = _ids(shuffled);
        final out = Landmarks.spaced(shuffled);
        expect(_ids(shuffled), copy, reason: 'girdi değişmemeli');
        expect(out, hasLength(all.length));
        expect(_ids(out).toSet(), before.toSet());
        expect(_minGap(out), greaterThanOrEqualTo(Landmarks.fairGap), reason: 'tohum $seed');
      }
      expect(_ids(all), before);
    });

    test('aynı girdi aynı sıra (herkese aynı gün aynı sıra)', () {
      final shuffled = [...all]..shuffle(Random(7));
      expect(_ids(Landmarks.spaced(shuffled)), _ids(Landmarks.spaced(shuffled)));
    });

    test('zaten aralıklı sıra olduğu gibi döner', () {
      final xs = [_lm('a', 1500), _lm('b', 1300), _lm('c', 1900), _lm('d', 1400)];
      expect(_ids(Landmarks.spaced(xs)), ['a', 'b', 'c', 'd']);
    });

    test('yakın çift araya kart alınarak ayrılır', () {
      final xs = [_lm('a', 1500), _lm('b', 1503), _lm('c', 1900)];
      expect(_ids(Landmarks.spaced(xs)), ['a', 'c', 'b']);
    });

    test('takılınca uyan araya yerleştirir', () {
      // a, c, b dizildikten sonra d (1902) c'nin (1900) yanına gelemez: a ile b arasına girer.
      final xs = [_lm('a', 1500), _lm('c', 1900), _lm('b', 1300), _lm('d', 1902)];
      final out = Landmarks.spaced(xs);
      expect(_minGap(out), greaterThanOrEqualTo(Landmarks.fairGap));
      expect(_ids(out).toSet(), {'a', 'b', 'c', 'd'});
    });

    test('havuz izin vermiyorsa kartlar yine eksiksiz döner', () {
      final xs = [_lm('a', 2000), _lm('b', 2001), _lm('c', 2002)];
      expect(_ids(Landmarks.spaced(xs)).toSet(), {'a', 'b', 'c'});
      expect(Landmarks.spaced(const []), isEmpty);
    });
  });
}
