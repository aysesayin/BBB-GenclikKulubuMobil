import 'package:bbb_genclik_kulubu_app/features/child_profile/link/child_link_qr.dart';
import 'package:flutter_test/flutter_test.dart';

/// QR yükü `gkcocuk:1:{baglamaId 32 hex}:{kod 6 rakam}` (sözleşme §3.1; site `qrYukuCoz` ile aynı kurallar).
void main() {
  const id = '0193d0000000700080000000000ada01';

  test('geçerli sürüm 1: tireli kimlik + kod; boşluk kırpılır, büyük harf hex kabul', () {
    expect(ChildLinkQr.parse(' gkcocuk:1:$id:482913 '), const ChildQrValid(linkId: '0193d000-0000-7000-8000-0000000ada01', code: '482913'));
    expect(
      ChildLinkQr.parse('gkcocuk:1:${id.toUpperCase()}:000001'),
      const ChildQrValid(linkId: '0193d000-0000-7000-8000-0000000ada01', code: '000001'),
    );
  });

  test('bilinmeyen sürüm → güncelle', () {
    expect(ChildLinkQr.parse('gkcocuk:2:$id:482913'), isA<ChildQrOutdated>());
    expect(ChildLinkQr.parse('gkcocuk:9'), isA<ChildQrOutdated>());
  });

  test('bozuk hex, bozuk kod, eksik ya da fazla parça, başka QR → geçersiz', () {
    for (final raw in <String?>[
      null,
      '',
      'https://ornek.com',
      'gkcocuk:',
      'gkcocuk:1:$id',
      'gkcocuk:1:xyz:482913',
      'gkcocuk:1:${id.substring(1)}:482913', // 31 hane
      'gkcocuk:1:${id}0:482913', // 33 hane
      'gkcocuk:1:0193d000-0000-7000-8000-0000000ada01:482913', // tireli kimlik
      'gkcocuk:1:$id:48291',
      'gkcocuk:1:$id:4829131',
      'gkcocuk:1:$id:48291a',
      'gkcocuk:1:$id:482913:ek',
      'GKCOCUK:1:$id:482913',
    ]) {
      expect(ChildLinkQr.parse(raw), isA<ChildQrInvalid>(), reason: '$raw');
    }
  });

  test('elle yazılan kod temizlenir ve doğrulanır', () {
    expect(ChildLinkQr.cleanCode('482 913'), '482913');
    expect(ChildLinkQr.cleanCode('48-29a13'), '482913');
    expect(ChildLinkQr.isCode('482913'), isTrue);
    expect(ChildLinkQr.isCode('48291'), isFalse);
  });
}
