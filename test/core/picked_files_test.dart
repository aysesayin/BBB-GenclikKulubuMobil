import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/storage/picked_files.dart';
import 'package:flutter_test/flutter_test.dart';

/// Seçilen belge / fotoğraf kopyaları silinir; önbellek klasöründeki öteki dosyalara dokunulmaz.
void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('secilen_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  const picked = [
    '0b7f3c1e-5a2d-4c1b-9e7a-1234567890ab/kimlik.jpg',
    '0b7f3c1e-5a2d-4c1b-9e7a-1234567890ab4021.jpg',
    'scaled_kimlik.jpg',
    'image_picker_7F0A-33.jpg',
    'file_picker/9/rapor.pdf',
    'belgeXYZ12/rapor.pdf',
  ];
  const other = ['api/a1.json', 'libCachedImageData/9f1e2d3c-0000-1111-2222-333344445555.webp', 'WebView/x', 'flutter_assets.tmp'];

  void write(String path) => File('${dir.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync('x');
  Set<String> left() => {for (final e in dir.listSync(recursive: true).whereType<File>()) e.path.replaceAll(r'\', '/').substring(dir.path.length + 1)};

  test('kopyalar silinir, önbellek kalır', () async {
    [...picked, ...other].forEach(write);
    await PickedFiles.purgeIn(dir);
    expect(left(), other.toSet());
  });

  test('açılıştan sonra seçilen belge silinmez', () async {
    write(picked.first);
    await PickedFiles.purgeIn(dir, before: DateTime.now().subtract(const Duration(hours: 1)));
    expect(left(), {picked.first});
  });
}
