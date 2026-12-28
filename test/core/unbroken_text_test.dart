import 'package:bbb_genclik_kulubu_app/core/widgets/unbroken_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sözcük bölünmez, sığmayan yazı küçülür; boşluksuz yazılan Çincede ise yazı küçülmeden alt satıra iner.
void main() {
  const style = TextStyle(fontSize: 20);

  Future<double> heightOf(WidgetTester tester, String text, double width) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(width: width, child: UnbrokenText(text, style: style)),
        ),
      ),
    );
    return tester.getSize(find.byType(UnbrokenText)).height;
  }

  // Test yazı tipinde her harf 20 px karedir.
  testWidgets('sığmayan sözcük bölünmez, küçülür', (tester) async {
    expect(await heightOf(tester, 'abcdefghij', 160), lessThan(20));
  });

  testWidgets('sığan sözcükler küçülmeden sarılır', (tester) async {
    expect(await heightOf(tester, 'abcd efgh', 100), 40);
  });

  testWidgets('Çince cümle tek sözcük sayılmaz: küçülmeden alt satıra iner', (tester) async {
    expect(await heightOf(tester, '你可以随时在设置中关闭', 100), 60);
  });

  testWidgets('Çince cümledeki yabancı sözcük bölünmez', (tester) async {
    expect(await heightOf(tester, '升入abcdefgh联赛', 120), lessThan(60));
  });
}
