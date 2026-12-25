import 'package:bbb_genclik_kulubu_app/core/content/slider_paths.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('program yolu sitedeki akışı izler', () {
    String path(String sport, {bool school = false, String facility = 'ataturk'}) =>
        SliderPaths.program(slug: 'kurs', id: 'p1', sport: sport, facilitySlug: facility, sportsSchool: school);
    expect(path('yuzme'), '/havuzlar/ataturk/kurs');
    expect(path('tenis', school: true), '/tenis/ataturk/kurs');
    expect(path('futbol', school: true), '/spor-okullari/ataturk/kurs');
    expect(path('futbol'), '/programlar/kurs');
    expect(path('yuzme', facility: ''), '/programlar/kurs');
  });

  test('slug yoksa kimlik: liste adresine düşmez', () {
    expect(SliderPaths.program(id: 'p1'), '/programlar/p1');
    expect(SliderPaths.opportunity(slug: '', id: 'f1'), '/firsatlar/f1');
    expect(SliderPaths.opportunity(slug: 'sinema', id: 'f1'), '/firsatlar/sinema');
  });
}
